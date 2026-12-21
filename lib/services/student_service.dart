import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/announcement_models.dart';
import '../models/attendance_models.dart';
import '../models/message_models.dart';
import '../models/model_utils.dart';
import '../models/timetable_models.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'cache_fetch_result.dart';
import 'cache_record.dart';
import 'cache_service.dart';

enum _ScheduleResource { timetable, makeups }

/// Phase A student APIs — attendance, attendance detail, rectification,
/// timetable, make-up classes, announcements and messages.
///
/// Every call goes through [ApiClient] so path-parameter order, timeouts,
/// retries, non-JSON handling, QuitApp logout and the session interceptor are
/// shared. Results are cached per user in Hive (raw JSON is cached and
/// re-parsed through the tolerant models on every read).
class StudentService {
  StudentService._();
  static final StudentService _instance = StudentService._();
  factory StudentService() => _instance;

  final ApiClient _api = ApiClient();
  final CacheService _cache = CacheService();

  // ── Cache helper ──────────────────────────────────────────────────────────

  /// Tighten only schedule payload validation; unrelated domain parsers keep
  /// their existing tolerant handling.
  static const Set<String> _commonScheduleWrapperKeys = {
    'data',
    'result',
    'items',
    'rows',
    'item1',
  };
  static const Set<String> _timetableRowKeys = {
    'AttendanceDay',
    'WeekDay',
    'Day',
    'AttendanceTime',
    'Description',
  };
  static const Set<String> _makeupRowKeys = {
    'CourseCode',
    'GroupNo',
    'AttendanceType',
    'Category',
    'LectureTime',
    'RoomNo',
    'SectionNo',
    'MakeupAdjustmentBy',
    'MakeupAdjustmentDate',
  };

  /// True only for approved transient availability failures. Auth failures,
  /// revocations, cancellations, validation/parse failures, cache failures and
  /// unexpected programming errors must never trigger stale schedule fallback.
  bool _isEligibleStaleFallback(Object error) {
    if (error is! ApiException) return false;
    if (error.isSessionExpired) return false;
    final status = error.statusCode;
    if (status == 401 || status == 403) return false;
    if (status != null) {
      return status == 500 || status == 502 || status == 503 || status == 504;
    }
    return error.failureKind == ApiFailureKind.timeout ||
        error.failureKind == ApiFailureKind.connection;
  }

  /// Ensures stale data is never delivered after the current account changed.
  /// Only runs on the failed-fetch fallback path, not during normal rendering.
  Future<bool> _sameCacheAccount(String key, String name) async {
    try {
      return await _api.cacheKey(name) == key;
    } catch (_) {
      return false;
    }
  }

  /// Sanitised persistence diagnostic: logical name and error type only.
  void _logCachePersistenceFailure(String name, {Object? error}) {
    final detail =
        error == null ? 'set returned false' : '${error.runtimeType}';
    debugPrint('[CACHE] Failed to persist "$name" ($detail)');
  }

  /// Decodes cached raw rows strictly. Cache writes always store a list of
  /// map rows; anything else is corrupt and must not be served as an empty or
  /// partial schedule.
  List<Map<String, dynamic>>? _decodeCachedRows(dynamic value) {
    if (value is! List) return null;
    final rows = <Map<String, dynamic>>[];
    for (final item in value) {
      final row = asMap(item);
      if (row == null) return null;
      rows.add(row);
    }
    return rows;
  }

