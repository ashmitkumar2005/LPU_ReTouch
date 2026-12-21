import 'dart:convert';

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
  /// When a normal (non-forced) refresh fails and the entry is still inside
  /// its retention window, retained stale data is returned instead of throwing.
  /// Permanently expired, invalid or non-retained entries are never served.
  /// Forced refreshes never read cache, including stale entries.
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

    try {
      final fresh = await fetchRaw();
      final parsed = parse(fresh);
      await _cache.set(key, fresh, ttl: ttl);
      return CacheFetchResult<T>(parsed);
    } catch (error) {
      if (forceRefresh) rethrow;

      // Stale-on-error fallback: only retained (stale, not expired/invalid)
      // entries are eligible. Non-opted domains have retention == freshness,
      // so they have no stale window and never reach this path.
      final retained = await _cache.lookup(key);
      if (retained.state == CacheState.stale && retained.value != null) {
        final rows = _decodeCachedRows(retained.value);
        if (rows != null && (isValidRows?.call(rows) ?? true)) {
          try {
            final parsed = parse(rows);
            return CacheFetchResult<T>(
              parsed,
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
            order: ParamOrder.userIdTokenDeviceId);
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
        order: ParamOrder.tokenDeviceIdUserId);
    final map = asMap(data);
    if (map == null) return false;
    return asString(map['ReturnValue']).toLowerCase() == 'true';
  }

  /// `GET /GetAttendanceRectificationReasons/{token}/{deviceId}/{userId}`.
  Future<List<RectificationReason>> fetchRectificationReasons() async {
    final data = await _api.get('/GetAttendanceRectificationReasons',
        order: ParamOrder.tokenDeviceIdUserId);
    return cleanRows(data).map(RectificationReason.fromJson).toList();
  }

  /// `GET /GetMyAttendanceRectificationRequest/{token}/{deviceId}/{userId}`.
  Future<List<RectificationRequest>> fetchRectificationRequests() async {
    final data = await _api.get('/GetMyAttendanceRectificationRequest',
        order: ParamOrder.tokenDeviceIdUserId);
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
        data: jsonEncode(body), order: ParamOrder.none);
    final root = asMap(data);
    final result = asMap(root?['SaveAttendanceRectificationResult']);
    return asInt(result?['ReturnValue']) ?? 0;
  }

  /// `GET /GetCurrentDateTime` → raw `ReturnValue` (server clock used to
  /// anchor rectification dates, matching the official attendance flow).
  Future<String?> fetchServerDateTime() async {
    final data = await _api.get('/GetCurrentDateTime', order: ParamOrder.none);
    final map = asMap(data);
    return map == null ? null : asString(map['ReturnValue']);
  }

  // ── Timetable & make-up adjustments ───────────────────────────────────────

  /// Validates that a collection endpoint returned rows (or a legitimate
  /// empty list/wrapper). Rejects non-collection and malformed payloads before
  /// they can be parsed as a successful empty result or overwrite good cache.
  List<Map<String, dynamic>> _validatedRows(dynamic data, String label) {
    if (data is List) {
      if (data.isEmpty) return const [];
      final rows = asMapList(data);
      if (rows.isEmpty) {
        throw ApiException('Malformed $label response');
      }
      return rows;
    }
    if (data is Map) {
      if (data.isEmpty) {
        throw ApiException('Malformed $label response');
      }
      for (final value in data.values) {
        if (value is List) {
          if (value.isEmpty) return const [];
          final rows = asMapList(value);
          if (rows.isEmpty) {
            throw ApiException('Malformed $label response');
          }
          return rows;
        }
      }
      return [asMap(data)!];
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
            order: ParamOrder.userIdTokenDeviceId);
        final rows = _validatedRows(data, 'timetable');
        if (rows.isNotEmpty && rows.every(isErrorRow)) {
          throw const ApiException('Timetable request failed');
        }
        return rows;
      },
      (rows) => rows,
      forceRefresh: forceRefresh,
      isValidRows: (rows) => !(rows.isNotEmpty && rows.every(isErrorRow)),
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
            order: ParamOrder.tokenDeviceIdUserId);
        final rows = _validatedRows(data, 'make-up');
        if (rows.isNotEmpty && rows.every(isErrorRow)) {
          throw const ApiException('Make-up request failed');
        }
        return rows.where((r) => !isErrorRow(r)).toList();
      },
      (rows) => rows.map(MakeupClass.fromJson).toList(),
      forceRefresh: forceRefresh,
      isValidRows: (rows) => !(rows.isNotEmpty && rows.every(isErrorRow)),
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
            order: ParamOrder.userIdTokenDeviceId, suffix: '/S');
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
            order: ParamOrder.userIdTokenDeviceId);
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
        data: body, order: ParamOrder.none);
    final root = asMap(data);
    if (root == null) return const [];
    final list = asMapList(root['GetMyMessagesHistoryResult']);
    return list.map(MessageHistoryItem.fromJson).toList();
  }
}
