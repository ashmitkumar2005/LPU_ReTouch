import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/finance/finance_safety.dart';
import 'package:lpu_touch/screens/fee_undertaking_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';
import 'package:lpu_touch/widgets/error_retry_widget.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';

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

  Map<String, dynamic> get body =>
      Map<String, dynamic>.from(data as Map<dynamic, dynamic>);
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

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late Future<ResponseBody> Function(RequestOptions options) baseHandler;

  int countOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).length;

  List<_RecordedRequest> requestsOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).toList();

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    int maxPumps = 80,
  }) async {
    for (var i = 0; i < maxPumps && !condition(); i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> ensureVisibleAndSettle(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      final scrollable = find.byType(Scrollable).first;
      try {
        await tester.scrollUntilVisible(
          finder,
          200,
          scrollable: scrollable,
          maxScrolls: 40,
        );
      } on StateError {
        await tester.scrollUntilVisible(
          finder,
          -200,
          scrollable: scrollable,
          maxScrolls: 40,
        );
      }
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> pumpUndertaking(WidgetTester tester, {Key? key}) async {
    await tester.pumpWidget(
      MaterialApp(home: FeeUndertakingScreen(key: key)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fee Undertaking'), findsOneWidget);
  }

  Finder submitFinder() =>
      find.widgetWithText(ElevatedButton, 'Submit Undertaking');

  Finder consentFinder() =>
      find.textContaining('Confirm fee payment date');

  Future<void> selectReason(
    WidgetTester tester, {
    String label = 'Fee paid but not updated',
    String? otherText,
  }) async {
    final reason = find.text(label);
    await ensureVisibleAndSettle(tester, reason);
    await tester.tap(reason);
    await tester.pumpAndSettle();
    if (otherText != null) {
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Enter your reason here',
      );
      await ensureVisibleAndSettle(tester, field);
      await tester.enterText(field, otherText);
      await tester.pump();
    }
  }

  Future<void> agree(WidgetTester tester) async {
    final checkbox = find.byType(Checkbox);
    await ensureVisibleAndSettle(tester, checkbox);
    await tester.tap(checkbox);
    await tester.pump();
  }

  Future<void> prepareUndertaking(
    WidgetTester tester, {
    String label = 'Fee paid but not updated',
    String? otherText,
  }) async {
    await selectReason(tester, label: label, otherText: otherText);
    await agree(tester);
  }

  Future<void> tapSubmit(WidgetTester tester) async {
    final button = submitFinder();
    await ensureVisibleAndSettle(tester, button);
    await tester.tap(button);
    await tester.pump();
  }

  Future<void> openConsentDialogAndConfirm(WidgetTester tester) async {
    final button = consentFinder();
    await ensureVisibleAndSettle(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Confirm fee payment date'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pump();
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase5b3_undertaking_');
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
      'lpu_user': jsonEncode({
        'StudentName': 'Synthetic Student',
        'FatherName': 'Synthetic Father',
        'RegisterationNumber': 'SYN-REG-001',
      }),
    });
    await CacheService().set(
      'bearer_token',
      'Bearer SYN-JWT',
      ttl: CacheService.bearerTokenTTL,
    );
    await CacheService().set(
      'u:$_userId:fee_balance',
      {
        'item1': [
          {'balance': '12000', 'lastDate': '2026-12-31', 'term': 'Term 1'},
        ],
      },
      ttl: CacheService.feesTTL,
    );
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;
    transport = _FakeTransport();
    baseHandler = (options) async {
      final path = options.uri.path;
      if (path.contains('/api/Student/GetFeeBalance')) {
        return _jsonBody({
          'item1': [
            {'balance': '12000', 'lastDate': '2026-12-31', 'term': 'Term 1'},
          ],
        });
      }
      if (path.contains('/api/Student/SaveFeeConsent')) {
        return _jsonBody({'status': 'success'});
      }
      if (path.contains('/api/Student/FeeUndertaking')) {
        return _jsonBody({'status': 'success'});
      }
      return _jsonBody([]);
    };
    transport.handler = baseHandler;
    AuthService().rawDio.httpClientAdapter = transport;
  });

  group('Phase 05B.3 fee undertaking + consent safety', () {
    testWidgets('01. validation failures and missing agreement make zero requests',
        (tester) async {
      await pumpUndertaking(tester);

      // No reason selected.
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Please select reason for pending fee.'), findsOneWidget);
      expect(countOf('FeeUndertaking'), 0);

      // Other reason selected without text.
      await selectReason(tester, label: 'Any Other Reason');
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Please enter reason for pending fee.'), findsOneWidget);
      expect(countOf('FeeUndertaking'), 0);

      // Other text present but explicit agreement missing.
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Enter your reason here',
      );
      await ensureVisibleAndSettle(tester, field);
      await tester.enterText(field, 'Synthetic other reason');
      await tester.pump();
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('Please confirm that you agree to the undertaking statement.'),
        findsOneWidget,
      );
      expect(countOf('FeeUndertaking'), 0);
      expect(countOf('SaveFeeConsent'), 0);
    });

    testWidgets('02. consent requires explicit confirmation and Cancel sends nothing',
        (tester) async {
      await pumpUndertaking(tester);
      final button = consentFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Confirm fee payment date'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm fee payment date'), findsNothing);
      expect(countOf('SaveFeeConsent'), 0);
      expect(find.textContaining('Rs. 12000'), findsWidgets);
    });

    testWidgets('03. rapid ten Submit Undertaking taps create exactly one request',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      final buttonFinder = submitFinder();
      await ensureVisibleAndSettle(tester, buttonFinder);
      for (var i = 0; i < 10; i++) {
        await tester.tap(buttonFinder, warnIfMissed: false);
      }
      await pumpUntil(tester, () => countOf('FeeUndertaking') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      expect(countOf('FeeUndertaking'), 1);
      final pendingButton = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(pendingButton.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      final request = requestsOf('FeeUndertaking').single;
      expect(request.method, 'POST');
      expect(request.body, {
        'FeeBalance': '12000',
        'Remarks': 'paid_but_not_updated',
      });

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
      expect(find.text(kFeeUndertakingSuccessMessage), findsWidgets);
    });

    testWidgets('04. direct handler re-entry while pending creates one request',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      final onPressed = tester.widget<ElevatedButton>(submitFinder()).onPressed!;
      onPressed();
      onPressed();
      onPressed();
      await pumpUntil(tester, () => countOf('FeeUndertaking') == 1);
      await tester.pump(const Duration(milliseconds: 20));
      expect(countOf('FeeUndertaking'), 1);

      gate.complete(_jsonBody({'status': 'error', 'message': 'Invalid reason'}));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
      expect(find.text('Invalid reason'), findsWidgets);
    });

    testWidgets('05. confirmed rejection preserves inputs and allows safe retry',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      transport.handler = (options) async {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return _jsonBody(
            {'status': 'error', 'message': 'Invalid undertaking reason'},
            status: 400,
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
      expect(find.text('Invalid undertaking reason'), findsWidgets);

      // Inputs preserved: selected reason, agreement and submit available.
      expect(
        find.widgetWithText(RadioListTile<String>, 'Fee paid but not updated'),
        findsOneWidget,
      );
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNotNull);

      // Deliberate retry after rejection opens no duplicate-risk dialog.
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Previous submission unconfirmed'), findsNothing);
      expect(countOf('FeeUndertaking'), 2);
    });

    testWidgets('06. timeout is uncertain, single attempt, no auto retry',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
      expect(find.text(kFeeUndertakingUncertainMessage), findsWidgets);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('FeeUndertaking'), 1);
    });

    testWidgets('07. connection loss is uncertain and duplicate dialog Cancel makes no request',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
      expect(find.text(kFeeUndertakingUncertainMessage), findsWidgets);

      await tapSubmit(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
    });

    testWidgets('08. Check fee status is read-only and never submits',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      final beforeBalance = countOf('GetFeeBalance');
      expect(countOf('FeeUndertaking'), 1);

      await tapSubmit(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(TextButton, 'Check fee status'));
      await tester.pumpAndSettle();

      expect(countOf('GetFeeBalance'), beforeBalance + 1);
      expect(countOf('FeeUndertaking'), 1);
      expect(find.text('Fee status refreshed.'), findsOneWidget);
      // Inputs still preserved after read-only recovery.
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    });

    testWidgets('09. deliberate Submit anyway sends one new request and success locks duplicate replay',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      var calls = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          calls++;
          if (calls == 1) {
            return Future<ResponseBody>.error(
              _dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);

      await tapSubmit(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit anyway'));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 2);
      expect(find.text(kFeeUndertakingSuccessMessage), findsWidgets);

      // Same payload after confirmed success is blocked locally.
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 2);
      expect(
        find.textContaining('already submitted'),
        findsWidgets,
      );
      expect(find.text('Previous submission unconfirmed'), findsNothing);
    });

    testWidgets('10. empty, malformed and message-only responses stay uncertain',
        (tester) async {
      final responses = <Future<ResponseBody> Function(RequestOptions)>[
        (options) async => _jsonBody(null),
        (options) async => _textBody('OK'),
        (options) async => _jsonBody({'message': 'Submitted'}),
      ];

      for (var i = 0; i < responses.length; i++) {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await pumpUndertaking(tester, key: ValueKey('case-$i'));
        await prepareUndertaking(tester);

        final before = countOf('FeeUndertaking');
        transport.handler = (options) {
          if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
            return responses[i](options);
          }
          return baseHandler(options);
        };

        await tapSubmit(tester);
        await tester.pumpAndSettle();
        expect(countOf('FeeUndertaking'), before + 1, reason: 'case $i');
        expect(
          find.text(kFeeUndertakingUncertainMessage),
          findsWidgets,
          reason: 'case $i',
        );
        expect(find.text(kFeeUndertakingSuccessMessage), findsNothing);
      }
    });

    testWidgets('11. success is preserved when read-only status refresh fails',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return Future<ResponseBody>.value(_jsonBody({'status': 'success'}));
        }
        if (options.uri.path.contains('/api/Student/GetFeeBalance')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return baseHandler(options);
      };

      final beforeBalance = countOf('GetFeeBalance');
      await tapSubmit(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
      // Read-only safeRead exhausts its retry budget on a persistent failure.
      expect(countOf('GetFeeBalance'), beforeBalance + 3);
      expect(find.text(kFeeUndertakingSuccessMessage), findsWidgets);
      expect(find.byType(ErrorRetryWidget), findsNothing);
    });

    testWidgets('12. consent success sends exact payload, refresh failure does not turn into failure',
        (tester) async {
      await pumpUndertaking(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/SaveFeeConsent')) {
          return Future<ResponseBody>.value(_jsonBody({'status': 'success'}));
        }
        if (options.uri.path.contains('/api/Student/GetFeeBalance')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return baseHandler(options);
      };

      final beforeBalance = countOf('GetFeeBalance');
      await openConsentDialogAndConfirm(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(countOf('SaveFeeConsent'), 1);
      expect(countOf('GetFeeBalance'), beforeBalance + 3);
      final request = requestsOf('SaveFeeConsent').single;
      expect(request.method, 'POST');
      expect(request.body, {
        'feePayDate': '2026-12-31',
        'feeBalance': '12000',
      });
      expect(find.text(kFeeConsentSuccessMessage), findsWidgets);
      expect(find.byType(ErrorRetryWidget), findsNothing);

      // Confirmed consent key is not replayed even though refresh failed.
      final button = consentFinder();
      await ensureVisibleAndSettle(tester, button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(countOf('SaveFeeConsent'), 1);
      expect(find.text('Confirm fee payment date'), findsNothing);
      expect(find.text('Fee payment date is already confirmed.'), findsOneWidget);
    });

    testWidgets('13. consent timeout is uncertain; duplicate dialog, status check and deliberate retry',
        (tester) async {
      await pumpUndertaking(tester);

      var calls = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/SaveFeeConsent')) {
          calls++;
          if (calls == 1) {
            return Future<ResponseBody>.error(
              _dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
        }
        return baseHandler(options);
      };

      await openConsentDialogAndConfirm(tester);
      await tester.pumpAndSettle();
      expect(countOf('SaveFeeConsent'), 1);
      expect(find.text(kFeeConsentUncertainMessage), findsWidgets);

      final consentButton = consentFinder();
      await ensureVisibleAndSettle(tester, consentButton);
      final onPressed = tester.widget<OutlinedButton>(
        find.ancestor(of: consentButton, matching: find.byType(OutlinedButton)),
      ).onPressed!;
      onPressed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      // Re-entering while the dialog guard is held does not open another dialog.
      onPressed();
      await tester.pump();
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);

      final beforeBalance = countOf('GetFeeBalance');
      await tester.tap(find.widgetWithText(TextButton, 'Check fee status'));
      await tester.pumpAndSettle();
      expect(countOf('GetFeeBalance'), beforeBalance + 1);
      expect(countOf('SaveFeeConsent'), 1);

      onPressed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit anyway'));
      await tester.pumpAndSettle();
      expect(countOf('SaveFeeConsent'), 2);
      expect(find.text(kFeeConsentSuccessMessage), findsWidgets);
    });

    testWidgets('14. auth pre-dispatch failure makes zero requests; recovery sends one deliberate request',
        (tester) async {
      await tester.runAsync(() async {
        await CacheService().invalidate('bearer_token');
      });
      await pumpUndertaking(tester);
      await openConsentDialogAndConfirm(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveFeeConsent'), 0);
      expect(find.text(kFinancePreDispatchMessage), findsWidgets);
      expect(find.text('Previous submission unconfirmed'), findsNothing);

      await tester.runAsync(() async {
        CacheService().debugWriteFault = null;
        await CacheService().set(
          'bearer_token',
          'Bearer SYN-JWT',
          ttl: CacheService.bearerTokenTTL,
        );
        CacheService().debugWriteFault = CacheWriteFault.returnFalse;
      });
      await openConsentDialogAndConfirm(tester);
      await tester.pumpAndSettle();
      expect(countOf('SaveFeeConsent'), 1);
      expect(find.text(kFeeConsentSuccessMessage), findsWidgets);
    });

    testWidgets('15. stale consent response cannot mark a refreshed record as confirmed',
        (tester) async {
      await pumpUndertaking(tester);

      final gate = Completer<ResponseBody>();
      var balanceCalls = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/SaveFeeConsent')) {
          return gate.future;
        }
        if (options.uri.path.contains('/api/Student/GetFeeBalance')) {
          balanceCalls++;
          return Future<ResponseBody>.value(_jsonBody({
            'item1': [
              {
                'balance': '25000',
                'lastDate': '2027-01-15',
                'term': 'Term 2',
              },
            ],
          }));
        }
        return baseHandler(options);
      };

      await openConsentDialogAndConfirm(tester);
      await pumpUntil(tester, () => countOf('SaveFeeConsent') == 1);

      // Refresh fee balance while the old consent request is still pending.
      final refresh = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      unawaited(refresh.onRefresh());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(balanceCalls, 1);
      expect(find.textContaining('Rs. 25000'), findsWidgets);

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        requestsOf('SaveFeeConsent').single.body,
        {'feePayDate': '2026-12-31', 'feeBalance': '12000'},
      );

      // The new balance/lastDate was never confirmed by the old response.
      await openConsentDialogAndConfirm(tester);
      await tester.pumpAndSettle();
      expect(countOf('SaveFeeConsent'), 2);
      expect(
        requestsOf('SaveFeeConsent').last.body,
        {'feePayDate': '2027-01-15', 'feeBalance': '25000'},
      );
    });

    testWidgets('16. disposal during pending undertaking is safe and creates no second request',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await pumpUntil(tester, () => countOf('FeeUndertaking') == 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(countOf('FeeUndertaking'), 1);
    });

    testWidgets('17. rebuild while pending preserves guard and sends no duplicate',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await pumpUntil(tester, () => countOf('FeeUndertaking') == 1);

      await tester.pumpWidget(const MaterialApp(home: FeeUndertakingScreen()));
      await tester.pump(const Duration(milliseconds: 20));
      expect(countOf('FeeUndertaking'), 1);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
    });

    testWidgets('18. sensitive server/exception text is never rendered',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      const sensitive =
          'token=SYN-TOKEN RegNo 12345678 https://pay.example/?session=SYN '
          'DioException stackTrace';
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return Future<ResponseBody>.error(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              error: sensitive,
              message: sensitive,
            ),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('https://'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('stackTrace'), findsNothing);
    });

    testWidgets('19. undertaking and consent controllers operate independently',
        (tester) async {
      await pumpUndertaking(tester);
      await prepareUndertaking(tester);

      final undertakingGate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/Student/FeeUndertaking')) {
          return undertakingGate.future;
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await pumpUntil(tester, () => countOf('FeeUndertaking') == 1);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );

      // Consent remains independently usable while undertaking is pending.
      for (var i = 0; i < 20 && consentFinder().evaluate().isEmpty; i++) {
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, 300),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      final consent = consentFinder();
      await tester.ensureVisible(consent.first);
      await tester.pump();
      await tester.tap(consent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Confirm fee payment date'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(countOf('SaveFeeConsent'), 1);

      undertakingGate.complete(_jsonBody({'status': 'success'}));
      await tester.pumpAndSettle();
      expect(countOf('FeeUndertaking'), 1);
    });
  });
}