  /// Caches the raw JSON list produced by [fetchRaw] under a per-user key and
  /// parses it with [parse] on both fresh and cached reads.
  ///
  /// When a normal (non-forced) fetch fails with an eligible transient
  /// availability error and the entry is still inside its retention window,
  /// retained stale data is returned instead of throwing. Auth failures,
  /// cancellations, validation/parse errors, cache failures and non-retained
  /// entries never reach that path. Forced refreshes never read cache.
  Future<CacheFetchResult<T>> _cachedListWithMeta<T>(
    String name,
    Duration ttl,
    Future<List<Map<String, dynamic>>> Function() fetchRaw,
    T Function(List<Map<String, dynamic>> rows) parse, {
    bool forceRefresh = false,
    bool Function(List<Map<String, dynamic>> rows)? isValidRows,
  }) async {
    final key = await _api.cacheKey(name);
    if (!forceRefresh) {
      final fresh = await _cache.lookup(key);
      if (fresh.state == CacheState.fresh && fresh.value != null) {
        final rows = _decodeCachedRows(fresh.value);
        if (rows != null && (isValidRows?.call(rows) ?? true)) {
          try {
            return CacheFetchResult<T>(parse(rows));
          } catch (_) {
            // Shape-invalid cached payload: fall through to the network
            // rather than serving bad data or failing the load immediately.
          }
        }
      }
    }

    final List<Map<String, dynamic>> freshRows;
    final T parsed;
    try {
      freshRows = await fetchRaw();
      parsed = parse(freshRows);
    } catch (error) {
      if (forceRefresh) rethrow;
      if (!_isEligibleStaleFallback(error)) rethrow;
      if (!await _sameCacheAccount(key, name)) rethrow;

      // Stale-on-error fallback: only retained (stale, not expired/invalid)
      // entries are eligible. Non-opted domains have retention == freshness,
      // so they have no stale window and never reach this path.
      final retained = await _cache.lookup(key);
      if (retained.state == CacheState.stale && retained.value != null) {
        final rows = _decodeCachedRows(retained.value);
        if (rows != null && (isValidRows?.call(rows) ?? true)) {
          try {
            final staleParsed = parse(rows);
            return CacheFetchResult<T>(
              staleParsed,
              isStale: true,
              writtenAt: retained.writtenAt,
            );
          } catch (_) {
            // Invalid retained payload is never shown; surface the original
            // network error instead.
          }
        }
      }
      rethrow;
    }

    // Persistence is best-effort: a valid fresh network response must still be
    // returned when caching fails, and must never be replaced by older stale
    // data or turned into an artificial network failure.
    try {
      final stored = await _cache.set(key, freshRows, ttl: ttl);
      if (!stored) _logCachePersistenceFailure(name);
    } catch (error) {
      _logCachePersistenceFailure(name, error: error);
    }
    return CacheFetchResult<T>(parsed);
  }

  Future<T> _cachedList<T>(
    String name,
    Duration ttl,
    Future<List<Map<String, dynamic>>> Function() fetchRaw,
    T Function(List<Map<String, dynamic>> rows) parse, {
    bool forceRefresh = false,
    bool Function(List<Map<String, dynamic>> rows)? isValidRows,
  }) async {
    final result = await _cachedListWithMeta(
      name,
      ttl,
      fetchRaw,
      parse,
      forceRefresh: forceRefresh,
      isValidRows: isValidRows,
    );
    return result.data;
  }

  // ── Attendance ────────────────────────────────────────────────────────────

