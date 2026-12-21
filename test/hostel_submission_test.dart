import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:lpu_touch/screens/hostel_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';
const String _leaveUncertain =
    "We couldn't confirm your submission. Please check your leave history before submitting again.";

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

DioException _dioFailure(RequestOptions options, DioExceptionType type) =>
    DioException(
      requestOptions: options,
      type: type,
      error: type.name,
    );

class _RecordedRequest {
  final String method;
  final String url;
  final Object? data;

  const _RecordedRequest(this.method, this.url, this.data);
}

class _FakeTransport implements HttpClientAdapter {
  final List<_RecordedRequest> requests = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(
      _RecordedRequest(options.method, options.uri.toString(), options.data),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<ResponseBody> _defaultHandler(RequestOptions options) async {
  final path = options.uri.path;
  if (path.contains('/api/HL/GetLeaveBalance/')) {
    return _jsonBody({
      'item1': [
        {'total': '10', 'availed': '2', 'balance': '8'},
      ],
    });
  }
  if (path.contains('/api/HL/GetLeaveRecord')) {
    return _jsonBody({'item1': []});
  }
  if (path.contains('/api/HL/GetLeaveType')) {
    return _jsonBody({
      'item1': [
        {'Id': 'LT1', 'Name': 'Casual Leave'},
      ],
    });
  }
  if (path.contains('/api/HL/GetReasonType')) {
    return _jsonBody({
      'item1': [
        {'Id': 'R1', 'Name': 'Family'},
      ],
    });
  }
  if (path.contains('/api/HL/GetLeaveTypeDates')) {
    return _jsonBody({'item1': []});
  }
  if (path.contains('/api/HL/GetLeaveGateStatus')) {
    return _jsonBody({'item1': []});
  }
  if (path.contains('/api/HL/GetStudentInfo')) {
    return _jsonBody({
      'item1': [
        {'Name': 'Test Student'},
      ],
    });
  }
  if (path.contains('/api/Student/GetHostelAtt')) {
    return _jsonBody({'item1': []});
  }
  if (path.contains('/api/HL/GenerateLeaveOTP')) {
    return _jsonBody({'status': 'success'});
  }
  if (path.contains('/api/HL/InsertLeaveApplication')) {
    return _jsonBody({'status': 'success', 'message': 'Leave applied'});
  }
  return _jsonBody([]);
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;

  int countOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).length;

  List<_RecordedRequest> requestsOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).toList();

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase05b1_hostel_');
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
    await CacheService().invalidateAll();
    CacheService().debugWriteFault = null;
    AuthService.resetForceLogout();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
    });
    await CacheService().set(
      'bearer_token',
      'Bearer SYN-JWT',
      ttl: CacheService.bearerTokenTTL,
    );
    // Seed read caches so the screen's initial load resolves without Hive disk
    // writes inside the widget-test fake-async zone. Submission endpoints are
    // uncached and still exercise the real service/transport path.
    await CacheService().set(
      'u:$_userId:leave_balance_false',
      {
        'item1': [
          {'total': '10', 'availed': '2', 'balance': '8'},
        ],
      },
      ttl: CacheService.generalTTL,
    );
    await CacheService().set(
      'u:$_userId:leave_balance_true',
      {
        'item1': [
          {'total': '5', 'availed': '1', 'balance': '4'},
        ],
      },
      ttl: CacheService.generalTTL,
    );
    await CacheService().set(
      'u:$_userId:leave_records',
      {'item1': []},
      ttl: CacheService.generalTTL,
    );
    await CacheService().set(
      'u:$_userId:hostel_attendance',
      {'item1': []},
      ttl: CacheService.generalTTL,
    );
    await CacheService().set(
      'u:$_userId:leave_types',
      {
        'item1': [
          {'Id': 'LT1', 'Name': 'Casual Leave'},
        ],
      },
      ttl: CacheService.generalTTL,
    );
    // Cache writes are already covered by cache/lifecycle tests. Skipping
    // Hive disk writes here keeps widget-test fake-async teardown deterministic.
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;
    transport = _FakeTransport()..handler = _defaultHandler;
    AuthService().rawDio.httpClientAdapter = transport;
  });

  Future<void> pumpHostel(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: HostelScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Hostel & Leave'), findsOneWidget);
  }

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    int maxPumps = 80,
  }) async {
    for (var i = 0; i < maxPumps && !condition(); i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  // Dialogs can appear while the form's busy spinner is animating, so use
  // bounded pumps instead of pumpAndSettle until the guard is released.
  Future<void> pumpDialogOpen(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openApplyTab(WidgetTester tester) async {
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
  }

  Future<void> selectLeaveTypeAndOpenApply(WidgetTester tester) async {
    await tester.tap(find.text('Leave Info'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Casual Leave'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
  }

  Future<void> pickDateTime(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> enterByHint(
    WidgetTester tester,
    String hint,
    String text,
  ) async {
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint,
    );
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, text);
  }

  Future<void> prepareLeaveForm(WidgetTester tester) async {
    await selectLeaveTypeAndOpenApply(tester);
    await pickDateTime(tester, 'From (date & time)');
    await pickDateTime(tester, 'To (date & time)');
    await enterByHint(tester, 'Mobile number', '9999999999');
    await enterByHint(tester, 'Address', 'Synthetic Hostel Block A');
    await enterByHint(tester, 'Reason', 'Synthetic family visit');
    await tester.pumpAndSettle();
  }

  Finder submitButtonFinder() =>
      find.widgetWithText(ElevatedButton, 'Submit Leave Application');

  Finder otpButtonFinder() =>
      find.widgetWithText(TextButton, 'Generate OTP');

  Future<void> ensureVisibleAndSettle(
    WidgetTester tester,
    Finder finder,
  ) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  String textOfHint(WidgetTester tester, String hint) {
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint,
    );
    return tester.widget<TextField>(field).controller?.text ?? '';
  }

  group('B. OTP generation', () {
    testWidgets('11. ten rapid OTP button taps create exactly one request',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/GenerateLeaveOTP')) {
          return gate.future;
        }
        return _defaultHandler(options);
      };

      final button = otpButtonFinder();
      await ensureVisibleAndSettle(tester, button);
      for (var i = 0; i < 10; i++) {
        await tester.tap(button, warnIfMissed: false);
      }
      await pumpUntil(tester, () => countOf('GenerateLeaveOTP') == 1);
      await tester.pump(const Duration(milliseconds: 50));

      expect(countOf('GenerateLeaveOTP'), 1);
      gate.complete(_jsonBody({'ReturnValue': 'OTP sent'}));
      await tester.pumpAndSettle();
      expect(countOf('GenerateLeaveOTP'), 1);
    });

    testWidgets('12. OTP button disables while generation is pending',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/GenerateLeaveOTP')) {
          return gate.future;
        }
        return _defaultHandler(options);
      };

      final button = otpButtonFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await pumpUntil(tester, () => countOf('GenerateLeaveOTP') == 1);
      await tester.pump();

      final pending = tester.widget<TextButton>(otpButtonFinder());
      expect(pending.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(otpButtonFinder()).onPressed, isNotNull);
      expect(countOf('GenerateLeaveOTP'), 1);
    });

    testWidgets('13. OTP generation timeout does not automatically retry',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/GenerateLeaveOTP')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return _defaultHandler(options);
      };

      final button = otpButtonFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(countOf('GenerateLeaveOTP'), 1);
      expect(find.textContaining("We couldn't confirm the OTP request"),
          findsWidgets);
      expect(tester.widget<TextButton>(otpButtonFinder()).onPressed, isNotNull);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('GenerateLeaveOTP'), 1);
    });

    testWidgets('14. successful OTP generation restores button state',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);

      final button = otpButtonFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(countOf('GenerateLeaveOTP'), 1);
      expect(tester.widget<TextButton>(otpButtonFinder()).onPressed, isNotNull);
      expect(find.textContaining('OTP generated'), findsOneWidget);
    });

    testWidgets('15. legitimate subsequent deliberate OTP request is possible',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);

      final button = otpButtonFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(countOf('GenerateLeaveOTP'), 1);

      await tester.tap(otpButtonFinder());
      await tester.pumpAndSettle();
      expect(countOf('GenerateLeaveOTP'), 2);
    });

    testWidgets('16. OTP result handling does not display raw payloads',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/GenerateLeaveOTP')) {
          return Future<ResponseBody>.value(
            _jsonBody({
              'ReturnValue': 'OTP-654321',
              'rawPayload': {
                'secret': 'should-not-render',
              },
            }),
          );
        }
        return _defaultHandler(options);
      };

      final button = otpButtonFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.textContaining('OTP generated'), findsOneWidget);
      expect(find.textContaining('OTP-654321'), findsNothing);
      expect(find.textContaining('should-not-render'), findsNothing);
      expect(find.textContaining('rawPayload'), findsNothing);
      expect(find.textContaining('ReturnValue'), findsNothing);
    });
  });

  group('C. leave application submission', () {
    testWidgets('17. double tapping Submit creates one application request',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return gate.future;
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit, warnIfMissed: false);
      await tester.tap(submit, warnIfMissed: false);
      await pumpUntil(tester, () => countOf('InsertLeaveApplication') == 1);
      await tester.pump(const Duration(milliseconds: 50));

      expect(countOf('InsertLeaveApplication'), 1);
      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text('Leave application submitted successfully.'),
          findsWidgets);
    });

    testWidgets('18. direct handler re-entry creates one request',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return gate.future;
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      final button = tester.widget<ElevatedButton>(submit);
      button.onPressed!.call();
      button.onPressed!.call();
      await pumpUntil(tester, () => countOf('InsertLeaveApplication') == 1);
      await tester.pump(const Duration(milliseconds: 50));

      expect(countOf('InsertLeaveApplication'), 1);
      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);
    });

    testWidgets('19. validation errors prevent transport invocation',
        (tester) async {
      await pumpHostel(tester);
      await openApplyTab(tester);
      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 0);
      expect(find.text('Select a leave type in the Leave Info tab first.'),
          findsWidgets);
      expect(tester.widget<ElevatedButton>(submitButtonFinder()).onPressed,
          isNotNull);
    });

    testWidgets('20. successful verified submission shows success once and '
        'clears the form', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      final initialRecordCalls = countOf('GetLeaveRecord');

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      final sent = requestsOf('InsertLeaveApplication').single.data;
      expect(sent, isA<Map>());
      final body = Map<String, dynamic>.from(sent as Map);
      expect(
        body.keys.toSet(),
        {
          'fromDate',
          'leaveType',
          'relativeNo',
          'resonOfLeaving',
          'toDate',
          'visitPlace',
          'address',
          'OTP',
        },
      );
      expect(body['fromDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$')));
      expect(body['toDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$')));
      expect(body['leaveType'], 'LT1');
      expect(body['relativeNo'], '9999999999');
      expect(body['resonOfLeaving'], 'Synthetic family visit');
      expect(body['address'], 'Synthetic Hostel Block A');
      expect(body['visitPlace'], '');
      expect(body['OTP'], isNull);

      expect(find.text('Leave application submitted successfully.'),
          findsNWidgets(2));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(textOfHint(tester, 'Mobile number'), isEmpty);
      expect(textOfHint(tester, 'Address'), isEmpty);
      expect(textOfHint(tester, 'Reason'), isEmpty);
      expect(find.text('Select'), findsNWidgets(2));
      expect(countOf('GetLeaveRecord'), initialRecordCalls + 1);
    });

    testWidgets('21. confirmed rejection preserves form input and allows '
        'intentional correction', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(
            _jsonBody({
              'status': 'error',
              'message': 'Invalid leave dates',
            }),
          );
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text('Invalid leave dates'), findsWidgets);
      expect(find.text('Leave application submitted successfully.'),
          findsNothing);
      expect(textOfHint(tester, 'Mobile number'), '9999999999');
      expect(textOfHint(tester, 'Address'), 'Synthetic Hostel Block A');
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
      expect(find.text('Select'), findsNothing);
      expect(tester.widget<ElevatedButton>(submitButtonFinder()).onPressed,
          isNotNull);
    });

    testWidgets('22. ambiguous timeout produces an uncertain outcome',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.text('Leave application submitted successfully.'),
          findsNothing);
      expect(find.text('Check leave history'), findsOneWidget);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
      expect(tester.widget<ElevatedButton>(submitButtonFinder()).onPressed,
          isNotNull);
    });

    testWidgets('23. lost server response never triggers automatic '
        'resubmission', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('InsertLeaveApplication'), 1);
    });

    testWidgets('24. empty response does not imply success', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(_jsonBody({}));
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.text('Leave application submitted successfully.'),
          findsNothing);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });

    testWidgets('25. malformed response does not imply success',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(_textBody('OK'));
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.text('Leave application submitted successfully.'),
          findsNothing);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });

    testWidgets('26. unknown response does not imply success', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(
            _jsonBody({'message': 'Request received'}),
          );
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.text('Leave application submitted successfully.'),
          findsNothing);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });

    testWidgets('27. checking application history does not submit a request',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) async {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          throw _dioFailure(options, DioExceptionType.receiveTimeout);
        }
        if (options.uri.path.contains('/api/HL/GetLeaveRecord')) {
          return _jsonBody({
            'item1': [
              {
                'name': 'Test Student',
                'leaveType': 'Casual Leave',
                'status': 'Pending',
                'dateOfLeaving': '2026-12-21',
                'dateOfReturn': '2026-12-22',
                'reasonType': 'Family',
              },
            ],
          });
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);
      final recordsBefore = countOf('GetLeaveRecord');

      await tester.ensureVisible(find.text('Check leave history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check leave history'));
      await tester.pumpAndSettle();

      expect(countOf('GetLeaveRecord'), recordsBefore + 1);
      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text('Pending'), findsOneWidget);
    });

    testWidgets('28. failed history lookup does not trigger resubmission',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) async {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          throw _dioFailure(options, DioExceptionType.receiveTimeout);
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);

      transport.handler = (options) async {
        if (options.uri.path.contains('/api/HL/GetLeaveRecord')) {
          throw _dioFailure(options, DioExceptionType.connectionError);
        }
        return _defaultHandler(options);
      };
      await tester.ensureVisible(find.text('Check leave history'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check leave history'));
      // fetchLeaveRecords is a safeRead and may retry transient connection
      // failures before surfacing the error; advance past the retry backoff.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text('Could not load leave history. Please try again.'),
          findsOneWidget);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });

    testWidgets('29. navigating away during submission is lifecycle safe',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return gate.future;
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await pumpUntil(tester, () => countOf('InsertLeaveApplication') == 1);
      expect(countOf('InsertLeaveApplication'), 1);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
      );
      await tester.pump();

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(countOf('InsertLeaveApplication'), 1);
    });

    testWidgets('30. screen rebuild during submission does not duplicate '
        'requests or reset the guard', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return gate.future;
        }
        return _defaultHandler(options);
      };

      final submit = submitButtonFinder();
      await ensureVisibleAndSettle(tester, submit);
      await tester.tap(submit);
      await pumpUntil(tester, () => countOf('InsertLeaveApplication') == 1);
      await tester.pump();

      final sentBody = Map<String, dynamic>.from(
        requestsOf('InsertLeaveApplication').single.data as Map,
      );
      expect(sentBody['relativeNo'], '9999999999');

      // Rebuild the whole screen while the request is pending and edit a field;
      // the stable submission snapshot and in-flight guard must survive.
      Element element = tester.element(find.byType(HostelScreen));
      element.markNeedsBuild();
      await tester.pump();
      expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);
      final mobileField = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Mobile number',
      );
      await tester.ensureVisible(mobileField);
      await tester.pump();
      await tester.enterText(mobileField, '8888888888');
      await tester.pump();
      expect(countOf('InsertLeaveApplication'), 1);

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Leave application submitted successfully.'),
          findsNWidgets(2));
    });
  });

  group('D. recovery, lifecycle and privacy', () {
    testWidgets('31. uncertain resubmission warns of duplicate risk and '
        'cancel preserves input', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);

      await tester.tap(submitButtonFinder());
      await pumpDialogOpen(tester);

      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      expect(find.textContaining('duplicate application'), findsOneWidget);
      expect(countOf('InsertLeaveApplication'), 1);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
      expect(find.text('Select'), findsNothing);
      expect(tester.widget<ElevatedButton>(submitButtonFinder()).onPressed,
          isNotNull);
    });

    testWidgets('32. deliberate submit anyway sends exactly one resubmission',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      var insertCalls = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          insertCalls++;
          if (insertCalls == 1) {
            return Future<ResponseBody>.error(
              _dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
          return Future<ResponseBody>.value(
            _jsonBody({'status': 'success'}),
          );
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);

      await tester.tap(submitButtonFinder());
      await pumpDialogOpen(tester);
      await tester.tap(find.text('Submit anyway'));
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 2);
      expect(find.text('Leave application submitted successfully.'),
          findsWidgets);
      expect(find.text(_leaveUncertain), findsNothing);
      expect(textOfHint(tester, 'Reason'), isEmpty);
      expect(find.text('Select'), findsNWidgets(2));
    });

    testWidgets('33. pre-dispatch failure allows safe retry without duplicate '
        'warning', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);

      // Simulate missing mobile API credentials before any request dispatch.
      CacheService().debugWriteFault = null;
      await tester.runAsync(() async {
        await CacheService().invalidate('bearer_token');
      });
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 0);
      expect(
        find.text(
          'Could not submit the leave application. Please check your connection and try again.',
        ),
        findsWidgets,
      );
      expect(find.text('Previous submission unconfirmed'), findsNothing);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');

      CacheService().debugWriteFault = null;
      await tester.runAsync(() async {
        await CacheService().set(
          'bearer_token',
          'Bearer SYN-JWT',
          ttl: CacheService.bearerTokenTTL,
        );
      });
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;

      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text('Leave application submitted successfully.'),
          findsWidgets);
      expect(textOfHint(tester, 'Reason'), isEmpty);
    });

    testWidgets('34. check history from duplicate-risk dialog never resubmits',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) async {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          throw _dioFailure(options, DioExceptionType.receiveTimeout);
        }
        if (options.uri.path.contains('/api/HL/GetLeaveRecord')) {
          return _jsonBody({
            'item1': [
              {
                'name': 'Test Student',
                'leaveType': 'Casual Leave',
                'status': 'Pending',
                'dateOfLeaving': '2026-12-21',
                'dateOfReturn': '2026-12-22',
                'reasonType': 'Family',
              },
            ],
          });
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();
      expect(countOf('InsertLeaveApplication'), 1);

      await tester.tap(submitButtonFinder());
      await pumpDialogOpen(tester);
      final dialogAction = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Check leave history'),
      );
      expect(dialogAction, findsOneWidget);
      await tester.tap(dialogAction);
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(countOf('GetLeaveRecord'), 1);
      expect(find.text('Pending'), findsOneWidget);

      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });

    testWidgets('35. raw server/exception details are never exposed or '
        'persisted', (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      await enterByHint(tester, 'OTP (optional)', '654321');
      await tester.pumpAndSettle();

      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(
            _textBody(
              '<html>DioException SECRET_RAW_DETAILS stackTrace</html>',
              status: 500,
            ),
          );
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('SECRET_RAW_DETAILS'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('stackTrace'), findsNothing);
      expect(find.textContaining('Failed:'), findsNothing);
      expect(textOfHint(tester, 'OTP (optional)'), '654321');

      final recordsBox = Hive.box<String>('lpu_cache_records');
      for (final value in recordsBox.values) {
        expect(value, isNot(contains('654321')));
        expect(value, isNot(contains('Synthetic family visit')));
        expect(value, isNot(contains('Synthetic Hostel Block A')));
        expect(value, isNot(contains('SECRET_RAW_DETAILS')));
      }
      final secureValues = await const FlutterSecureStorage().readAll();
      for (final value in secureValues.values) {
        expect(value, isNot(contains('654321')));
        expect(value, isNot(contains('Synthetic family visit')));
        expect(value, isNot(contains('Synthetic Hostel Block A')));
        expect(value, isNot(contains('SECRET_RAW_DETAILS')));
      }
    });
  });

  group('E. foundation corrections regression', () {
    testWidgets('36. HTTP 409 on leave submission is uncertain, not rejection',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(
            _jsonBody({'message': 'Conflict'}, status: 409),
          );
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.textContaining('rejected the leave application'), findsNothing);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });

    testWidgets('37. HTTP 408 on leave submission is uncertain and not retried',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(
            _jsonBody({'message': 'Request Timeout'}, status: 408),
          );
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(find.text(_leaveUncertain), findsWidgets);
      expect(find.textContaining('Request Timeout'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('InsertLeaveApplication'), 1);
    });

    testWidgets('38. sensitive rejection text falls back to local message',
        (tester) async {
      await pumpHostel(tester);
      await prepareLeaveForm(tester);
      const sensitive =
          'OTP 654321 token=SYN-TOKEN RegNo 12345678 phone 9876543210';
      transport.handler = (options) {
        if (options.uri.path.contains('/api/HL/InsertLeaveApplication')) {
          return Future<ResponseBody>.value(
            _jsonBody({
              'status': 'error',
              'message': sensitive,
            }, status: 400),
          );
        }
        return _defaultHandler(options);
      };

      await ensureVisibleAndSettle(tester, submitButtonFinder());
      await tester.tap(submitButtonFinder());
      await tester.pumpAndSettle();

      expect(countOf('InsertLeaveApplication'), 1);
      expect(
        find.text(
          'The server rejected the leave application. Please check your entries and try again.',
        ),
        findsWidgets,
      );
      expect(find.textContaining('OTP 654321'), findsNothing);
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('9876543210'), findsNothing);
      expect(textOfHint(tester, 'Reason'), 'Synthetic family visit');
    });
  });
}