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
import 'package:lpu_touch/services/student_service.dart';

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

const Map<String, dynamic> _placeholderRow = {
  'AttendanceDay': 'NA',
  'AttendanceTime': '',
  'Day': 0,
  'Description': 'Dear Student, Your Timetable Will be available Shortly',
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
    CacheService().debugWriteFault = null;
    AuthService.resetForceLogout();
    await CacheService().invalidateAll();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
    });
    transport = _FakeTransport()..handler = (_) async => _jsonBody([]);
    AuthService().rawDio.httpClientAdapter = transport;
  });

  tearDown(() {
    CacheService().debugWriteFault = null;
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

  group('Phase 04C stale fallback eligibility', () {
    Future<void> seedStaleTimetable(String code) async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow(code)],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));
    }

    test('eligible connection failure returns retained timetable', () async {
      await seedStaleTimetable('CSE801');
      transport.handler = (options) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: 'offline',
        );
      };

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(_timetableHas(result.data, 'CSE801'), isTrue);
      expect(transport.requests, hasLength(3));
    });

    test('eligible connection, send and receive timeouts return retained timetable',
        () async {
      await seedStaleTimetable('CSE802');
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        transport.requests.clear();
        transport.handler = (options) async {
          throw DioException(
            requestOptions: options,
            type: type,
            error: 'timeout',
          );
        };
        final result = await AuthService().fetchTimetableResult();
        expect(result, isNotNull, reason: '$type');
        expect(result!.isStale, isTrue, reason: '$type');
        expect(_timetableHas(result.data, 'CSE802'), isTrue, reason: '$type');
        expect(transport.requests, hasLength(3), reason: '$type');
      }
    });

    test('HTTP 503 returns eligible retained timetable', () async {
      await seedStaleTimetable('CSE803');
      transport.handler =
          (_) async => _jsonBody({'error': 'down'}, status: 503);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(_timetableHas(result.data, 'CSE803'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('HTTP 500, 502 and 504 return eligible retained timetable', () async {
      await seedStaleTimetable('CSE803B');

      for (final status in [500, 502, 504]) {
        transport.requests.clear();
        transport.handler =
            (_) async => _jsonBody({'error': 'down'}, status: status);

        final result = await AuthService().fetchTimetableResult();

        expect(result, isNotNull, reason: 'HTTP $status');
        expect(result!.isStale, isTrue, reason: 'HTTP $status');
        expect(_timetableHas(result.data, 'CSE803B'), isTrue,
            reason: 'HTTP $status');
        expect(transport.requests, hasLength(1), reason: 'HTTP $status');
      }
    });

    test('HTTP 401 never returns retained schedule data', () async {
      await seedStaleTimetable('CSE804');
      transport.handler =
          (_) async => _jsonBody({'error': 'unauthorized'}, status: 401);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      expect(await CacheService().getStale(await cacheKey('timetable')),
          isNull);
    });

    test('HTTP 403 never returns retained schedule data', () async {
      await seedStaleTimetable('CSE805');
      transport.handler =
          (_) async => _jsonBody({'error': 'forbidden'}, status: 403);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      final key = await cacheKey('timetable');
      expect((await CacheService().lookup(key)).state, CacheState.stale);
    });

    test('explicit session expiration never returns retained data', () async {
      await seedStaleTimetable('CSE806');
      transport.handler = (_) async =>
          _jsonBody([{'Error': 'Session Expired'}], status: 200);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      expect(await CacheService().getStale(await cacheKey('timetable')),
          isNull);
    });

    test('session revocation never returns retained data', () async {
      await seedStaleTimetable('CSE807');
      transport.handler =
          (_) async => _jsonBody([{'QuitApp': 'Yes'}], status: 200);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      expect(await CacheService().getStale(await cacheKey('timetable')),
          isNull);
    });

    test('logged-out state never returns retained data', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final key = await cacheKey('timetable');
      expect(key, 'u:anon:timetable');
      await CacheService().set(key, [_ttRow('CSE808')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, isEmpty);
      expect((await CacheService().lookup(key)).state, CacheState.stale);
    });

    test('cancelled request never silently returns stale data', () async {
      await seedStaleTimetable('CSE809');
      transport.handler = (options) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
        );
      };

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      final key = await cacheKey('timetable');
      expect((await CacheService().lookup(key)).state, CacheState.stale);
    });

    test('unexpected programming exception never silently returns stale data',
        () async {
      await seedStaleTimetable('CSE810');
      transport.handler = (_) async {
        throw StateError('synthetic programming failure');
      };

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, isNotEmpty);
      final key = await cacheKey('timetable');
      expect((await CacheService().lookup(key)).state, CacheState.stale);
    });
  });

  group('Phase 04C cache persistence failures', () {
    test(
        'valid fresh response survives cache write exception without stale substitute or extra requests',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE820')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));
      CacheService().debugWriteFault = CacheWriteFault.writeException;
      transport.handler = (_) async => _jsonBody([_ttRow('CSE821')]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(result.writtenAt, isNull);
      expect(_timetableHas(result.data, 'CSE821'), isTrue);
      expect(_timetableHas(result.data, 'CSE820'), isFalse);
      expect(transport.requests, hasLength(1));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE820'), isTrue);
    });

    test('valid fresh response survives cache serialization failure',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE822')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));
      CacheService().debugWriteFault = CacheWriteFault.serialization;
      transport.handler = (_) async => _jsonBody([_ttRow('CSE823')]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE823'), isTrue);
      expect(transport.requests, hasLength(1));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE822'), isTrue);
    });

    test('valid fresh response survives CacheService.set returning false',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE824')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;
      transport.handler = (_) async => _jsonBody([_ttRow('CSE825')]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE825'), isTrue);
      expect(transport.requests, hasLength(1));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE824'), isTrue);
    });
  });

  group('Phase 04C schedule response validation', () {
    test('arbitrary maintenance metadata object is rejected and cache preserved',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE830')],
          ttl: CacheService.timetableTTL);

      for (final payload in [
        {'message': 'Service unavailable', 'success': false},
        {'status': 'maintenance', 'code': 503},
        {'unexpected': [_ttRow('CSE899')]},
      ]) {
        transport.handler = (_) async => _jsonBody(payload);
        final result =
            await AuthService().fetchTimetableResult(forceRefresh: true);
        expect(result, isNull);
      }
      expect(transport.requests, hasLength(3));

      final normal = await AuthService().fetchTimetableResult();
      expect(_timetableHas(normal?.data, 'CSE830'), isTrue);
      expect(transport.requests, hasLength(3));
    });

    test('explicit failure envelope containing empty list is rejected',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE831')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      for (final payload in [
        {'success': false, 'data': []},
        {'Error': 'Service unavailable', 'items': []},
      ]) {
        transport.handler = (_) async => _jsonBody(payload);
        final result = await AuthService().fetchTimetableResult();
        expect(result, isNull);
      }
      expect(transport.requests, hasLength(2));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE831'), isTrue);
    });

    test('malformed schedule response never falls back to retained stale data',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE831')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));
      transport.handler = (_) async => _jsonBody([
            _ttRow('CSE831'),
            'not-a-row',
          ]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE831'), isTrue);
    });

    test('fresh cached payload with invalid shape is ignored and refetched',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(
        key,
        [
          {'message': 'Service unavailable', 'success': false},
        ],
        ttl: CacheService.timetableTTL,
      );
      transport.handler = (_) async => _jsonBody([_ttRow('CSE839')]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE839'), isTrue);
      expect(transport.requests, hasLength(1));
      final cached = await CacheService().get(key);
      expect(_timetableHas(cached as List<dynamic>, 'CSE839'), isTrue);
      expect(_timetableHas(cached, 'CSE831'), isFalse);
      expect(cached, hasLength(1));
    });

    test('valid empty schedule remains successful', () async {
      final key = await cacheKey('timetable');
      transport.handler = (_) async => _jsonBody([]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(result.data, isEmpty);
      expect(transport.requests, hasLength(1));
      final cached = await CacheService().get(key);
      expect(cached, isA<List<dynamic>>());
      expect(cached as List<dynamic>, isEmpty);

      final second = await AuthService().fetchTimetableResult();
      expect(second?.data, isEmpty);
      expect(transport.requests, hasLength(1));
    });

    test('placeholder-only schedule remains successful', () async {
      final key = await cacheKey('timetable');
      transport.handler = (_) async => _jsonBody([_placeholderRow]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(result.data, hasLength(1));
      expect((result.data.single as Map)['AttendanceDay'], 'NA');
      expect(transport.requests, hasLength(1));
      final cached = await CacheService().get(key);
      expect(cached, isA<List<dynamic>>());
      expect((cached as List<dynamic>), hasLength(1));
    });

    test('valid wrapped schedule remains supported', () async {
      transport.handler = (_) async => _jsonBody({
            'StudentTimeTableForServiceResult': [_ttRow('CSE832')],
          });

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE832'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('legitimate wrapped empty list remains successful', () async {
      transport.handler = (_) async => _jsonBody({'data': []});

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(result.data, isEmpty);
      expect(transport.requests, hasLength(1));
    });

    test('verified single-record timetable response remains supported',
        () async {
      transport.handler = (_) async => _jsonBody(_ttRow('CSE833'));

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE833'), isTrue);
      expect(result.data, hasLength(1));
      expect(transport.requests, hasLength(1));
    });

    test('alternate WeekDay timetable row remains supported', () async {
      transport.handler = (_) async => _jsonBody([
            {
              'WeekDay': 'Wednesday',
              'AttendanceTime': '09:00 AM - 10:00 AM',
              'Description': 'Lecture/C:CSE833B /G:G1 /R:14-305',
            },
          ]);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE833B'), isTrue);
      expect((result.data.single as Map)['WeekDay'], 'Wednesday');
      expect(transport.requests, hasLength(1));
    });

    test('valid makeup schedule remains supported', () async {
      transport.handler = (_) async => _jsonBody({
            'GetMakeupandAdjustmentforStudentsResult': [
              {
                ..._makeupRow('CSE533'),
                'MakeupAdjustmentDate': '15-12-2026',
              }
            ],
          });

      final result = await AuthService().fetchMakeupAdjustmentsResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_makeupsHave(result.data, 'CSE533'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('makeup rows with all fields and supported dates remain supported',
        () async {
      const dates = [
        '2026-12-21',
        '21-12-2026',
        '12/21/2026',
        '21 December 2026',
        '21.12.2026',
      ];
      final rows = [
        for (var i = 0; i < dates.length; i++)
          {
            ..._makeupRow('CSE533${i + 1}'),
            'MakeupAdjustmentDate': dates[i],
          },
      ];
      transport.handler = (_) async => _jsonBody(rows);

      final result = await StudentService().fetchMakeupsResult();

      expect(result.isStale, isFalse);
      expect(result.data, hasLength(dates.length));
      expect(
        result.data.map((m) => m.courseCode).toSet(),
        {
          for (var i = 0; i < dates.length; i++) 'CSE533${i + 1}',
        },
      );
      expect(result.data.every((m) => m.parsedDate != null), isTrue);
      expect(result.data.every((m) => m.groupNo == 'G1'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('malformed mixed collection is rejected and preserves valid cache',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE834')],
          ttl: CacheService.timetableTTL);
      transport.handler =
          (_) async => _jsonBody([_ttRow('CSE835'), 'not-a-row']);

      final result =
          await AuthService().fetchTimetableResult(forceRefresh: true);

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      final normal = await AuthService().fetchTimetableResult();
      expect(_timetableHas(normal?.data, 'CSE834'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('invalid retained schedule data is never served', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(
        key,
        [
          {'message': 'Service unavailable', 'success': false},
        ],
        ttl: CacheService.timetableTTL,
      );
      now = now.add(const Duration(hours: 7));
      await failWithServerError();

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
    });

    test('additional informational fields do not break schedule parsing',
        () async {
      final row = {
        ..._ttRow('CSE836'),
        'UpdatedAt': '2026-12-21T10:00:00',
        'ExtraInfo': {'source': 'synthetic'},
      };
      transport.handler = (_) async => _jsonBody({
            'success': true,
            'message': 'Loaded',
            'data': [row],
          });

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isFalse);
      expect(_timetableHas(result.data, 'CSE836'), isTrue);
      expect(transport.requests, hasLength(1));
    });
  });

  group('Phase 04C account safety', () {
    test('account mismatch prevents stale-cache delivery', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE840')],
          ttl: CacheService.timetableTTL);
      now = now.add(const Duration(hours: 7));

      transport.handler = (_) async {
        await const FlutterSecureStorage()
            .write(key: 'lpu_userId', value: 'SYN-OTHER');
        return _jsonBody({'error': 'down'}, status: 500);
      };

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(_timetableHas(lookup.value as List<dynamic>, 'CSE840'), isTrue);
    });
  });
}