  /// `GET /StudentAttendanceForServiceNew/{userId}/{token}/{deviceId}`
  Future<List<AttendanceCourse>> fetchAttendanceCourses({
    bool forceRefresh = false,
  }) async {
    return _cachedList(
      'attendance_courses',
      CacheService.attendanceTTL,
      () async {
        final data = await _api.get('/StudentAttendanceForServiceNew',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(AttendanceCourse.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /StudentAttendanceDetailForService/{userId}/{token}/{deviceId}/{courseCode}`
  Future<List<AttendanceDetailEntry>> fetchAttendanceDetail(
    String courseCode, {
    bool forceRefresh = false,
  }) async {
    return _cachedList(
      'attendance_detail_$courseCode',
      CacheService.attendanceTTL,
      () async {
        final data = await _api.get(
          '/StudentAttendanceDetailForService',
          order: ParamOrder.userIdTokenDeviceIdCourseCode,
          courseCode: courseCode,
          policy: RequestPolicy.safeRead,
        );
        return cleanRows(data);
      },
      (rows) => rows.map(AttendanceDetailEntry.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  // ── Attendance rectification (token/deviceId/userId order) ────────────────

  /// `GET /CheckLeaveAuthorityExists/{token}/{deviceId}/{userId}` → bool.
  Future<bool> checkAttendanceRectificationAuthority() async {
    final data = await _api.get('/CheckLeaveAuthorityExists',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    final map = asMap(data);
    if (map == null) return false;
    return asString(map['ReturnValue']).toLowerCase() == 'true';
  }

  /// `GET /GetAttendanceRectificationReasons/{token}/{deviceId}/{userId}`.
  Future<List<RectificationReason>> fetchRectificationReasons() async {
    final data = await _api.get('/GetAttendanceRectificationReasons',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    return cleanRows(data).map(RectificationReason.fromJson).toList();
  }

  /// `GET /GetMyAttendanceRectificationRequest/{token}/{deviceId}/{userId}`.
  Future<List<RectificationRequest>> fetchRectificationRequests() async {
    final data = await _api.get('/GetMyAttendanceRectificationRequest',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    return cleanRows(data).map(RectificationRequest.fromJson).toList();
  }

  /// `POST /SaveAttendanceRectification`
  /// body `{AccessToken, deviceId, EmpCode, Type, RectificationDate,
  /// ReasonId, Remarks, TimeIn, TimeOut}` (official wrapper sends JSON text).
  ///
  /// Returns `SaveAttendanceRectificationResult.ReturnValue` (>= 2 = success).
  Future<int> saveAttendanceRectification({
    required String rectificationDate,
    required String inTime,
    required String outTime,
    required String remarks,
    required String reasonId,
    String type = 'S',
  }) async {
    final body = {
      'AccessToken': await _api.token,
      'deviceId': await _api.deviceId,
      'EmpCode': await _api.userId,
      'Type': type,
      'RectificationDate': rectificationDate,
      'ReasonId': reasonId,
      'Remarks': remarks,
      'TimeIn': inTime,
      'TimeOut': outTime,
    };
    final data = await _api.post('/SaveAttendanceRectification',
        data: jsonEncode(body),
        order: ParamOrder.none,
        policy: RequestPolicy.mutation);
    final root = asMap(data);
    final result = asMap(root?['SaveAttendanceRectificationResult']);
    return asInt(result?['ReturnValue']) ?? 0;
  }

  /// `GET /GetCurrentDateTime` → raw `ReturnValue` (server clock used to
  /// anchor rectification dates, matching the official attendance flow).
  Future<String?> fetchServerDateTime() async {
    final data = await _api.get('/GetCurrentDateTime',
        order: ParamOrder.none, policy: RequestPolicy.safeRead);
    final map = asMap(data);
    return map == null ? null : asString(map['ReturnValue']);
  }

  // ── Timetable & make-up adjustments ───────────────────────────────────────

  bool _hasExplicitFailureFlag(Map<String, dynamic> map) {
    for (final key in const ['Error', 'error']) {
      final value = map[key];
      if (value != null && value.toString().trim().isNotEmpty) return true;
    }
    for (final key in const ['success', 'Success', 'ok', 'Ok']) {
      final value = map[key];
      if (value == false) return true;
      if (value is String && value.trim().toLowerCase() == 'false') return true;
    }
    final status = map['status'] ?? map['Status'];
    if (status != null) {
      final value = status.toString().trim().toLowerCase();
      if (const {
        'error',
        'failed',
        'failure',
        'fail',
        'maintenance',
        'unavailable',
      }.contains(value)) {
        return true;
      }
    }
    return false;
  }

  bool _isFailureMessageEnvelope(Map<String, dynamic> map) {
    final message = map['message'] ?? map['Message'] ?? map['msg'];
    if (message is! String) return false;
    final lower = message.toLowerCase();
    return const [
      'service unavailable',
      'unavailable',
      'maintenance',
      'failed',
      'failure',
      'error',
    ].any(lower.contains);
  }

  bool _looksLikeScheduleRow(
    Map<String, dynamic> map,
    _ScheduleResource resource,
  ) {
    final keys =
        resource == _ScheduleResource.timetable ? _timetableRowKeys : _makeupRowKeys;
    for (final key in keys) {
      if (map.containsKey(key) && map[key] != null) return true;
    }
    return false;
  }

  bool _areValidScheduleRows(
    List<Map<String, dynamic>> rows,
    _ScheduleResource resource,
  ) {
    if (rows.isEmpty) return true;
    var sawValidRow = false;
    for (final row in rows) {
      if (isErrorRow(row)) continue;
      if (!_looksLikeScheduleRow(row, resource)) return false;
      sawValidRow = true;
    }
    return sawValidRow;
  }

  bool _isScheduleWrapperKey(String key, _ScheduleResource resource) {
    final lower = key.toLowerCase();
    if (_commonScheduleWrapperKeys.contains(lower)) return true;
    if (resource == _ScheduleResource.timetable) {
      return lower == 'studenttimetableforserviceresult';
    }
    return lower == 'getmakeupandadjustmentforstudentsresult';
  }

  List<Map<String, dynamic>> _validateRowCollection(
    List<dynamic> data,
    _ScheduleResource resource,
    String label,
  ) {
    if (data.isEmpty) return const [];
    final maps = <Map<String, dynamic>>[];
    for (final item in data) {
      final map = asMap(item);
      if (map == null) {
        throw ApiException('Malformed $label response');
      }
      maps.add(map);
    }
    // Mixed UMS error rows are dropped; error-only collections are rejected.
    final rows = maps.where((row) => !isErrorRow(row)).toList();
    if (rows.isEmpty) {
      throw ApiException('$label request failed');
    }
    for (final row in rows) {
      if (!_looksLikeScheduleRow(row, resource)) {
        throw ApiException('Malformed $label response');
      }
    }
    return rows;
  }

  /// Validates a schedule response against verified timetable/makeup shapes.
  /// Accepts a JSON list (including a successful empty list), a single row
  /// map, or a recognised wrapper containing a list. Rejects arbitrary
  /// metadata objects, explicit failure envelopes (including empty nested
  /// lists), non-map entries, and unknown containers instead of losing rows
  /// during normalization or treating malformed payloads as empty schedules.
  List<Map<String, dynamic>> _validatedRows(
    dynamic data,
    _ScheduleResource resource,
    String label,
  ) {
    if (data is List) {
      return _validateRowCollection(data, resource, label);
    }
    if (data is Map) {
      final map = asMap(data)!;
      if (_hasExplicitFailureFlag(map)) {
        throw ApiException('Failed $label response');
      }
      if (_looksLikeScheduleRow(map, resource)) {
        return _validateRowCollection([map], resource, label);
      }
      if (_isFailureMessageEnvelope(map)) {
        throw ApiException('Failed $label response');
      }
      final wrapperKeys = <String>[];
      for (final entry in map.entries) {
        if (!_isScheduleWrapperKey(entry.key.toString(), resource)) continue;
        if (entry.value is! List) {
          throw ApiException('Malformed $label response');
        }
        wrapperKeys.add(entry.key.toString());
      }
      if (wrapperKeys.length != 1) {
        throw ApiException(
          wrapperKeys.isEmpty
              ? 'Unsupported $label response'
              : 'Ambiguous $label response',
        );
      }
      return _validateRowCollection(
        map[wrapperKeys.single] as List,
        resource,
        label,
      );
    }
    throw ApiException('Unexpected $label response');
  }

  /// `GET /StudentTimeTableForService/{userId}/{token}/{deviceId}`
  /// Returns raw rows including the placeholder row; use [TimetableEntry.tryFromJson]
  /// or the shared parser to filter it out.
  /// Same as [fetchTimetableRows] but also reports whether the result came
  /// from a retained stale-cache fallback and when that entry was written.
  Future<CacheFetchResult<List<Map<String, dynamic>>>>
      fetchTimetableRowsResult({bool forceRefresh = false}) {
    return _cachedListWithMeta(
      'timetable',
      CacheService.timetableTTL,
      () async {
        final data = await _api.get('/StudentTimeTableForService',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return _validatedRows(
          data,
          _ScheduleResource.timetable,
          'timetable',
        );
      },
      (rows) => rows.where((row) => !isErrorRow(row)).toList(),
      forceRefresh: forceRefresh,
      isValidRows: (rows) =>
          _areValidScheduleRows(rows, _ScheduleResource.timetable),
    );
  }

  Future<List<Map<String, dynamic>>> fetchTimetableRows({
    bool forceRefresh = false,
  }) async {
    final result =
        await fetchTimetableRowsResult(forceRefresh: forceRefresh);
    return result.data;
  }

  /// Same as [fetchMakeups] but also reports whether the result came from a
  /// retained stale-cache fallback and when that entry was written.
  Future<CacheFetchResult<List<MakeupClass>>> fetchMakeupsResult({
    bool forceRefresh = false,
  }) {
    return _cachedListWithMeta(
      'makeups',
      CacheService.timetableTTL,
      () async {
        final data = await _api.get('/GetMakeupandAdjustmentforStudents',
            order: ParamOrder.tokenDeviceIdUserId,
            policy: RequestPolicy.safeRead);
        return _validatedRows(data, _ScheduleResource.makeups, 'make-up');
      },
      (rows) => rows
          .where((row) => !isErrorRow(row))
          .map(MakeupClass.fromJson)
          .toList(),
      forceRefresh: forceRefresh,
      isValidRows: (rows) =>
          _areValidScheduleRows(rows, _ScheduleResource.makeups),
    );
  }

  /// `GET /GetMakeupandAdjustmentforStudents/{token}/{deviceId}/{userId}`
  Future<List<MakeupClass>> fetchMakeups({
    bool forceRefresh = false,
  }) async {
    final result = await fetchMakeupsResult(forceRefresh: forceRefresh);
    return result.data;
  }

  // ── Announcements ─────────────────────────────────────────────────────────

  /// `GET /GetAnnouncementsForServiceNew/{userId}/{token}/{deviceId}/S`
  Future<List<Announcement>> fetchAnnouncements({
    bool forceRefresh = false,
  }) async {
    return _cachedList(
      'announcements',
      CacheService.announcementsTTL,
      () async {
        final data = await _api.get('/GetAnnouncementsForServiceNew',
            order: ParamOrder.userIdTokenDeviceId,
            suffix: '/S',
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(Announcement.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET mobileapi.lpu.in/api/Announcement/GetAnnouncementDetails?AId=&tbl=`
  /// with the JWT bearer token from `createToken`.
  Future<AnnouncementDetails?> fetchAnnouncementDetails(
      String aId, String tbl) async {
    final bearer = await AuthService().fetchBearerToken();
    if (bearer == null) return null;
    final data = await _api.get(
      '${ApiConfig.mobileBase}/api/Announcement/GetAnnouncementDetails',
      order: ParamOrder.none,
      queryParameters: {'AId': aId, 'tbl': tbl},
      headers: {'Authorization': 'Bearer $bearer'},
      policy: RequestPolicy.safeRead,
    );
    final map = asMap(data);
    return map == null ? null : AnnouncementDetails.fromJson(map);
  }

  // ── Messages ──────────────────────────────────────────────────────────────

  /// `GET /StudentMyMessagesForService/{userId}/{token}/{deviceId}`
  Future<List<MessageItem>> fetchMessages({
    bool forceRefresh = false,
  }) async {
    return _cachedList(
      'messages',
      CacheService.messagesTTL,
      () async {
        final data = await _api.get('/StudentMyMessagesForService',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(MessageItem.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `POST /GetMyMessagesHistory` body
  /// `{AccessToken, deviceId, LoginName, Subject, Description}` — response
  /// `{GetMyMessagesHistoryResult: [...]}`.
  Future<List<MessageHistoryItem>> fetchMessageHistory({
    required String subject,
    String description = '',
  }) async {
    final body = {
      'AccessToken': await _api.token,
      'deviceId': await _api.deviceId,
      'LoginName': await _api.userId,
      'Subject': subject,
      'Description': description,
    };
    final data = await _api.post('/GetMyMessagesHistory',
        data: body,
        order: ParamOrder.none,
        // POST read-shaped endpoint: kept non-retryable because POSTs are
        // never replayed automatically.
        policy: RequestPolicy.noRetry);
    final root = asMap(data);
    if (root == null) return const [];
    final list = asMapList(root['GetMyMessagesHistoryResult']);
    return list.map(MessageHistoryItem.fromJson).toList();
  }
}
