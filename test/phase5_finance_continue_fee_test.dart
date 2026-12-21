import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/finance/finance_safety.dart';
import 'package:lpu_touch/screens/continue_fee_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';
import 'package:lpu_touch/utils/feature_eligibility.dart';
import 'package:lpu_touch/utils/menu_router.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';
const String _validLink = 'https://pay.example.test/checkout?session=SYN-PAY';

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
  final Map<String, dynamic> queryParameters;

  const _RecordedRequest(
    this.method,
    this.url,
    this.data,
    this.queryParameters,
  );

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
      _RecordedRequest(
        options.method,
        options.uri.toString(),
        options.data,
        Map<String, dynamic>.from(options.uri.queryParameters),
      ),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _continuePayload({
  String programFee = '1000',
  String registrationNumber = 'SYN-REG-001',
}) =>
    {
      'feeDetails': {
        'message': 'Synthetic continue fee details',
        'lst': {
          'programFee': programFee,
          'examFee': '200',
          'latefee': '50',
          'registrationNumber': registrationNumber,
          'studentName': 'Synthetic Student',
          'admissionSession': '2025-ODL',
          'programName': 'Synthetic ODL Program',
        },
      },
      'userPaids': <dynamic>[],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakeTransport transport;
  late Future<ResponseBody> Function(RequestOptions options) baseHandler;
  late Future<ResponseBody> Function(RequestOptions options) linkHandler;
  late List<Uri> launches;
  late Future<bool> Function(Uri uri) launcher;
  late List<String> clipboardWrites;
  var failClipboard = false;

  int countOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).length;

  List<_RecordedRequest> requestsOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).toList();

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    int maxPumps = 100,
  }) async {
    for (var i = 0; i < maxPumps && !condition(); i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Finder emailField() => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Email',
      );

  Finder mobileField() => find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.hintText == 'Mobile number',
      );

  Finder linkButton() =>
      find.widgetWithText(ElevatedButton, 'Pay Now / Get Link');

  Future<void> fillContact(WidgetTester tester) async {
    await tester.enterText(emailField(), 'student@example.test');
    await tester.enterText(mobileField(), '9999999999');
    await tester.pump();
  }

  Future<void> pumpContinue(
    WidgetTester tester, {
    Key? key,
    Key? appKey,
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        key: appKey,
        home: ContinueFeeScreen(
          key: key,
          paymentLinkLauncher: (uri) {
            launches.add(uri);
            return launcher(uri);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pay Now / Get Link'), findsOneWidget);
  }

  setUpAll(() async {
    tempDir =
        await Directory.systemTemp.createTemp('lpu_phase5b3_continue_fee_');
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
    CacheService().debugWriteFault = null;
    await CacheService().invalidateAll();
    AuthService.resetForceLogout();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
      'lpu_user': jsonEncode({
        'StudentName': 'Synthetic Student',
        'RegisterationNumber': 'SYN-REG-001',
      }),
    });
    await CacheService().set(
      'bearer_token',
      'Bearer SYN-JWT',
      ttl: CacheService.bearerTokenTTL,
    );
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;

    launches = <Uri>[];
    launcher = (_) async => true;
    clipboardWrites = <String>[];
    failClipboard = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = Map<dynamic, dynamic>.from(call.arguments as Map);
        clipboardWrites.add(args['text'] as String);
        if (failClipboard) {
          throw PlatformException(code: 'clipboard_failed');
        }
        return null;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    transport = _FakeTransport();
    baseHandler = (options) async {
      if (options.uri.path.contains('/GetDEContinueFee')) {
        return _jsonBody(_continuePayload());
      }
      if (options.uri.path.contains('/GetDEPaymentLink')) {
        return linkHandler(options);
      }
      return _jsonBody(<String, dynamic>{});
    };
    linkHandler = (_) async => _jsonBody({
          'feeDetails': {
            'message': 'ok',
            'paymentLink': _validLink,
          },
        });
    transport.handler = baseHandler;
    AuthService().rawDio.httpClientAdapter = transport;
  });

  group('Phase 05B.3 continue-fee payment link safety', () {
    testWidgets(
        '01. initial load is read-only; no link request, launch or payment on init, resume or rebuild',
        (tester) async {
      await pumpContinue(tester);

      final loads = requestsOf('GetDEContinueFee');
      expect(loads, hasLength(1));
      expect(loads.single.method, 'POST');
      expect(loads.single.body.keys.toList(), ['regno']);
      expect(loads.single.body, {'regno': _userId});
      expect(countOf('GetDEPaymentLink'), 0);
      expect(clipboardWrites, isEmpty);
      expect(launches, isEmpty);
      expect(find.textContaining('Rs. 1250'), findsOneWidget);
      expect(
        find.textContaining('does not confirm payment'),
        findsWidgets,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 200));
      expect(countOf('GetDEPaymentLink'), 0);
      expect(launches, isEmpty);

      // Rebuilding the same live state does not initiate or reopen payment.
      await tester.pumpWidget(
        MaterialApp(
          home: ContinueFeeScreen(
            paymentLinkLauncher: (uri) {
              launches.add(uri);
              return launcher(uri);
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(countOf('GetDEPaymentLink'), 0);
      expect(launches, isEmpty);
    });

    testWidgets('02. validation failure sends no link request or launch',
        (tester) async {
      await pumpContinue(tester);

      await tester.tap(linkButton());
      await tester.pumpAndSettle();
      expect(find.text('Enter both email and mobile number.'), findsWidgets);
      expect(countOf('GetDEPaymentLink'), 0);
      expect(launches, isEmpty);
      expect(clipboardWrites, isEmpty);

      await tester.enterText(emailField(), 'student@example.test');
      await tester.pump();
      await tester.tap(linkButton());
      await tester.pumpAndSettle();
      expect(countOf('GetDEPaymentLink'), 0);

      await tester.enterText(emailField(), '');
      await tester.enterText(mobileField(), '9999999999');
      await tester.pump();
      await tester.tap(linkButton());
      await tester.pumpAndSettle();
      expect(countOf('GetDEPaymentLink'), 0);
      expect(launches, isEmpty);
    });

    testWidgets(
        '03. rapid taps and direct re-entry create one request and one launch with exact query order',
        (tester) async {
      await pumpContinue(tester);
      await fillContact(tester);

      final gate = Completer<ResponseBody>();
      linkHandler = (options) => gate.future;
      final onPressed = tester.widget<ElevatedButton>(linkButton()).onPressed!;
      onPressed();
      onPressed();
      for (var i = 0; i < 5; i++) {
        await tester.tap(linkButton());
      }
      await pumpUntil(
        tester,
        () => countOf('GetDEPaymentLink') == 1,
      );
      onPressed();
      await tester.pump();
      expect(countOf('GetDEPaymentLink'), 1);

      gate.complete(_jsonBody({
        'feeDetails': {
          'message': 'ok',
          'paymentLink': _validLink,
        },
      }));
      await tester.pump();
      await tester.pumpAndSettle();

      final links = requestsOf('GetDEPaymentLink');
      expect(links, hasLength(1));
      expect(links.single.method, 'GET');
      expect(
        links.single.url,
        startsWith('https://apps.lpuonline.com/webapi/api/DEApp/'
            'GetDEPaymentLink?'),
      );
      expect(links.single.queryParameters.keys.toList(), [
        'RegistrationNumber',
        'StudentName',
        'Email',
        'Mobile',
        'caTotalFee',
        'frmcontinuefee_Session',
      ]);
      expect(links.single.queryParameters, {
        'RegistrationNumber': 'SYN-REG-001',
        'StudentName': 'Synthetic Student',
        'Email': 'student@example.test',
        'Mobile': '9999999999',
        'caTotalFee': '1250.0',
        'frmcontinuefee_Session': '2025-ODL',
      });
      expect(clipboardWrites, [_validLink]);
      expect(launches, [Uri.parse(_validLink)]);
      expect(find.text(kPaymentLinkReadyMessage), findsWidgets);
      expect(kPaymentLinkReadyMessage, contains('does not confirm payment'));
      expect(find.textContaining('payment successful'), findsNothing);
      // The raw payment URL is never rendered in the UI.
      expect(find.textContaining('pay.example.test'), findsNothing);
      expect(find.textContaining('session=SYN'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 200));
      expect(countOf('GetDEPaymentLink'), 1);
      expect(launches, hasLength(1));
      expect(clipboardWrites, hasLength(1));
    });

    testWidgets(
        '04. clipboard/launcher failures map honestly, still launch at most once and never imply payment',
        (tester) async {
      final scenarios = <({String name, bool failCopy, bool throwLaunch})>[
        (name: 'launch-false', failCopy: false, throwLaunch: false),
        (name: 'copy-and-launch-fail', failCopy: true, throwLaunch: false),
        (name: 'launcher-throws', failCopy: false, throwLaunch: true),
        (name: 'both-fail', failCopy: true, throwLaunch: true),
      ];

      for (var i = 0; i < scenarios.length; i++) {
        final s = scenarios[i];
        launches.clear();
        clipboardWrites.clear();
        failClipboard = s.failCopy;
        launcher = (_) async {
          if (s.throwLaunch) throw StateError('launcher failed');
          return false;
        };
        await pumpContinue(
          tester,
          key: ValueKey('screen-${s.name}'),
          appKey: ValueKey('app-${s.name}'),
        );
        await fillContact(tester);
        final before = countOf('GetDEPaymentLink');
        await tester.tap(linkButton());
        await tester.pump();
        await tester.pumpAndSettle();

        expect(countOf('GetDEPaymentLink'), before + 1, reason: s.name);
        expect(clipboardWrites, hasLength(1), reason: s.name);
        expect(launches, hasLength(1), reason: s.name);
        if (!s.failCopy) {
          expect(
            find.text(kPaymentLinkLaunchFailedMessage),
            findsWidgets,
            reason: s.name,
          );
        } else {
          expect(
            find.textContaining('could not be copied or opened'),
            findsWidgets,
            reason: s.name,
          );
        }
        expect(find.text(kPaymentLinkReadyMessage), findsNothing);
        expect(find.textContaining('payment successful'), findsNothing);
        expect(find.textContaining('pay.example.test'), findsNothing);
      }
    });

    testWidgets(
        '05. invalid links, malformed/empty/unknown responses and transport failures are uncertain and never launch',
        (tester) async {
      final scenarios = <
          ({
            String name,
            Future<ResponseBody> Function(RequestOptions) handler,
            String expected,
          })>[
        (
          name: 'javascript',
          handler: (_) async => _jsonBody({
                'feeDetails': {
                  'message': 'ok',
                  'paymentLink': 'javascript:alert(1)',
                },
              }),
          expected: kPaymentLinkInvalidMessage,
        ),
        (
          name: 'userinfo',
          handler: (_) async => _jsonBody({
                'feeDetails': {
                  'message': 'ok',
                  'paymentLink': 'https://user:pass@pay.example.test/pay',
                },
              }),
          expected: kPaymentLinkInvalidMessage,
        ),
        (
          name: 'relative',
          handler: (_) async => _jsonBody({
                'feeDetails': {
                  'message': 'ok',
                  'paymentLink': 'pay.example.test/pay',
                },
              }),
          expected: kPaymentLinkInvalidMessage,
        ),
        (
          name: 'missing-link',
          handler: (_) async => _jsonBody({
                'feeDetails': {'message': 'ok'},
              }),
          expected: kPaymentLinkUncertainMessage,
        ),
        (
          name: 'empty-link',
          handler: (_) async => _jsonBody({
                'feeDetails': {'message': 'ok', 'paymentLink': ''},
              }),
          expected: kPaymentLinkUncertainMessage,
        ),
        (
          name: 'empty-body',
          handler: (_) async => _textBody(''),
          expected: kPaymentLinkUncertainMessage,
        ),
        (
          name: 'malformed-json',
          handler: (_) async => ResponseBody.fromString(
                '{broken',
                200,
                headers: {
                  Headers.contentTypeHeader: [Headers.jsonContentType],
                },
              ),
          expected: kPaymentLinkUncertainMessage,
        ),
        (
          name: 'unknown-map',
          handler: (_) async => _jsonBody({'unexpected': 'shape'}),
          expected: kPaymentLinkUncertainMessage,
        ),
        (
          name: 'nested-rejection-with-link',
          handler: (_) async => _jsonBody({
                'feeDetails': {
                  'message': 'Invalid fee details',
                  'paymentLink': _validLink,
                },
              }),
          expected: 'Invalid fee details',
        ),
        (
          name: 'top-level-rejection',
          handler: (_) async => _jsonBody(
                {'status': 'error', 'message': 'Invalid fee details'},
              ),
          expected: 'Invalid fee details',
        ),
        (
          name: 'timeout',
          handler: (options) async => throw _dioFailure(
                options,
                DioExceptionType.receiveTimeout,
              ),
          expected: kPaymentLinkUncertainMessage,
        ),
        (
          name: 'connection-loss',
          handler: (options) async => throw _dioFailure(
                options,
                DioExceptionType.connectionError,
              ),
          expected: kPaymentLinkUncertainMessage,
        ),
      ];

      for (final s in scenarios) {
        launches.clear();
        clipboardWrites.clear();
        launcher = (_) async => true;
        linkHandler = s.handler;
        await pumpContinue(
          tester,
          key: ValueKey('screen-${s.name}'),
          appKey: ValueKey('app-${s.name}'),
        );
        await fillContact(tester);
        final before = countOf('GetDEPaymentLink');
        await tester.tap(linkButton());
        await tester.pump();
        await tester.pumpAndSettle();

        expect(countOf('GetDEPaymentLink'), before + 1, reason: s.name);
        expect(clipboardWrites, isEmpty, reason: s.name);
        expect(launches, isEmpty, reason: s.name);
        expect(
          find.text(s.expected),
          findsWidgets,
          reason: s.name,
        );
        expect(
          find.text(kPaymentLinkReadyMessage),
          findsNothing,
          reason: s.name,
        );
        expect(
          find.textContaining('pay.example.test'),
          findsNothing,
          reason: s.name,
        );
      }
    });

    testWidgets(
        '06. uncertain outcome requires duplicate-risk choice; status check is read-only; deliberate retry launches once',
        (tester) async {
      var linkCalls = 0;
      linkHandler = (options) {
        linkCalls++;
        if (linkCalls == 1) {
          return Future<ResponseBody>.value(
            _jsonBody({
              'feeDetails': {'message': 'ok'},
            }),
          );
        }
        return Future<ResponseBody>.value(
          _jsonBody({
            'feeDetails': {
              'message': 'ok',
              'paymentLink': _validLink,
            },
          }),
        );
      };

      await pumpContinue(tester);
      await fillContact(tester);
      await tester.tap(linkButton());
      await tester.pumpAndSettle();
      expect(linkCalls, 1);
      expect(find.text(kPaymentLinkUncertainMessage), findsWidgets);
      expect(launches, isEmpty);
      expect(clipboardWrites, isEmpty);

      await tester.tap(linkButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Previous payment link request unconfirmed'), findsOneWidget);
      expect(linkCalls, 1);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(linkCalls, 1);

      final loadsBefore = countOf('GetDEContinueFee');
      await tester.tap(linkButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(TextButton, 'Check fee status'));
      await tester.pumpAndSettle();
      expect(countOf('GetDEContinueFee'), loadsBefore + 1);
      expect(linkCalls, 1);
      expect(launches, isEmpty);
      expect(clipboardWrites, isEmpty);

      await tester.tap(linkButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(FilledButton, 'Generate anyway'));
      await tester.pumpAndSettle();
      expect(linkCalls, 2);
      expect(launches, hasLength(1));
      expect(clipboardWrites, [_validLink]);
      expect(find.text(kPaymentLinkReadyMessage), findsWidgets);
    });

    testWidgets(
        '07. fee data refreshed while link is pending discards stale link without launching',
        (tester) async {
      await pumpContinue(tester);
      await fillContact(tester);

      final gate = Completer<ResponseBody>();
      linkHandler = (options) => gate.future;
      await tester.tap(linkButton());
      await pumpUntil(
        tester,
        () => countOf('GetDEPaymentLink') == 1,
      );

      var loadCount = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/GetDEContinueFee')) {
          loadCount++;
          if (loadCount == 1) {
            return Future<ResponseBody>.value(
              _jsonBody(_continuePayload(programFee: '2000')),
            );
          }
          return Future<ResponseBody>.value(
            _jsonBody(_continuePayload(programFee: '1000')),
          );
        }
        return baseHandler(options);
      };

      final refresh = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      unawaited(refresh.onRefresh());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Rs. 2250'), findsOneWidget);

      gate.complete(_jsonBody({
        'feeDetails': {
          'message': 'ok',
          'paymentLink': _validLink,
        },
      }));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(countOf('GetDEPaymentLink'), 1);
      expect(clipboardWrites, isEmpty);
      expect(launches, isEmpty);
      expect(find.text(kPaymentLinkStaleMessage), findsWidgets);
      expect(find.text(kPaymentLinkReadyMessage), findsNothing);
      expect(find.textContaining('pay.example.test'), findsNothing);
    });

    testWidgets('08. disposal during pending link request is safe with no launch',
        (tester) async {
      await pumpContinue(tester);
      await fillContact(tester);

      final gate = Completer<ResponseBody>();
      linkHandler = (options) => gate.future;
      await tester.tap(linkButton());
      await pumpUntil(
        tester,
        () => countOf('GetDEPaymentLink') == 1,
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      gate.complete(_jsonBody({
        'feeDetails': {
          'message': 'ok',
          'paymentLink': _validLink,
        },
      }));
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(countOf('GetDEPaymentLink'), 1);
      expect(launches, isEmpty);
      expect(clipboardWrites, isEmpty);
    });

    testWidgets(
        '09. rebuild while link is pending preserves guard and launches once',
        (tester) async {
      await pumpContinue(tester);
      await fillContact(tester);

      final gate = Completer<ResponseBody>();
      linkHandler = (options) => gate.future;
      final onPressed = tester.widget<ElevatedButton>(linkButton()).onPressed!;
      onPressed();
      await pumpUntil(
        tester,
        () => countOf('GetDEPaymentLink') == 1,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ContinueFeeScreen(
            paymentLinkLauncher: (uri) {
              launches.add(uri);
              return launcher(uri);
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 20));
      expect(
        find.byWidgetPredicate(
          (w) => w is ElevatedButton && w.onPressed == null,
        ),
        findsOneWidget,
      );
      onPressed();
      await tester.pump(const Duration(milliseconds: 20));
      expect(countOf('GetDEPaymentLink'), 1);

      gate.complete(_jsonBody({
        'feeDetails': {
          'message': 'ok',
          'paymentLink': _validLink,
        },
      }));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(countOf('GetDEPaymentLink'), 1);
      expect(launches, hasLength(1));
      expect(clipboardWrites, [_validLink]);
    });

    testWidgets('10. sensitive server response text is never rendered',
        (tester) async {
      const sensitive =
          'token=SYN-TOKEN RegNo 12345678 https://pay.example/?session=SYN '
          'DioException stackTrace';
      linkHandler = (_) async => _jsonBody(
            {'status': 'error', 'message': sensitive},
          );

      await pumpContinue(tester);
      await fillContact(tester);
      await tester.tap(linkButton());
      await tester.pumpAndSettle();

      expect(find.text(kPaymentLinkRejectionFallback), findsWidgets);
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('https://'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('stackTrace'), findsNothing);
      expect(launches, isEmpty);
      expect(clipboardWrites, isEmpty);
    });

    test('11. Continue Fee remains hidden from regular students and visible to ODL',
        () {
      expect(MenuRouter.screenFor('Continue Fee'), isNull);
      expect(MenuRouter.screenFor('ContinueFee'), isNull);
      expect(
        MenuRouter.screenFor('Continue Fee', role: FeatureRole.odl),
        isA<ContinueFeeScreen>(),
      );
    });
  });
}
