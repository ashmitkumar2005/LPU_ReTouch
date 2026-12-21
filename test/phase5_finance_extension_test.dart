import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/finance/finance_safety.dart';
import 'package:lpu_touch/screens/fee_extension_screen.dart';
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

String _today() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late Future<ResponseBody> Function(RequestOptions options) baseHandler;
  late List<Map<String, dynamic>> records;
  var failReads = false;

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

  Future<void> pumpExtension(
    WidgetTester tester, {
    Key? key,
    Key? appKey,
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        key: appKey,
        home: FeeExtensionScreen(key: key),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fee Extension'), findsOneWidget);
  }

  Finder reasonField() => find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.hintText == 'Write your reason...',
      );

  Finder regField() => find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.hintText == 'Registration number',
      );

  Finder submitButton() => find.widgetWithText(ElevatedButton, 'Submit');

  Finder loadButton() => find.widgetWithText(ElevatedButton, 'Load');

  Finder confirmButton() =>
      find.widgetWithText(TextButton, 'Confirm extension');

  Future<void> fillReason(WidgetTester tester, String text) async {
    await tester.enterText(reasonField(), text);
    await tester.pump();
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase5b3_extension_');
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

    failReads = false;
    records = [
      {
        'requestID': 'REQ-1',
        'feeHead': 'Tuition Fee',
        'term': '1',
        'feeExtensionDate': '2026-12-31',
        'category': 'Medical',
        'requestBy': 'SYN-REG-001',
        'approvalStatus': '',
        'approvedBy': '',
        'approvedFeeExtensionDate': '',
      },
    ];

    transport = _FakeTransport();
    baseHandler = (options) async {
      final path = options.uri.path;
      if (path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
        return _jsonBody({'status': 'success'});
      }
      if (path.contains('/api/FeeExt/UpdateStudentFeeExtensionConsent')) {
        return _jsonBody({'status': 'success'});
      }
      if (path.contains('/api/FeeExt/GetFeeExtensionCategory')) {
        return _jsonBody([
          {'id': 'CAT-1', 'name': 'Medical'},
          {'id': 'CAT-2', 'name': 'Sports'},
        ]);
      }
      if (path.contains('/api/FeeExt/GetFeeDateExtensionPopup')) {
        return _jsonBody([]);
      }
      if (failReads) {
        return _jsonBody({'error': 'unavailable'}, status: 500);
      }
      if (path.contains('/api/FeeExt/GetFeeExtensionStudentDetails/')) {
        return _jsonBody({
          'name': 'Synthetic Student',
          'feeHead': 'Tuition Fee',
          'term': '1',
          'feeAccountCode': 'ACC-100',
        });
      }
      if (path.contains('/api/FeeExt/GetFeeBalance/')) {
        return _jsonBody([
          {
            'feeHead': 'Tuition Fee',
            'term': '1',
            'feeAccountCode': 'ACC-100',
            'debitAmount': '10000',
            'creditAmount': '0',
            'creditAmountPer': '0',
            'balanceAmount': '10000',
            'netBalance': '10000',
          },
        ]);
      }
      if (path.contains('/api/FeeExt/GetFeeSchedule/')) {
        return _jsonBody([
          {
            'feeHead': 'Tuition Fee',
            'startDate': '2026-01-01',
            'lastDate': '2026-01-10',
            'lateFeeCharges': '0',
            'termType': 'Term 1',
          },
        ]);
      }
      if (path.contains('/api/FeeExt/GetFeeDateExtensionRecord/')) {
        return _jsonBody(records);
      }
      return _jsonBody([]);
    };
    transport.handler = baseHandler;
    AuthService().rawDio.httpClientAdapter = transport;
  });

  group('Phase 05B.3 fee extension + consent safety', () {
    testWidgets('01. validation failures make zero mutation requests',
        (tester) async {
      await pumpExtension(tester);

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.text('Write your reason.'), findsOneWidget);
      expect(countOf('SaveStudentFeeExtension'), 0);
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);

      await fillReason(tester, 'Medical reason');
      await tester.enterText(regField(), '');
      await tester.pump();
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.text('Enter registration number.'), findsOneWidget);
      expect(countOf('SaveStudentFeeExtension'), 0);
    });

    testWidgets(
        '02. rapid taps and direct re-entry send one exact immutable payload',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Fee paid but not updated');

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      final onPressed = tester.widget<ElevatedButton>(submitButton()).onPressed!;
      onPressed();
      onPressed();
      await pumpUntil(
        tester,
        () => countOf('SaveStudentFeeExtension') == 1,
      );
      // Direct re-entry while the request is pending is rejected.
      onPressed();
      await tester.pump();
      expect(countOf('SaveStudentFeeExtension'), 1);

      // Editing the form while pending does not mutate the dispatched payload.
      await tester.enterText(reasonField(), 'Changed while pending');
      await tester.pump();

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump();
      await tester.pumpAndSettle();

      final saves = requestsOf('SaveStudentFeeExtension');
      expect(saves, hasLength(1));
      expect(saves.single.method, 'POST');
      final body = saves.single.body;
      expect(body.keys.toList(), [
        'RegNo',
        'FeeExtDate',
        'FeeAccountCode',
        'TermID',
        'Reason',
        'Category',
      ]);
      expect(body, {
        'RegNo': _userId,
        'FeeExtDate': _today(),
        'FeeAccountCode': 'ACC-100',
        'TermID': '1',
        'Reason': 'Fee paid but not updated',
        'Category': 'CAT-1',
      });
      expect(find.text(kFeeExtensionSuccessMessage), findsWidgets);
      // Successful Save never auto-chains the consent update stage.
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);
    });

    testWidgets('03. confirmed rejection preserves inputs and allows retry',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');

      var attempts = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          attempts++;
          if (attempts == 1) {
            return Future<ResponseBody>.value(
              _jsonBody(
                {'status': 'error', 'message': 'Invalid extension date'},
              ),
            );
          }
        }
        return baseHandler(options);
      };

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.text('Invalid extension date'), findsWidgets);
      expect(
        tester.widget<TextField>(reasonField()).controller!.text,
        'Medical reason',
      );

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text(kFeeExtensionSuccessMessage), findsWidgets);
    });

    testWidgets(
        '04. timeout is uncertain; duplicate dialog check-only recovery and deliberate retry',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');

      var attempts = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          attempts++;
          if (attempts == 1) {
            return Future<ResponseBody>.error(
              _dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
        }
        return baseHandler(options);
      };

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.text(kFeeExtensionUncertainMessage), findsWidgets);

      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(attempts, 1);

      final readsBefore = countOf('GetFeeExtensionStudentDetails');
      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(TextButton, 'Check requests'));
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(countOf('GetFeeExtensionStudentDetails'), readsBefore + 1);

      await tester.tap(submitButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit anyway'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text(kFeeExtensionSuccessMessage), findsWidgets);
    });

    testWidgets('05. connection loss is uncertain and is never auto-retried',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');

      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return baseHandler(options);
      };

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(find.text(kFeeExtensionUncertainMessage), findsWidgets);
      expect(find.text(kFeeExtensionSuccessMessage), findsNothing);
    });

    testWidgets(
        '06. empty, malformed, unknown and message-only responses stay uncertain',
        (tester) async {
      final scenarios = <String, Future<ResponseBody> Function(RequestOptions)>{
        'message-only': (_) async => _jsonBody({'message': 'Submitted'}),
        'unknown-nested': (_) async => _jsonBody({
              'feeDetails': {'message': 'ok'},
            }),
        'empty-map': (_) async => _jsonBody(<String, dynamic>{}),
        'list': (_) async => _jsonBody(<dynamic>[]),
        'empty-body': (_) async => _textBody(''),
        'malformed-json': (_) async => ResponseBody.fromString(
              '{broken',
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            ),
        'http-500': (_) async =>
            _jsonBody({'error': 'upstream'}, status: 500),
      };

      var index = 0;
      for (final entry in scenarios.entries) {
        index++;
        await pumpExtension(
          tester,
          key: ValueKey('screen-$index-${entry.key}'),
          appKey: ValueKey('app-$index-${entry.key}'),
        );
        await fillReason(tester, 'Medical reason');
        transport.handler = (options) {
          if (options.uri.path
              .contains('/api/FeeExt/SaveStudentFeeExtension')) {
            return entry.value(options);
          }
          return baseHandler(options);
        };
        final before = countOf('SaveStudentFeeExtension');
        await tester.tap(submitButton());
        await tester.pumpAndSettle();
        expect(
          countOf('SaveStudentFeeExtension'),
          before + 1,
          reason: entry.key,
        );
        expect(
          find.text(kFeeExtensionUncertainMessage),
          findsWidgets,
          reason: entry.key,
        );
        expect(
          find.text(kFeeExtensionSuccessMessage),
          findsNothing,
          reason: entry.key,
        );
        expect(
          countOf('UpdateStudentFeeExtensionConsent'),
          0,
          reason: entry.key,
        );
      }
    });

    testWidgets('07. auth pre-dispatch failure sends nothing; recovery needs replay',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');

      await tester.runAsync(() async {
        await CacheService().invalidate('bearer_token');
      });
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 0);
      expect(find.text(kFinancePreDispatchMessage), findsWidgets);

      await tester.runAsync(() async {
        CacheService().debugWriteFault = null;
        await CacheService().set(
          'bearer_token',
          'Bearer SYN-JWT',
          ttl: CacheService.bearerTokenTTL,
        );
        CacheService().debugWriteFault = CacheWriteFault.returnFalse;
      });
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(find.text(kFeeExtensionSuccessMessage), findsWidgets);
    });

    testWidgets(
        '08. successful Save is preserved when refresh fails and is not replayed',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');
      failReads = true;

      await tester.tap(submitButton());
      await tester.pumpAndSettle();

      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);
      expect(
        find.textContaining(
          'submitted successfully, but requests could not be refreshed',
        ),
        findsWidgets,
      );
      expect(find.byType(ErrorRetryWidget), findsNothing);

      // The completed stage is locked even though the read-only refresh failed.
      await tester.tap(submitButton());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);
      expect(
        find.textContaining('This fee extension request was already submitted.'),
        findsWidgets,
      );
    });

    testWidgets('09. consent eligibility, exact payload and duplicate lock',
        (tester) async {
      records = [
        ...records,
        {
          'requestID': 'REQ-APPROVED',
          'feeHead': 'Hostel Fee',
          'term': '1',
          'feeExtensionDate': '2026-12-30',
          'category': 'Medical',
          'requestBy': 'SYN-REG-001',
          'approvalStatus': 'Approved',
          'approvedBy': 'SYN-ADMIN',
          'approvedFeeExtensionDate': '2026-12-30',
        },
      ];
      await pumpExtension(tester);

      // Approved records never expose a confirmation action.
      expect(confirmButton(), findsOneWidget);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path
            .contains('/api/FeeExt/UpdateStudentFeeExtensionConsent')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      final onPressed = tester.widget<TextButton>(confirmButton()).onPressed!;
      onPressed();
      onPressed();
      await pumpUntil(
        tester,
        () => countOf('UpdateStudentFeeExtensionConsent') == 1,
      );
      onPressed();
      await tester.pump();
      expect(countOf('UpdateStudentFeeExtensionConsent'), 1);

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump();
      await tester.pumpAndSettle();

      final updates = requestsOf('UpdateStudentFeeExtensionConsent');
      expect(updates, hasLength(1));
      expect(updates.single.method, 'POST');
      expect(updates.single.body.keys.toList(), ['FeeExtensionID']);
      expect(updates.single.body, {'FeeExtensionID': 'REQ-1'});
      expect(find.text(kFeeExtensionConsentSuccessMessage), findsWidgets);
      expect(countOf('SaveStudentFeeExtension'), 0);

      await tester.tap(confirmButton());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(countOf('UpdateStudentFeeExtensionConsent'), 1);
      expect(
        find.textContaining('This extension request is already confirmed.'),
        findsWidgets,
      );
    });

    testWidgets('10. stale consent eligibility blocks dispatch after refresh',
        (tester) async {
      await pumpExtension(tester);
      final staleOnPressed =
          tester.widget<TextButton>(confirmButton()).onPressed!;

      records = [
        {
          ...records.first,
          'approvalStatus': 'Approved',
        },
      ];
      await tester.tap(loadButton());
      await tester.pumpAndSettle();
      expect(confirmButton(), findsNothing);

      staleOnPressed();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);
      expect(
        find.textContaining(
          'This fee extension request is no longer awaiting confirmation.',
        ),
        findsWidgets,
      );
    });

    testWidgets(
        '11. consent timeout preserves completed Save, checks read-only, then deliberate retry',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');
      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);

      var consentAttempts = 0;
      transport.handler = (options) {
        if (options.uri.path
            .contains('/api/FeeExt/UpdateStudentFeeExtensionConsent')) {
          consentAttempts++;
          if (consentAttempts == 1) {
            return Future<ResponseBody>.error(
              _dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
        }
        return baseHandler(options);
      };

      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      expect(consentAttempts, 1);
      expect(find.text(kFeeExtensionConsentUncertainMessage), findsWidgets);
      expect(countOf('SaveStudentFeeExtension'), 1);

      // The completed Save stage is never automatically restarted or duplicated.
      await tester.tap(confirmButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      final readsBefore = countOf('GetFeeExtensionStudentDetails');
      await tester.tap(find.widgetWithText(TextButton, 'Check requests'));
      await tester.pumpAndSettle();
      expect(consentAttempts, 1);
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(countOf('GetFeeExtensionStudentDetails'), readsBefore + 1);

      await tester.tap(confirmButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.widgetWithText(FilledButton, 'Submit anyway'));
      await tester.pumpAndSettle();
      expect(consentAttempts, 2);
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(find.text(kFeeExtensionConsentSuccessMessage), findsWidgets);

      await tester.tap(submitButton());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
    });

    testWidgets(
        '12. consent success is preserved when refresh fails and is not replayed',
        (tester) async {
      await pumpExtension(tester);
      failReads = true;

      await tester.tap(confirmButton());
      await tester.pumpAndSettle();
      expect(countOf('UpdateStudentFeeExtensionConsent'), 1);
      expect(countOf('SaveStudentFeeExtension'), 0);
      expect(
        find.textContaining('Requests could not be refreshed'),
        findsWidgets,
      );

      await tester.tap(confirmButton());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(countOf('UpdateStudentFeeExtensionConsent'), 1);
      expect(
        find.textContaining('This extension request is already confirmed.'),
        findsWidgets,
      );
    });

    testWidgets('13. stale search response cannot overwrite newer results',
        (tester) async {
      await pumpExtension(tester);

      final aDetails = Completer<ResponseBody>();
      final aBalance = Completer<ResponseBody>();
      final aSchedule = Completer<ResponseBody>();
      final aRecords = Completer<ResponseBody>();
      transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('/REG-A')) {
          if (path.contains('GetFeeExtensionStudentDetails')) {
            return aDetails.future;
          }
          if (path.contains('GetFeeBalance')) return aBalance.future;
          if (path.contains('GetFeeSchedule')) return aSchedule.future;
          if (path.contains('GetFeeDateExtensionRecord')) {
            return aRecords.future;
          }
        }
        if (path.contains('/REG-B')) {
          if (path.contains('GetFeeExtensionStudentDetails')) {
            return Future<ResponseBody>.value(
              _jsonBody({
                'name': 'Student B',
                'feeHead': 'Tuition B',
                'term': '2',
                'feeAccountCode': 'ACC-B',
              }),
            );
          }
          if (path.contains('GetFeeBalance')) {
            return Future<ResponseBody>.value(
              _jsonBody([
                {
                  'feeHead': 'Tuition B',
                  'term': '2',
                  'feeAccountCode': 'ACC-B',
                  'debitAmount': '500',
                  'creditAmount': '0',
                  'creditAmountPer': '0',
                  'balanceAmount': '500',
                  'netBalance': '500',
                },
              ]),
            );
          }
          if (path.contains('GetFeeSchedule')) {
            return Future<ResponseBody>.value(_jsonBody([]));
          }
          if (path.contains('GetFeeDateExtensionRecord')) {
            return Future<ResponseBody>.value(_jsonBody([]));
          }
        }
        return baseHandler(options);
      };

      await tester.enterText(regField(), 'REG-A');
      await tester.pump();
      await tester.tap(loadButton());
      await pumpUntil(
        tester,
        () => transport.requests
                .where((r) => r.url.contains('/REG-A'))
                .length ==
            4,
      );

      // Trigger a newer search for REG-B while REG-A is still pending.
      tester.widget<TextField>(regField()).onSubmitted?.call('REG-B');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Student B'), findsOneWidget);
      expect(find.textContaining('ACC-B'), findsWidgets);

      aDetails.complete(_jsonBody({
        'name': 'Student A',
        'feeHead': 'Tuition A',
        'term': '1',
        'feeAccountCode': 'ACC-A',
      }));
      aBalance.complete(_jsonBody([
        {
          'feeHead': 'Tuition A',
          'term': '1',
          'feeAccountCode': 'ACC-A',
          'debitAmount': '1000',
          'creditAmount': '0',
          'creditAmountPer': '0',
          'balanceAmount': '1000',
          'netBalance': '1000',
        },
      ]));
      aSchedule.complete(_jsonBody([]));
      aRecords.complete(_jsonBody([]));
      await tester.pumpAndSettle();

      expect(find.text('Student B'), findsOneWidget);
      expect(find.text('Student A'), findsNothing);
      expect(find.textContaining('ACC-A'), findsNothing);
      expect(find.textContaining('ACC-B'), findsWidgets);
    });

    testWidgets('14. disposal during pending Save is safe with no duplicate',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await tester.tap(submitButton());
      await pumpUntil(
        tester,
        () => countOf('SaveStudentFeeExtension') == 1,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(countOf('UpdateStudentFeeExtensionConsent'), 0);
    });

    testWidgets('15. rebuild while pending preserves guard and sends no duplicate',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      final onPressed = tester.widget<ElevatedButton>(submitButton()).onPressed!;
      onPressed();
      await pumpUntil(
        tester,
        () => countOf('SaveStudentFeeExtension') == 1,
      );

      await tester.pumpWidget(
        const MaterialApp(home: FeeExtensionScreen()),
      );
      await tester.pump(const Duration(milliseconds: 20));
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(
        find.byWidgetPredicate(
          (w) => w is ElevatedButton && w.onPressed == null,
        ),
        findsOneWidget,
      );

      onPressed();
      await tester.pump(const Duration(milliseconds: 20));
      expect(countOf('SaveStudentFeeExtension'), 1);

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
    });

    testWidgets('16. sensitive server text is never rendered',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');

      const sensitive =
          'token=SYN-TOKEN RegNo 12345678 https://pay.example/?session=SYN '
          'DioException stackTrace';
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          return Future<ResponseBody>.value(
            _jsonBody({'status': 'error', 'message': sensitive}),
          );
        }
        return baseHandler(options);
      };

      await tester.tap(submitButton());
      await tester.pumpAndSettle();
      expect(find.text(kFeeExtensionRejectionFallback), findsWidgets);
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('https://'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('stackTrace'), findsNothing);
    });

    testWidgets('17. Save and consent controllers operate independently',
        (tester) async {
      await pumpExtension(tester);
      await fillReason(tester, 'Medical reason');

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/api/FeeExt/SaveStudentFeeExtension')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await tester.tap(submitButton());
      await pumpUntil(
        tester,
        () => countOf('SaveStudentFeeExtension') == 1,
      );

      // Consent remains independently usable while Save is pending.
      await tester.tap(confirmButton());
      await pumpUntil(
        tester,
        () => countOf('UpdateStudentFeeExtensionConsent') == 1,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(countOf('UpdateStudentFeeExtensionConsent'), 1);

      gate.complete(_jsonBody({'status': 'success'}));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(countOf('SaveStudentFeeExtension'), 1);
      expect(countOf('UpdateStudentFeeExtensionConsent'), 1);
    });
  });
}
