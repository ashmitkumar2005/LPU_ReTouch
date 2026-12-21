import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/services/academic_service.dart';
import 'package:lpu_touch/services/api_client.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_record.dart';
import 'package:lpu_touch/services/cache_service.dart';
import 'package:lpu_touch/services/campus_service.dart';
import 'package:lpu_touch/services/engagement_service.dart';
import 'package:lpu_touch/services/fee_service.dart';
import 'package:lpu_touch/services/student_service.dart';

// Phase 05A production-path tests: real AuthService/ApiClient/service wrappers
// with a fake Dio transport, isolated temporary Hive storage, synthetic
// credentials/rows and no live API calls or real student data.

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';

Map<String, dynamic> _ttRow(String code) => {
      'AttendanceDay': 'Monday',
      'Day': 1,
      'AttendanceTime': '09:00 AM - 10:00 AM',
      'Description': 'Lecture/C:$code /G:G1 /R:26-505',
    };

bool _timetableHas(List<dynamic>? rows, String code) =>
    rows != null &&
    rows.any((r) => r is Map && '${r['Description']}'.contains('C:$code'));

ResponseBody _jsonBody(Object? body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

ResponseBody _textBody(String body, {int status = 200}) =>
    ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['text/plain'],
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

DioException _dioFailure(
  RequestOptions options,
  DioExceptionType type, {
  Response<dynamic>? response,
  Object? error,
}) =>
    DioException(
      requestOptions: options,
      type: type,
      response: response,
      error: error ?? type.name,
    );

Matcher _apiFailure(ApiFailureKind kind, {int? statusCode}) => isA<ApiException>()
    .having((e) => e.failureKind, 'failureKind', kind)
    .having((e) => e.statusCode, 'statusCode', statusCode);

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late DateTime now;

  Future<String> cacheKey(String name) => ApiClient().cacheKey(name);

  Future<void> seedBearer() => CacheService().set(
        'bearer_token',
        'Bearer SYN-JWT',
        ttl: CacheService.bearerTokenTTL,
      );

  Future<void> seedStaleTimetable(String code) async {
    final key = await cacheKey('timetable');
    await CacheService().set(key, [_ttRow(code)],
        ttl: CacheService.timetableTTL);
    now = now.add(const Duration(hours: 7));
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase05a_retry_');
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

  group('A. safe-read retry policy', () {
    test('safeRead GET retries transient connection error and succeeds on '
        'third attempt (max 3 attempts)', () async {
      transport.handler = (options) async {
        if (transport.requests.length < 3) {
          throw _dioFailure(options, DioExceptionType.connectionError);
        }
        return _jsonBody({'ok': true});
      };

      final result = await ApiClient().get(
        '/StudentTimeTableForService',
        policy: RequestPolicy.safeRead,
      );

      expect(result, {'ok': true});
      expect(transport.requests, hasLength(3));
    });

    test('safeRead GET retries connection, send and receive timeouts',
        () async {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        transport.requests.clear();
        transport.handler = (options) async {
          if (transport.requests.length == 1) {
            throw _dioFailure(options, type);
          }
          return _jsonBody([]);
        };

        final result = await ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        );

        expect(result, isEmpty, reason: '$type');
        expect(transport.requests, hasLength(2), reason: '$type');
      }
    });

    test('safeRead GET stops after max 2 retries with connection failure',
        () async {
      transport.handler =
          (options) async => throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(3));
    });

    test('safeRead GET success on first attempt makes one request', () async {
      transport.handler = (_) async => _jsonBody({'items': []});

      final result = await ApiClient().get(
        '/StudentTimeTableForService',
        policy: RequestPolicy.safeRead,
      );

      expect(result, {'items': []});
      expect(transport.requests, hasLength(1));
    });

    test('unknown Dio error with null status is not automatically transient',
        () async {
      transport.handler =
          (options) async => throw _dioFailure(options, DioExceptionType.unknown);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.unknown)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('safeRead GET does not retry HTTP 500/502/503/504', () async {
      for (final status in [500, 502, 503, 504]) {
        transport.requests.clear();
        transport.handler =
            (_) async => _jsonBody({'error': 'down'}, status: status);

        await expectLater(
          ApiClient().get(
            '/StudentTimeTableForService',
            policy: RequestPolicy.safeRead,
          ),
          throwsA(_apiFailure(ApiFailureKind.http, statusCode: status)),
          reason: 'HTTP $status',
        );
        expect(transport.requests, hasLength(1), reason: 'HTTP $status');
      }
    });

    test('safeRead GET does not retry HTTP 400/403/404/409/422', () async {
      for (final status in [400, 403, 404, 409, 422]) {
        transport.requests.clear();
        transport.handler =
            (_) async => _jsonBody({'error': 'client'}, status: status);

        await expectLater(
          ApiClient().get(
            '/StudentTimeTableForService',
            policy: RequestPolicy.safeRead,
          ),
          throwsA(_apiFailure(ApiFailureKind.http, statusCode: status)),
          reason: 'HTTP $status',
        );
        expect(transport.requests, hasLength(1), reason: 'HTTP $status');
      }
    });

    test('unknown/default GET policy is no-retry', () async {
      transport.handler =
          (options) async => throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        ApiClient().get('/StudentTimeTableForService'),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('authentication, mutation and noRetry GET policies never retry',
        () async {
      for (final policy in [
        RequestPolicy.authentication,
        RequestPolicy.mutation,
        RequestPolicy.noRetry,
      ]) {
        transport.requests.clear();
        transport.handler = (options) async =>
            throw _dioFailure(options, DioExceptionType.connectionError);

        await expectLater(
          ApiClient().get(
            '/StudentTimeTableForService',
            policy: policy,
          ),
          throwsA(_apiFailure(ApiFailureKind.connection)),
          reason: '$policy',
        );
        expect(transport.requests, hasLength(1), reason: '$policy');
      }
    });
  });

  group('B. mutation safety', () {
    test('mutation POST does not retry connection timeout', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionTimeout);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.timeout)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not retry send timeout', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.sendTimeout);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.timeout)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not retry connection error', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not retry unknown null-status error', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.unknown);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.unknown)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not retry HTTP 500', () async {
      transport.handler =
          (_) async => _jsonBody({'error': 'server'}, status: 500);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.http, statusCode: 500)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not retry HTTP 401', () async {
      transport.handler =
          (_) async => _jsonBody({'error': 'unauthorized'}, status: 401);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.failureKind, 'kind',
                  ApiFailureKind.unauthorized)
              .having((e) => e.isSessionExpired, 'sessionExpired', isTrue)
              .having((e) => e.statusCode, 'status', 401),
        ),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not replay after lost response', () async {
      transport.handler = (options) async {
        // Server may have received the mutation; response is lost.
        throw _dioFailure(options, DioExceptionType.receiveTimeout);
      };

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.timeout)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation POST does not retry HTTP 400/403/404/409/422', () async {
      for (final status in [400, 403, 404, 409, 422]) {
        transport.requests.clear();
        transport.handler =
            (_) async => _jsonBody({'error': 'client'}, status: status);

        await expectLater(
          ApiClient().post(
            '/SaveAttendanceRectification',
            data: '{}',
            policy: RequestPolicy.mutation,
          ),
          throwsA(_apiFailure(ApiFailureKind.http, statusCode: status)),
          reason: 'HTTP $status',
        );
        expect(transport.requests, hasLength(1), reason: 'HTTP $status');
      }
    });

    test('POST default policy is no-retry', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        ApiClient().post('/SaveAttendanceRectification', data: '{}'),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('POST is never retried even if caller passes safeRead', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation programming exception is not retried', () async {
      transport.handler = (_) async =>
          throw StateError('synthetic programming failure');

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.unknown)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('mutation business rejection response is not retried', () async {
      transport.handler = (_) async => _jsonBody({
            'SaveAttendanceRectificationResult': {'ReturnValue': 0},
            'message': 'Rejected by business rule',
          });

      final result = await ApiClient().post(
        '/SaveAttendanceRectification',
        data: '{}',
        policy: RequestPolicy.mutation,
      );

      expect(result['message'], 'Rejected by business rule');
      expect(transport.requests, hasLength(1));
    });

    test('mutation 401 triggers auth recovery but never replays mutation',
        () async {
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': _userId,
        'lpu_token': _token,
        'lpu_password': 'SYN-PASSWORD',
        'lpu_deviceId': _deviceId,
      });
      final profileDone = Completer<void>();
      var mutationCalls = 0;
      var pvrCalls = 0;
      transport.handler = (options) async {
        final url = options.uri.toString();
        if (url.contains('/SaveAttendanceRectification')) {
          mutationCalls++;
          return _jsonBody({'error': 'unauthorized'}, status: 401);
        }
        if (url.endsWith('/PVR')) {
          pvrCalls++;
          return _jsonBody({
            'PVRResult': jsonEncode([
              {'AccessToken': 'SYN-NEW-TOKEN', 'RegNo': _userId},
            ]),
          });
        }
        if (url.contains('StudentBasicInfoForService')) {
          if (!profileDone.isCompleted) profileDone.complete();
          return _jsonBody([]);
        }
        return _jsonBody([]);
      };
      final beforeRefresh = AuthService.sessionRefreshes.value;

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(_apiFailure(ApiFailureKind.unauthorized, statusCode: 401)),
      );
      await profileDone.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );

      expect(mutationCalls, 1);
      expect(pvrCalls, 1);
      expect(AuthService.sessionRefreshes.value, greaterThan(beforeRefresh));
      expect(transport.requests.where((u) => u.contains('SaveAttendance')), hasLength(1));
    });

    test('mutation session-expired body triggers auth recovery without replay',
        () async {
      transport.handler = (_) async =>
          _jsonBody([{'Error': 'Session Expired'}], status: 200);

      await expectLater(
        ApiClient().post(
          '/SaveAttendanceRectification',
          data: '{}',
          policy: RequestPolicy.mutation,
        ),
        throwsA(isA<ApiException>()),
      );
      expect(transport.requests, hasLength(1));
    });
  });

  group('C. side-effecting GET and POST read-shaped endpoints', () {
    test('actual generateLeaveOTP wrapper is never retried', () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        CampusService().generateLeaveOTP(),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('/api/HL/GenerateLeaveOTP'));
    });

    test('validateLeaveOTP wrapper is never retried', () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        CampusService().validateLeaveOTP('123456'),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('/api/HL/ValidateLeaveOTP/123456'));
    });

    test('fetchContinueFeePaymentLink side-effecting GET is never retried',
        () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        FeeService().fetchContinueFeePaymentLink(
          registrationNumber: _userId,
          studentName: 'Synthetic Student',
          email: 'syn@example.invalid',
          mobile: '0000000000',
          caTotalFee: '0',
          session: 'SYN-SESSION',
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('GetDEPaymentLink'));
    });

    test('validateBasicsTestKey side-effecting GET is never retried',
        () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        EngagementService().validateBasicsTestKey('SYN-KEY'),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('ValidateTestKey'));
    });

    test('POST read-shaped GetMyMessagesHistory is never retried', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        StudentService().fetchMessageHistory(subject: 'Synthetic'),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('GetMyMessagesHistory'));
    });

    test('POST read-shaped GetDEContinueFee is never retried', () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        FeeService().fetchContinueFee(),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('GetDEContinueFee'));
    });
  });

  group('D. permanent, special and cancellation failures', () {
    test('HTTP 401 on safeRead is not retried and maps to session expiry',
        () async {
      transport.handler =
          (_) async => _jsonBody({'error': 'unauthorized'}, status: 401);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.failureKind, 'kind',
                  ApiFailureKind.unauthorized)
              .having((e) => e.isSessionExpired, 'sessionExpired', isTrue)
              .having((e) => e.statusCode, 'status', 401),
        ),
      );
      expect(transport.requests, hasLength(1));
    });

    test('session-expired response body is not retried', () async {
      transport.handler = (_) async =>
          _jsonBody([{'Error': 'Session Expired'}], status: 200);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(isA<ApiException>()),
      );
      expect(transport.requests, hasLength(1));
    });

    test('QuitApp revocation is not retried and forces logout', () async {
      transport.handler = (_) async =>
          _jsonBody([{'QuitApp': 'Yes'}], status: 200);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.unauthorized, statusCode: 401)),
      );
      expect(transport.requests, hasLength(1));
      expect(await ApiClient().readToken(), isNull);
    });

    test('certificate failure is not retried', () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.badCertificate);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.unknown)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('malformed non-JSON response is not retried and maps to decode',
        () async {
      transport.handler = (_) async => _textBody('not-json', status: 200);

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.decode, statusCode: 200)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('safeRead programming exception is not retried', () async {
      transport.handler = (_) async =>
          throw StateError('synthetic programming failure');

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.unknown)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('safeRead business rejection response is not retried', () async {
      transport.handler = (_) async => _jsonBody({
            'ReturnValue': 0,
            'message': 'Rejected by business rule',
          });

      final result = await ApiClient().get(
        '/StudentTimeTableForService',
        policy: RequestPolicy.safeRead,
      );

      expect(result['message'], 'Rejected by business rule');
      expect(transport.requests, hasLength(1));
    });

    test('cancellation during backoff stops retry and returns cancelled',
        () async {
      final cancelToken = CancelToken();
      transport.handler = (options) async {
        Future<void>.delayed(
          const Duration(milliseconds: 30),
          () => cancelToken.cancel('synthetic cancel during backoff'),
        );
        throw _dioFailure(options, DioExceptionType.connectionError);
      };

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
          cancelToken: cancelToken,
        ),
        throwsA(_apiFailure(ApiFailureKind.cancelled)),
      );
      expect(transport.requests, hasLength(1));
    });

    test('pre-cancelled request makes no attempt and returns cancelled',
        () async {
      final cancelToken = CancelToken()..cancel('synthetic pre-cancel');

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
          cancelToken: cancelToken,
        ),
        throwsA(_apiFailure(ApiFailureKind.cancelled)),
      );
      expect(transport.requests, isEmpty);
    });

    test('cancelled request never becomes stale fallback success', () async {
      await seedStaleTimetable('CSE905');
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.cancel);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
      final key = await cacheKey('timetable');
      expect((await CacheService().lookup(key)).state, CacheState.stale);
    });

    test('logout during backoff prevents retry', () async {
      final logoutDone = Completer<void>();
      transport.handler = (options) async {
        Future<void>.delayed(const Duration(milliseconds: 30), () async {
          await AuthService().logout();
          if (!logoutDone.isCompleted) logoutDone.complete();
        });
        throw _dioFailure(options, DioExceptionType.connectionError);
      };

      await expectLater(
        ApiClient().get(
          '/StudentTimeTableForService',
          policy: RequestPolicy.safeRead,
        ),
        throwsA(_apiFailure(ApiFailureKind.unauthorized, statusCode: 401)),
      );
      await logoutDone.future;
      expect(transport.requests, hasLength(1));
    });
  });

  group('E. existing behavior and real call-site policy', () {
    test('Phase 03 safe-read timetable retry still makes 3 total attempts',
        () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      final result = await AuthService().fetchTimetable(forceRefresh: true);

      expect(result, isNull);
      expect(transport.requests, hasLength(3));
    });

    test('Phase 04C stale fallback on connection failure remains separate '
        'from retry policy', () async {
      await seedStaleTimetable('CSE951');
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(_timetableHas(result.data, 'CSE951'), isTrue);
      expect(transport.requests, hasLength(3));
    });

    test('Phase 04C stale fallback on HTTP 503 remains single-attempt',
        () async {
      await seedStaleTimetable('CSE952');
      transport.handler =
          (_) async => _jsonBody({'error': 'down'}, status: 503);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNotNull);
      expect(result!.isStale, isTrue);
      expect(_timetableHas(result.data, 'CSE952'), isTrue);
      expect(transport.requests, hasLength(1));
    });

    test('Phase 04C HTTP 401 still never returns stale data', () async {
      await seedStaleTimetable('CSE953');
      transport.handler =
          (_) async => _jsonBody({'error': 'unauthorized'}, status: 401);

      final result = await AuthService().fetchTimetableResult();

      expect(result, isNull);
      expect(transport.requests, hasLength(1));
    });

    test('service safeRead GET still retries transient failure', () async {
      await seedBearer();
      transport.handler = (options) async {
        if (transport.requests.length == 1) {
          throw _dioFailure(options, DioExceptionType.connectionError);
        }
        return _jsonBody({'item1': []});
      };

      final rows = await CampusService().fetchLeaveRecords(forceRefresh: true);

      expect(rows, isEmpty);
      expect(transport.requests, hasLength(2));
    });

    test('StudentService saveAttendanceRectification mutation is single-attempt',
        () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        StudentService().saveAttendanceRectification(
          rectificationDate: '2026-12-21',
          inTime: '09:00',
          outTime: '10:00',
          remarks: 'Synthetic',
          reasonId: '1',
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('SaveAttendanceRectification'));
    });

    test('AcademicService quiz submission mutation is single-attempt',
        () async {
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        AcademicService().submitQuizAnswers(
          quizId: 'SYN-QUIZ',
          answers: [
            {'questionId': '1', 'optionId': 'A'},
          ],
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('InsertQuickQuizResponse'));
    });

    test('FeeService saveFeeConsent mutation is single-attempt', () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        FeeService().saveFeeConsent(
          feePayDate: '2026-12-21',
          feeBalance: '1000',
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('SaveFeeConsent'));
    });

    test('CampusService saveLaundry mutation is single-attempt', () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        CampusService().saveLaundry(
          deviceId: _deviceId,
          items: [
            {'itemId': '1', 'itemCount': '1'},
          ],
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('SaveLaundry'));
    });

    test('EngagementService RMS creation mutation is single-attempt',
        () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        EngagementService().createRmsRequest(
          messageType: 'Complaint',
          subject: 'Synthetic',
          description: 'Synthetic RMS description',
          contactNo: '0000000000',
          categoryId: '1',
          catSubCatId: '1',
        ),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('RMSMtsInsertMessage'));
    });

    test('EngagementService markBasicsTopicRead mutation is single-attempt',
        () async {
      await seedBearer();
      transport.handler = (options) async =>
          throw _dioFailure(options, DioExceptionType.connectionError);

      await expectLater(
        EngagementService().markBasicsTopicRead('SYN-TOPIC'),
        throwsA(_apiFailure(ApiFailureKind.connection)),
      );
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single, contains('MarkTopicAsRead'));
    });
  });
}
