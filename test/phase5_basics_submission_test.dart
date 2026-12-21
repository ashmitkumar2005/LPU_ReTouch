import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/engagement/engagement_submission.dart';
import 'package:lpu_touch/screens/back_to_basics_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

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

class _RecordedRequest {
  final String method;
  final String url;
  final Object? data;

  const _RecordedRequest(this.method, this.url, this.data);

  Object? get decodedBody {
    final raw = data;
    if (raw is String) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return raw;
      }
    }
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return raw;
  }
}

class _FakeTransport implements HttpClientAdapter {
  final List<_RecordedRequest> requests = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  int countOf(String fragment) =>
      requests.where((r) => r.url.contains(fragment)).length;

  List<_RecordedRequest> requestsOf(String fragment) =>
      requests.where((r) => r.url.contains(fragment)).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(_RecordedRequest(
      options.method,
      options.uri.toString(),
      options.data,
    ));
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _topicsResponse() => {
      'item1': [
        {
          'topicID': 'TOP1',
          'topicDescription': 'Synthetic Topic',
          'topicDate': '2026-12-21',
          'link': '',
          'tip': 'Synthetic tip',
          'isAttempt': false,
          'topicRead': false,
        }
      ]
    };

Map<String, dynamic> _testsResponse() => {
      'item1': [
        {
          'testId': 'TEST1',
          'testName': 'Synthetic Test',
          'testTime': '2',
          'numberOfQuestions': '2',
          'startDateTime': '2026-12-20 00:00',
          'endDateTime': '2026-12-22 00:00',
          'canStart': true,
          'attemptMessage': '',
        }
      ]
    };

Map<String, dynamic> _questionsResponse() => {
      'item1': [
        {
          'questionId': 'Q1',
          'questionDescription': 'Question One',
          'optionsList': {
            'Options': [
              {'OptionId': 'O1', 'OptionDescription': 'Q1 Option A'},
              {'OptionId': 'O2', 'OptionDescription': 'Q1 Option B'},
            ]
          }
        },
        {
          'questionId': 'Q2',
          'questionDescription': 'Question Two',
          'optionsList': {
            'Options': [
              {'OptionId': 'O1', 'OptionDescription': 'Q2 Option A'},
              {'OptionId': 'O2', 'OptionDescription': 'Q2 Option B'},
            ]
          }
        },
      ]
    };

Map<String, dynamic> _successAttempt([String message = 'Saved successfully']) =>
    {
      'item1': [
        {'returnMessage': message, 'isSubmitted': true}
      ]
    };

Map<String, dynamic> _rejectedAttempt([String message = 'Rejected']) => {
      'item1': [
        {'returnMessage': message, 'isSubmitted': false}
      ]
    };

Map<String, dynamic> _uncertainAttempt() => {
      'item1': [
        {'returnMessage': 'Submitted successfully'}
      ]
    };

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 180,
}) async {
  for (var i = 0; i < maxPumps && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> _pumpDialogOpen(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _setTallSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(finder);
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late DateTime fakeNow;

  late Future<ResponseBody> Function(RequestOptions) submitTestHandler;
  late Future<ResponseBody> Function(RequestOptions) submitTopicHandler;
  late Future<ResponseBody> Function(RequestOptions) markReadHandler;
  late Future<ResponseBody> Function(RequestOptions) keyHandler;
  late Future<ResponseBody> Function(RequestOptions) summaryHandler;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase5_basics_');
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
    fakeNow = DateTime.utc(2026, 12, 21, 10, 0, 0);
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
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;

    submitTestHandler = (_) async => _jsonBody(_successAttempt());
    submitTopicHandler = (_) async => _jsonBody(_rejectedAttempt());
    markReadHandler = (_) async => _jsonBody({'status': false});
    keyHandler = (_) async => _jsonBody({'isValid': true});
    summaryHandler = (_) async => _jsonBody({
          'summary': {'totalAttempted': 0, 'rightAttempt': 0}
        });

    transport = _FakeTransport();
    transport.handler = (options) async {
      final path = options.uri.path;
      if (path.contains('GetBackToBasicsValidateTestKey')) {
        return keyHandler(options);
      }
      if (path.contains('GetAllTopicsListByLoginUser') ||
          path.contains('GetArchievedTopicsListByLoginUser')) {
        return _jsonBody(_topicsResponse());
      }
      if (path.contains('GetBackToBasicsGetTestDtails')) {
        return _jsonBody(_testsResponse());
      }
      if (path.contains('GetBackToBasicsGetTestQuestions')) {
        return _jsonBody(_questionsResponse());
      }
      if (path.contains('GetBackToBasicsTopicQuestions')) {
        return _jsonBody(_questionsResponse());
      }
      if (path.contains('GetTopicQuestionAttemptSummary')) {
        return summaryHandler(options);
      }
      if (path.contains('BackToBasicsSubmitTestResponse')) {
        return submitTestHandler(options);
      }
      if (path.contains('BackToBasicsSubmitTopicQuestionAttempt')) {
        return submitTopicHandler(options);
      }
      if (path.contains('MarkTopicAsRead')) {
        return markReadHandler(options);
      }
      return _jsonBody(<dynamic>[]);
    };
    AuthService().rawDio.httpClientAdapter = transport;
  });

  Future<void> openTestRun(WidgetTester tester) async {
    await _setTallSurface(tester);
    await tester.pumpWidget(MaterialApp(
      home: BackToBasicsScreen(now: () => fakeNow),
    ));
    await tester.pump();
    await _pumpUntil(
      tester,
      () => find.text('Synthetic Topic').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Tests'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _pumpUntil(
      tester,
      () => find.text('Synthetic Test').evaluate().isNotEmpty,
    );
    await _tapVisible(tester, find.text('Start Test'));
    await _pumpDialogOpen(tester);
    // Leave the optional test key blank.
    await tester.tap(find.widgetWithText(TextButton, 'Start'));
    await tester.pump();
    await _pumpUntil(
      tester,
      () => find.textContaining('Time left:').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('Time left:'), findsOneWidget);
    expect(transport.countOf('BackToBasicsGetTestQuestions'), 1);
  }

  Future<void> openTopicSheet(WidgetTester tester) async {
    await _setTallSurface(tester);
    await tester.pumpWidget(MaterialApp(
      home: BackToBasicsScreen(now: () => fakeNow),
    ));
    await tester.pump();
    await _pumpUntil(
      tester,
      () => find.text('Synthetic Topic').evaluate().isNotEmpty,
    );
    await _tapVisible(tester, find.text('Synthetic Topic'));
    await _pumpDialogOpen(tester);
    await _pumpUntil(
      tester,
      () => find.text('Q1 Option A').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> chooseBothAnswers(WidgetTester tester) async {
    await _tapVisible(tester, find.text('Q1 Option A'));
    await _tapVisible(tester, find.text('Q2 Option B'));
    await tester.pump();
  }

  group('timed BackToBasics test submission', () {
    testWidgets(
        'manual success snapshots all answers and blocks duplicate taps',
        (tester) async {
      await openTestRun(tester);
      expect(find.text('Time left: 02:00'), findsOneWidget);
      await chooseBothAnswers(tester);

      // Two taps before any pump exercise direct re-entry while the button
      // widget has not rebuilt yet.
      await tester.ensureVisible(find.text('Submit Test'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Submit Test'));
      await tester.tap(find.text('Submit Test'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Test Submitted').evaluate().isNotEmpty,
      );
      await _pumpDialogOpen(tester);

      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);
      final body = transport
          .requestsOf('BackToBasicsSubmitTestResponse')
          .single
          .decodedBody as Map<String, dynamic>;
      expect(body['TestID'], 'TEST1');
      expect(body['TimeRemaiing'], '02:00');
      expect(body['QuestionList'], [
        {'questionId': 'Q1', 'optionId': 'O1'},
        {'questionId': 'Q2', 'optionId': 'O2'},
      ]);
      expect(body['QuestionList'], isA<List<Map<String, dynamic>>>());
      expect(find.text('Test Submitted'), findsOneWidget);
      expect(find.text(kBasicsTestSuccessMessage), findsWidgets);

      await tester.tap(find.widgetWithText(TextButton, 'OK'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Synthetic Test').evaluate().isNotEmpty,
      );
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
        'manual pending at expiry does not dispatch a second timeout request',
        (tester) async {
      final completer = Completer<ResponseBody>();
      submitTestHandler = (_) => completer.future;
      await openTestRun(tester);
      await chooseBothAnswers(tester);

      await _tapVisible(tester, find.text('Submit Test'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('BackToBasicsSubmitTestResponse') == 1,
      );
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);

      fakeNow = fakeNow.add(const Duration(seconds: 121));
      await tester.pump(const Duration(seconds: 1));
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);

      completer.complete(_jsonBody(_successAttempt()));
      await _pumpUntil(
        tester,
        () => find.text('Test Submitted').evaluate().isNotEmpty,
      );
      await _pumpDialogOpen(tester);
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);
      expect(find.text('Test Submitted'), findsOneWidget);
    });

    testWidgets(
        'manual rejection at expiry allows one automatic timeout submission',
        (tester) async {
      final completer = Completer<ResponseBody>();
      var calls = 0;
      submitTestHandler = (options) {
        calls++;
        if (calls == 1) return completer.future;
        return Future.value(_jsonBody(_successAttempt()));
      };
      await openTestRun(tester);
      await chooseBothAnswers(tester);

      await _tapVisible(tester, find.text('Submit Test'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('BackToBasicsSubmitTestResponse') == 1,
      );

      fakeNow = fakeNow.add(const Duration(seconds: 121));
      await tester.pump(const Duration(seconds: 1));
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);

      completer.complete(_jsonBody(_rejectedAttempt()));
      await _pumpUntil(
        tester,
        () => find.text('Test Submitted').evaluate().isNotEmpty,
      );
      await _pumpDialogOpen(tester);

      final requests = transport.requestsOf('BackToBasicsSubmitTestResponse');
      expect(requests, hasLength(2));
      final autoBody = requests[1].decodedBody as Map<String, dynamic>;
      expect(autoBody['TimeRemaiing'], '00:00');
      expect(autoBody['QuestionList'], [
        {'questionId': 'Q1', 'optionId': 'O1'},
        {'questionId': 'Q2', 'optionId': 'O2'},
      ]);

      // Repeated lifecycle callbacks after settlement cannot add requests.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 2);
    });

    testWidgets(
        'timeout automatically submits only answered questions and locks edits',
        (tester) async {
      final completer = Completer<ResponseBody>();
      submitTestHandler = (_) => completer.future;
      await openTestRun(tester);
      await _tapVisible(tester, find.text('Q1 Option A'));
      await tester.pump();

      fakeNow = fakeNow.add(const Duration(seconds: 121));
      await tester.pump(const Duration(seconds: 1));
      await _pumpUntil(
        tester,
        () => transport.countOf('BackToBasicsSubmitTestResponse') == 1,
      );
      expect(find.text('Time left: 00:00'), findsOneWidget);

      // The timed-out request is locked; tapping another option must not
      // mutate the dispatched payload.
      await tester.tap(find.text('Q2 Option A'), warnIfMissed: false);
      await tester.pump();

      final requests = transport.requestsOf('BackToBasicsSubmitTestResponse');
      expect(requests, hasLength(1));
      final body = requests.single.decodedBody as Map<String, dynamic>;
      expect(body['TimeRemaiing'], '00:00');
      expect(body['QuestionList'], [
        {'questionId': 'Q1', 'optionId': 'O1'},
      ]);

      completer.complete(_jsonBody(_successAttempt()));
      await _pumpUntil(
        tester,
        () => find.text('Test Submitted').evaluate().isNotEmpty,
      );
      await _pumpDialogOpen(tester);
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);
    });

    testWidgets('uncertain manual submission is never auto-replayed at expiry',
        (tester) async {
      submitTestHandler = (_) async => _jsonBody(_uncertainAttempt());
      await openTestRun(tester);
      await chooseBothAnswers(tester);

      await _tapVisible(tester, find.text('Submit Test'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () =>
            transport.countOf('BackToBasicsSubmitTestResponse') == 1 &&
            find.text(kBasicsTestUncertainMessage).evaluate().isNotEmpty,
      );

      fakeNow = fakeNow.add(const Duration(seconds: 121));
      await tester.pump(const Duration(seconds: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 2));

      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 1);
      expect(find.text('Test Submitted'), findsNothing);
      expect(find.text('Time left: 00:00'), findsOneWidget);
      // Selections remain visible and edits are blocked after expiry.
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));
      await tester.tap(find.text('Q2 Option A'), warnIfMissed: false);
      await tester.pump();
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));
    });

    testWidgets(
        'resume after background expiry dispatches once and grants no extra time',
        (tester) async {
      await openTestRun(tester);
      await _tapVisible(tester, find.text('Q1 Option A'));
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // Wall time advances while backgrounded/sleeping; timer callbacks grant
      // no extra time.
      fakeNow = fakeNow.add(const Duration(seconds: 130));
      await tester.pump(const Duration(seconds: 1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _pumpUntil(
        tester,
        () => find.text('Test Submitted').evaluate().isNotEmpty,
      );
      await _pumpDialogOpen(tester);

      final requests = transport.requestsOf('BackToBasicsSubmitTestResponse');
      expect(requests, hasLength(1));
      final body = requests.single.decodedBody as Map<String, dynamic>;
      expect(body['TimeRemaiing'], '00:00');
      expect(body['QuestionList'], [
        {'questionId': 'Q1', 'optionId': 'O1'},
      ]);
    });

    testWidgets(
        'confirmed rejection near deadline preserves remaining time and allows retry',
        (tester) async {
      submitTestHandler = (_) async => _jsonBody(_rejectedAttempt());
      await openTestRun(tester);
      await chooseBothAnswers(tester);

      fakeNow = fakeNow.add(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Time left: 01:30'), findsOneWidget);

      await _tapVisible(tester, find.text('Submit Test'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () =>
            transport.countOf('BackToBasicsSubmitTestResponse') == 1 &&
            find.text(kBasicsTestRejectionMessage).evaluate().isNotEmpty,
      );
      // Rejection never resets the fixed deadline.
      expect(find.text('Time left: 01:30'), findsOneWidget);
      expect(find.text('Test Submitted'), findsNothing);

      submitTestHandler = (_) async => _jsonBody(_successAttempt());
      await _tapVisible(tester, find.text('Submit Test'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Test Submitted').evaluate().isNotEmpty,
      );
      await _pumpDialogOpen(tester);
      expect(transport.countOf('BackToBasicsSubmitTestResponse'), 2);
    });

    testWidgets('uncertain key validation blocks start and exposes no raw data',
        (tester) async {
      keyHandler = (_) async => _jsonBody({'message': 'valid'});
      await _setTallSurface(tester);
      await tester.pumpWidget(MaterialApp(
        home: BackToBasicsScreen(now: () => fakeNow),
      ));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Synthetic Topic').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Tests'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await _pumpUntil(
        tester,
        () => find.text('Synthetic Test').evaluate().isNotEmpty,
      );
      await _tapVisible(tester, find.text('Start Test'));
      await _pumpDialogOpen(tester);
      await tester.enterText(find.byType(TextField), 'SYN-KEY');
      await tester.tap(find.widgetWithText(TextButton, 'Start'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find
            .text("We couldn't confirm the test key. Please try again.")
            .evaluate()
            .isNotEmpty,
      );
      expect(transport.countOf('ValidateTestKey'), 1);
      expect(transport.countOf('BackToBasicsGetTestQuestions'), 0);
      expect(find.textContaining('Time left:'), findsNothing);
      await tester.pump(const Duration(seconds: 5));

      keyHandler = (_) async => _jsonBody({'isValid': true});
      await _tapVisible(tester, find.text('Start Test'));
      await _pumpDialogOpen(tester);
      await tester.enterText(find.byType(TextField), 'SYN-KEY');
      await tester.tap(find.widgetWithText(TextButton, 'Start'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.textContaining('Time left:').evaluate().isNotEmpty,
      );
      expect(transport.countOf('ValidateTestKey'), 2);
      expect(transport.countOf('BackToBasicsGetTestQuestions'), 1);
    });
  });

  group('BackToBasics topic sheet', () {
    Future<void> openTopicRun(WidgetTester tester) async {
      await openTopicSheet(tester);
    }

    testWidgets(
        'rejected attempt preserves selections and refreshes summary only after success',
        (tester) async {
      await openTopicRun(tester);
      expect(find.text('Attempted 0'), findsOneWidget);
      final initialSummaryCalls =
          transport.countOf('GetTopicQuestionAttemptSummary');
      expect(initialSummaryCalls, 1);

      await chooseBothAnswers(tester);
      await _tapVisible(tester, find.text('Submit Answers'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () =>
            transport.countOf('BackToBasicsSubmitTopicQuestionAttempt') == 1 &&
            find.text(kBasicsTopicRejectionMessage).evaluate().isNotEmpty,
      );
      expect(
        transport.countOf('GetTopicQuestionAttemptSummary'),
        1,
        reason: 'Rejected attempt must not refresh summary',
      );
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));

      summaryHandler = (_) async => _jsonBody({
            'summary': {'totalAttempted': 2, 'rightAttempt': 2}
          });
      submitTopicHandler = (_) async => _jsonBody(_successAttempt('Accepted'));
      await _tapVisible(tester, find.text('Submit Answers'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () =>
            transport.countOf('BackToBasicsSubmitTopicQuestionAttempt') == 2 &&
            transport.countOf('GetTopicQuestionAttemptSummary') == 2,
      );
      await tester.pump(const Duration(milliseconds: 50));

      final requests =
          transport.requestsOf('BackToBasicsSubmitTopicQuestionAttempt');
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(request.decodedBody, {
          'topicID': 'TOP1',
          'questionList': [
            {'QuestionId': 'Q1', 'OptionId': 'O1'},
            {'QuestionId': 'Q2', 'OptionId': 'O2'},
          ],
        });
      }
      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Attempted 2'), findsOneWidget);
      expect(find.text('Right 2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('summary refresh failure never replays accepted attempt',
        (tester) async {
      submitTopicHandler = (_) async => _jsonBody(_successAttempt('Accepted'));
      summaryHandler = (_) async => throw StateError('synthetic read failure');
      await openTopicRun(tester);

      await chooseBothAnswers(tester);
      await _tapVisible(tester, find.text('Submit Answers'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Submitted').evaluate().isNotEmpty,
      );
      await tester.pump(const Duration(seconds: 2));

      expect(transport.countOf('BackToBasicsSubmitTopicQuestionAttempt'), 1);
      expect(find.text('Submitted'), findsOneWidget);
    });

    testWidgets(
        'uncertain attempt requires deliberate confirmation before resubmission',
        (tester) async {
      submitTopicHandler = (_) async => _jsonBody(_uncertainAttempt());
      await openTopicRun(tester);
      await chooseBothAnswers(tester);

      await _tapVisible(tester, find.text('Submit Answers'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () =>
            transport.countOf('BackToBasicsSubmitTopicQuestionAttempt') == 1 &&
            find.text(kBasicsTopicUncertainMessage).evaluate().isNotEmpty,
      );

      await _tapVisible(tester, find.text('Submit Answers'));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(transport.countOf('BackToBasicsSubmitTopicQuestionAttempt'), 1);

      summaryHandler = (_) async => _jsonBody({
            'summary': {'totalAttempted': 1, 'rightAttempt': 1}
          });
      submitTopicHandler = (_) async => _jsonBody(_successAttempt('Accepted'));
      await _tapVisible(tester, find.text('Submit Answers'));
      await _pumpDialogOpen(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('BackToBasicsSubmitTopicQuestionAttempt') == 2,
      );
      expect(find.text('Submitted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
        'mark-read is deduplicated and supplementary failure does not block access',
        (tester) async {
      final completer = Completer<ResponseBody>();
      markReadHandler = (_) => completer.future;
      await openTopicRun(tester);
      expect(find.text('Q1 Option A'), findsOneWidget);

      await _tapVisible(tester, find.text('Mark as Read'));
      await _tapVisible(tester, find.text('Mark as Read'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('MarkTopicAsRead') == 1,
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(transport.countOf('MarkTopicAsRead'), 1);

      completer.complete(_jsonBody(
          {'status': false, 'message': 'Synthetic mark-read failure'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kMarkReadRejectionMessage).evaluate().isNotEmpty,
      );
      expect(find.text('Q1 Option A'), findsOneWidget);
      await _tapVisible(tester, find.text('Q1 Option A'));
      await tester.pump();
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));
    });
  });
}
