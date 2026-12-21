import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/services/api_client.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_record.dart';
import 'package:lpu_touch/services/cache_service.dart';

// Phase 04B production-path tests: real AuthService/StudentService/ApiClient and
// real Hive CacheService, isolated in a temporary directory with a fake Dio
// transport, synthetic IDs/rows and an injected deterministic clock. No live
// API calls, credentials or real student data are used.

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';

Map<String, dynamic> _ttRow(String code) => {
      'AttendanceDay': 'Monday',
      'Day': 1,
      'AttendanceTime': '09:00 AM - 10:00 AM',
      'Description': 'Lecture/C:$code /G:G1 /R:26-505',
    };

Map<String, dynamic> _makeupRow(String code) => {
      'CourseCode': code,
      'GroupNo': 'G1',
      'AttendanceType': 'Lecture',
      'Category': 'Makeup',
      'LectureTime': '02:00 PM - 03:00 PM',
      'RoomNo': '14-305',
      'SectionNo': 'K20',
      'MakeupAdjustmentBy': 'Faculty',
      'MakeupAdjustmentDate': '2026-12-21',
    };

Map<String, dynamic> _announcementRow(String title) => {
      'Title': title,
      'Description': 'Synthetic announcement',
      'Date': '2026-12-21',
    };

bool _timetableHas(List<dynamic>? rows, String code) =>
    rows != null &&
    rows.any((r) => r is Map && '${r['Description']}'.contains('C:$code'));

bool _makeupsHave(List<dynamic>? rows, String code) =>
    rows != null && rows.any((r) => r is Map && r['CourseCode'] == code);

bool _announcementsHave(List<dynamic>? rows, String title) =>
    rows != null && rows.any((r) => r is Map && r['Title'] == title);

