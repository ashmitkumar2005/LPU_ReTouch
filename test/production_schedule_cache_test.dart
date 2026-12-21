import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/services/api_client.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

// Isolated production-path tests: real AuthService/StudentService/ApiClient
// wrappers and the real Hive-backed CacheService, with a fake Dio transport.
// Temporary cache directory + mocked secure storage contain only synthetic
// values; no live API calls or real student data are used.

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

bool _timetableHas(List<dynamic>? rows, String code) =>
    rows != null &&
    rows.any((r) => r is Map && '${r['Description']}'.contains('C:$code'));

bool _makeupsHave(List<dynamic>? rows, String code) =>
    rows != null && rows.any((r) => r is Map && r['CourseCode'] == code);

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

  Future<String> cacheKey(String name) => ApiClient().cacheKey(name);

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase03_cache_');
    await CacheService().init(path: tempDir.path);
  });

  tearDownAll(() async {
    await CacheService().dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  setUp(() async {
    await CacheService().invalidateAll();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
    });
    transport = _FakeTransport()..handler = (_) async => _jsonBody([]);
    AuthService().rawDio.httpClientAdapter = transport;
  });

  group('timetable production path', () {
    test(
        'unexpired 6h cache is served without network; forceRefresh bypasses '
        'and updates; failures preserve; empty response replaces', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE414')],
          ttl: CacheService.timetableTTL);

      // Normal load: unexpired cache, no transport request.
      final cached = await AuthService().fetchTimetable();
      expect(_timetableHas(cached, 'CSE414'), isTrue);
      expect(transport.requests, isEmpty);

      // Manual refresh: bypasses the valid cache and updates data + cache.
      transport.handler = (_) async => _jsonBody([_ttRow('CSE416')]);
      final refreshed = await AuthService().fetchTimetable(forceRefresh: true);
      expect(_timetableHas(refreshed, 'CSE416'), isTrue);
      expect(_timetableHas(refreshed, 'CSE414'), isFalse);
      expect(transport.requests, hasLength(1));

      // Subsequent normal load serves the updated cache, no new request.
      final afterRefresh = await AuthService().fetchTimetable();
      expect(_timetableHas(afterRefresh, 'CSE416'), isTrue);
      expect(_timetableHas(afterRefresh, 'CSE414'), isFalse);
      expect(transport.requests, hasLength(1));

      // Failed forced refresh (non-transient 500: single attempt) returns
      // null and preserves both the displayed/cached CSE416 entry.
      transport.handler = (_) async => _jsonBody({'error': 'down'}, status: 500);
      final failed = await AuthService().fetchTimetable(forceRefresh: true);
      expect(failed, isNull);
      expect(transport.requests, hasLength(2));

      final afterFailure = await AuthService().fetchTimetable();
      expect(_timetableHas(afterFailure, 'CSE416'), isTrue);
      expect(transport.requests, hasLength(2));
      final storedAfterFailure = await CacheService().get(key);
      expect(_timetableHas(storedAfterFailure as List<dynamic>, 'CSE416'),
          isTrue);

      // Legitimate successful empty response replaces cached classes.
      transport.handler = (_) async => _jsonBody([]);
      final emptied = await AuthService().fetchTimetable(forceRefresh: true);
      expect(emptied, isNotNull);
      expect(emptied, isEmpty);
      expect(transport.requests, hasLength(3));

      final afterEmpty = await AuthService().fetchTimetable();
      expect(afterEmpty, isNotNull);
      expect(afterEmpty, isEmpty);
      expect(transport.requests, hasLength(3));
      final storedAfterEmpty = await CacheService().get(key);
      expect(storedAfterEmpty, isNotNull);
      expect(storedAfterEmpty as List<dynamic>, isEmpty);
    });

    test('malformed forced response does not overwrite valid cache', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE417')],
          ttl: CacheService.timetableTTL);

      transport.handler = (_) async => _jsonBody(['not-a-row']);
      final malformed = await AuthService().fetchTimetable(forceRefresh: true);
      expect(malformed, isNull);
      expect(transport.requests, hasLength(1));

      final afterMalformed = await AuthService().fetchTimetable();
      expect(_timetableHas(afterMalformed, 'CSE417'), isTrue);
      expect(transport.requests, hasLength(1));
      final stored = await CacheService().get(key);
      expect(_timetableHas(stored as List<dynamic>, 'CSE417'), isTrue);
    });

    test('transient transport failure follows existing retry policy (3 total '
        'attempts) and preserves valid cache', () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE418')],
          ttl: CacheService.timetableTTL);

      transport.handler = (options) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          error: 'offline',
        );
      };
      final failed = await AuthService().fetchTimetable(forceRefresh: true);
      expect(failed, isNull);
      // 1 initial + ApiConfig.maxRetries (2) = 3 attempts.
      expect(transport.requests, hasLength(3));

      final afterFailure = await AuthService().fetchTimetable();
      expect(_timetableHas(afterFailure, 'CSE418'), isTrue);
      expect(transport.requests, hasLength(3));
    });

    test('forced refresh does not invalidate unrelated cache keys', () async {
      final timetableKey = await cacheKey('timetable');
      final makeupKey = await cacheKey('makeups');
      const otherKey = 'unrelated_probe_key';
      await CacheService().set(timetableKey, [_ttRow('CSE419')],
          ttl: CacheService.timetableTTL);
      await CacheService().set(makeupKey, [_makeupRow('CSE490')],
          ttl: CacheService.timetableTTL);
      await CacheService().set(otherKey, {'kept': true},
          ttl: CacheService.timetableTTL);

      transport.handler = (_) async => _jsonBody([_ttRow('CSE420')]);
      final refreshed = await AuthService().fetchTimetable(forceRefresh: true);
      expect(_timetableHas(refreshed, 'CSE420'), isTrue);
      expect(transport.requests, hasLength(1));

      final makeupsStill = await CacheService().get(makeupKey);
      expect(_makeupsHave(makeupsStill as List<dynamic>, 'CSE490'), isTrue);
      final otherStill = await CacheService().get(otherKey);
      expect(otherStill, {'kept': true});
    });

    test('manual refresh after cache TTL bypasses cache and updates data',
        () async {
      final key = await cacheKey('timetable');
      await CacheService().set(key, [_ttRow('CSE430')],
          ttl: const Duration(milliseconds: 20));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(await CacheService().isExpired(key), isTrue);

      transport.handler = (_) async => _jsonBody([_ttRow('CSE431')]);
      final refreshed = await AuthService().fetchTimetable(forceRefresh: true);
      expect(_timetableHas(refreshed, 'CSE431'), isTrue);
      expect(_timetableHas(refreshed, 'CSE430'), isFalse);
      expect(transport.requests, hasLength(1));

      final normalAfter = await AuthService().fetchTimetable();
      expect(_timetableHas(normalAfter, 'CSE431'), isTrue);
      expect(transport.requests, hasLength(1));
      final stored = await CacheService().get(key);
      expect(_timetableHas(stored as List<dynamic>, 'CSE431'), isTrue);
      expect(await CacheService().isExpired(key), isFalse);
    });
  });

  group('makeup production path', () {
    test(
        'unexpired cache is served without network; forceRefresh bypasses '
        'and updates; failures preserve; empty response replaces', () async {
      final key = await cacheKey('makeups');
      await CacheService().set(key, [_makeupRow('CSE420')],
          ttl: CacheService.timetableTTL);

      final cached = await AuthService().fetchMakeupAdjustments();
      expect(_makeupsHave(cached, 'CSE420'), isTrue);
      expect(transport.requests, isEmpty);

      transport.handler = (_) async => _jsonBody([_makeupRow('CSE421')]);
      final refreshed =
          await AuthService().fetchMakeupAdjustments(forceRefresh: true);
      expect(_makeupsHave(refreshed, 'CSE421'), isTrue);
      expect(_makeupsHave(refreshed, 'CSE420'), isFalse);
      expect(transport.requests, hasLength(1));

      final afterRefresh = await AuthService().fetchMakeupAdjustments();
      expect(_makeupsHave(afterRefresh, 'CSE421'), isTrue);
      expect(transport.requests, hasLength(1));

      transport.handler = (_) async => _jsonBody({'error': 'down'}, status: 500);
      final failed =
          await AuthService().fetchMakeupAdjustments(forceRefresh: true);
      expect(failed, isNull);
      expect(transport.requests, hasLength(2));

      final afterFailure = await AuthService().fetchMakeupAdjustments();
      expect(_makeupsHave(afterFailure, 'CSE421'), isTrue);
      expect(transport.requests, hasLength(2));
      final storedAfterFailure = await CacheService().get(key);
      expect(_makeupsHave(storedAfterFailure as List<dynamic>, 'CSE421'),
          isTrue);

      transport.handler = (_) async => _jsonBody([]);
      final emptied =
          await AuthService().fetchMakeupAdjustments(forceRefresh: true);
      expect(emptied, isNotNull);
      expect(emptied, isEmpty);
      expect(transport.requests, hasLength(3));

      final afterEmpty = await AuthService().fetchMakeupAdjustments();
      expect(afterEmpty, isNotNull);
      expect(afterEmpty, isEmpty);
      expect(transport.requests, hasLength(3));
      final storedAfterEmpty = await CacheService().get(key);
      expect(storedAfterEmpty, isNotNull);
      expect(storedAfterEmpty as List<dynamic>, isEmpty);
    });

    test('malformed forced makeup response preserves valid cache', () async {
      final key = await cacheKey('makeups');
      await CacheService().set(key, [_makeupRow('CSE422')],
          ttl: CacheService.timetableTTL);

      transport.handler = (_) async => _jsonBody(['not-a-row']);
      final malformed =
          await AuthService().fetchMakeupAdjustments(forceRefresh: true);
      expect(malformed, isNull);
      expect(transport.requests, hasLength(1));

      final afterMalformed = await AuthService().fetchMakeupAdjustments();
      expect(_makeupsHave(afterMalformed, 'CSE422'), isTrue);
      expect(transport.requests, hasLength(1));
      final stored = await CacheService().get(key);
      expect(_makeupsHave(stored as List<dynamic>, 'CSE422'), isTrue);
    });
  });
}