ResponseBody _jsonBody(Object? body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _FakeTransport implements HttpClientAdapter {
  final List<String> requests = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options.uri.toString());
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late DateTime now;

  Future<String> cacheKey(String name) => ApiClient().cacheKey(name);

  Future<void> failWithServerError() async {
    transport.handler =
        (_) async => _jsonBody({'error': 'down'}, status: 500);
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase04b_cache_');
    await CacheService().init(path: tempDir.path);
  });

  tearDownAll(() async {
    CacheService().debugResetClock();
    await CacheService().dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  setUp(() async {
    now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    CacheService().debugSetClock(() => now);
    await CacheService().invalidateAll();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
    });
    transport = _FakeTransport()..handler = (_) async => _jsonBody([]);
    AuthService().rawDio.httpClientAdapter = transport;
  });

  group('timetable stale fallback', () {
    test('fresh cache result is not stale and makes no request', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE500')],
          ttl: CacheService.timetableTTL);

      final result = await AuthService().fetchTimetableResult();
      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(result.writtenAt, isNull);
      expect(_timetableHas(result.data, 'CSE500'), isTrue);
      expect(transport.requests, isEmpty);
    });

    test('retained stale timetable is served on failed normal load', () async {
      final key = await cacheKey('timetable');
      final writtenAt = now;
      await CacheService().set(key, [_ttRow('CSE501')],
          ttl: CacheService.timetableTTL);

      now = now.add(const Duration(hours: 7));
      expect(await CacheService().get(key), isNull);
      expect((await CacheService().lookup(key)).state, CacheState.stale);

      await failWithServerError();
      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(result.writtenAt!.millisecondsSinceEpoch,
          writtenAt.millisecondsSinceEpoch);
      expect(_timetableHas(result.data, 'CSE501'), isTrue);
      expect(transport.requests, hasLength(1));

      // Serving stale data must not rewrite the record, extend retention or
      // expose it through the normal fresh-only read.
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(lookup.writtenAt!.millisecondsSinceEpoch,
          writtenAt.millisecondsSinceEpoch);
      expect(await CacheService().get(key), isNull);
    });

    test('exact freshness boundary becomes eligible stale fallback', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE502')],
          ttl: CacheService.timetableTTL);

      now = now.add(CacheService.timetableTTL);
      await failWithServerError();
      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(_timetableHas(result.data, 'CSE502'), isTrue);
    });

    test('permanently expired timetable is never served', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE503')],
          ttl: CacheService.timetableTTL);

      now = now.add(const Duration(hours: 48));
      await failWithServerError();
      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
    });

    test('forced refresh bypasses retained stale cache and returns null on failure',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE504')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      await failWithServerError();
      final failed =
          await AuthService().fetchTimetableResult(forceRefresh: true);

      expect(failed, isNull);
      expect(transport.requests, hasLength(1));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect((lookup.value as List).first['Description'], contains('CSE504'));
    });

    test('successful normal load replaces stale cache with fresh data',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE505')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      transport.handler = (_) async => _jsonBody([_ttRow('CSE506')]);
      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(result.writtenAt, isNull);
      expect(_timetableHas(result.data, 'CSE506'), isTrue);
      expect(transport.requests, hasLength(1));

      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.fresh);
      expect(lookup.writtenAt!.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE506'), isTrue);
    });

    test('shape-invalid retained payload is not served', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, ['not-a-row'],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      await failWithServerError();
      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
    });

    test('error-only retained payload is not served', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [
        {'Error': 'synthetic error'}
      ], ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      await failWithServerError();
      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
    });

    test('stale fallback respects retention after repeated failures', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE507')],
          ttl: CacheService.timetableTTL);
      await failWithServerError();

      now = now.add(const Duration(hours: 24));
      final withinRetention = await AuthService().fetchTimetableResult();
      expect(withinRetention, isNotNull);
      expect(withinRetention!.isStale, isTrue);

      now = now.add(const Duration(hours: 24));
      final atRetentionLimit = await AuthService().fetchTimetableResult();
      expect(atRetentionLimit, isNull);
    });
  });

  group('makeup stale fallback', () {
    test('retained stale makeups are served on failed normal load', () async {
      final key = await cacheKey('makeups');
      final writtenAt = now;
      await CacheService().set(key, [_makeupRow('CSE520')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      await failWithServerError();
      final result = await AuthService().fetchMakeupAdjustmentsResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(result.writtenAt!.millisecondsSinceEpoch,
          writtenAt.millisecondsSinceEpoch);
      expect(_makeupsHave(result.data, 'CSE520'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('makeups expire at 24 hours and are never served after that',
        () async {
      final key = await cacheKey('makeups');
      await CacheService().set(key, [_makeupRow('CSE521')],
          ttl: CacheService.timetableTTL);
      await failWithServerError();

      now = now.add(const Duration(hours: 24) - const Duration(milliseconds: 1));
      final justBefore = await AuthService().fetchMakeupAdjustmentsResult();
      expect(justBefore, isNotNull);
      expect(justBefore!.isStale, isTrue);

      now = now.add(const Duration(milliseconds: 1));
      final atLimit = await AuthService().fetchMakeupAdjustmentsResult();
      expect(atLimit, isNull);
    });

    test('forced makeup refresh bypasses stale cache and returns null on failure',
        () async {
      final key = await cacheKey('makeups');
      await CacheService().set(key, [_makeupRow('CSE522')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      await failWithServerError();
      final failed = await AuthService()
          .fetchMakeupAdjustmentsResult(forceRefresh: true);

      expect(failed, isNull);
      expect(transport.requests, hasLength(1));
      expect((await CacheService().lookup(key)).state, CacheState.stale);
    });
  });

  group('non-schedule and sensitive domains', () {
    test('expired announcements are not served through stale fallback',
        () async {
      final key = await cacheKey('announcements');
      await CacheService().set(key, [_announcementRow('Synthetic old')],
          ttl: CacheService.announcementsTTL);
      now = now.add(const Duration(hours: 1));
      expect((await CacheService().lookup(key)).state, CacheState.expired);

      await failWithServerError();
      final result = await AuthService().fetchAnnouncements();
      expect(result, isNull);
      expect(transport.requests, hasLength(1));

      // No silent stale write occurred either.
      expect(await CacheService().getStale(key), isNull);
    });

    test('expired credentials and QR cache are not returned stale', () async {
      const bearerKey = 'bearer_token';
      const qrKey = 'student_qr';
      await CacheService().set(bearerKey, 'Bearer synthetic',
          ttl: CacheService.bearerTokenTTL);
      await CacheService().set(qrKey, 'synthetic-qr',
          ttl: CacheService.qrDataTTL);
      now = now.add(const Duration(hours: 2));

      expect((await CacheService().lookup(bearerKey)).state,
          CacheState.expired);
      expect((await CacheService().lookup(qrKey)).state, CacheState.expired);
      expect(await CacheService().getStale(bearerKey), isNull);
      expect(await CacheService().getStale(qrKey), isNull);
    });
  });

  test('makeup stale rows are exposed in raw form through AuthService',
      () async {
    final key = await cacheKey('makeups');
    await CacheService().set(key, [_makeupRow('CSE530')],
        ttl: CacheService.timetableTTL);
    now = now.add(const Duration(hours: 7));
    await failWithServerError();

    final raw = await AuthService().fetchMakeupAdjustments();
    expect(_makeupsHave(raw, 'CSE530'), isTrue);
  });

  test('announcement fresh cache still returns normally', () async {
    final key = await cacheKey('announcements');
    await CacheService().set(key, [_announcementRow('Synthetic fresh')],
        ttl: CacheService.announcementsTTL);

    final fresh = await AuthService().fetchAnnouncements();
    expect(_announcementsHave(fresh, 'Synthetic fresh'), isTrue);
    expect(transport.requests, isEmpty);
  });
}
