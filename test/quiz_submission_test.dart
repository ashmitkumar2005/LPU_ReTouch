import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/models/academic_models.dart';
import 'package:lpu_touch/screens/quiz_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';
const String _ratingUncertain =
    "We couldn't confirm your feedback submission. Please check the quiz status before submitting again.";
const String _quizUncertain =
    "We couldn't confirm your quiz submission. Please check the quiz status before submitting again.";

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

  Map<String, dynamic> get body => Map<String, dynamic>.from(data as Map);
  String get xml => body['XMLData'] as String;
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
    requests.add(_RecordedRequest(options.method, options.uri.toString(), options.data));
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _questionData({
  List<Map<String, dynamic>>? ratings,
  List<Map<String, dynamic>>? questions,
}) =>
    <String, dynamic>{
      'Ratings': ratings ??
          [
            {
              'QuestionId': 'R1',
              'QuestionText': 'Rate the lecture',
              'options': [
                {'Id': 'RO1', 'OptionText': 'Rating option A'},
                {'Id': 'RO2', 'OptionText': 'Rating option B'},
              ],
            },
          ],
      'Questions': questions ??
          [
            {
              'QuestionId': 'Q1',
              'QuestionText': 'Question one',
              'options': [
                {'Id': 'QO1', 'OptionText': 'Question option A'},
                {'Id': 'QO2', 'OptionText': 'Question option B'},
              ],
            },
          ],
    };

const QuizSubject _subject = QuizSubject(
  courseCode: 'CSE101',
  courseName: 'Synthetic Course',
  raw: {'CourseCode': 'CSE101'},
);

QuizItem _quiz({String id = 'QZ1', String lectureType = 'Lecture'}) => QuizItem(
      quizId: id,
      courseCode: 'CSE101',
      lectureType: lectureType,
      lectureDate: '2026-12-21',
      lectureFromTime: '09:00 AM',
      noOfQuestions: '1',
      rightAnswers: '',
      lectureNumber: '1',
      facultyLogin: 'SYN-FAC',
      alongWithFeedback: '',
      raw: {
        'QuizId': id,
        'CourseCode': 'CSE101',
        'LectureType': lectureType,
      },
    );

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late Map<String, dynamic> questionData;
  late Future<ResponseBody> Function(RequestOptions options) baseHandler;

  int countOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).length;

  List<_RecordedRequest> requestsOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).toList();

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase05b2a_quiz_');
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
    // Submission endpoints and quiz questions are uncached; disable Hive disk
    // writes so widget-test fake-async teardown stays deterministic.
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;
    questionData = _questionData();
    baseHandler = (options) async {
      final path = options.uri.path;
      if (path.contains('/GetQuickQuizQuestions')) {
        return _jsonBody(questionData);
      }
      if (path.contains('/SaveQuickQuizResponse')) {
        return _jsonBody({
          'SaveQuickQuizResponseResult': {
            'ReturnValue': '1',
            'ReturnValue2': 'Saved',
          },
        });
      }
      if (path.contains('/InsertQuickQuizResponse')) {
        return _jsonBody({
          'InsertQuickQuizResponseResult': {
            'ReturnValue': '1',
            'ReturnValue2': 'Saved',
          },
        });
      }
      if (path.contains('/GetLectureQuizCount') ||
          path.contains('/GetQuickQuizCompletedQuizs')) {
        return _jsonBody([]);
      }
      return _jsonBody([]);
    };
    transport = _FakeTransport()..handler = baseHandler;
    AuthService().rawDio.httpClientAdapter = transport;
  });

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    int maxPumps = 120,
  }) async {
    for (var i = 0; i < maxPumps && !condition(); i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  // Dialogs can appear while the submit button's busy spinner is animating,
  // so bound the pumps instead of waiting for animations to settle.
  Future<void> pumpDialogOpen(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pumpQuiz(
    WidgetTester tester, {
    QuizItem? quiz,
    QuizSubject subject = _subject,
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: QuizDetailScreen(quiz: quiz ?? _quiz(), subject: subject),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await pumpUntil(
        tester,
        () =>
            countOf('GetQuickQuizQuestions') >= 1 &&
            find.byType(ElevatedButton).evaluate().isNotEmpty,
      );
    }
  }

  Finder submitFinder() => find.byType(ElevatedButton);

  Future<void> ensureSubmitVisible(WidgetTester tester) async {
    await tester.ensureVisible(submitFinder());
    await tester.pumpAndSettle();
  }

  Future<void> tapOption(WidgetTester tester, String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> answerDefaults(
    WidgetTester tester, {
    List<String> labels = const ['Rating option A', 'Question option A'],
  }) async {
    for (final label in labels) {
      await tapOption(tester, label);
    }
  }

  Future<void> tapSubmit(WidgetTester tester) async {
    await ensureSubmitVisible(tester);
    await tester.tap(submitFinder());
  }

  group('A. quiz submission safety — guards and immutability', () {
    testWidgets('01. ten rapid Submit taps create one combined submission '
        'and lock pending controls', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      final ratingGate = Completer<ResponseBody>();
      final answerGate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return ratingGate.future;
        }
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return answerGate.future;
        }
        return baseHandler(options);
      };

      final onSubmitBefore = tester.widget<ElevatedButton>(submitFinder()).onPressed!;
      await ensureSubmitVisible(tester);
      for (var i = 0; i < 10; i++) {
        await tester.tap(submitFinder(), warnIfMissed: false);
      }
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      // Selection changes are ignored while pending.
      await tester.tap(find.text('Rating option B'), warnIfMissed: false);
      await tester.tap(find.text('Question option B'), warnIfMissed: false);
      await tester.pump();

      ratingGate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await pumpUntil(tester, () => countOf('InsertQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);

      answerGate.complete(_jsonBody({
        'InsertQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pumpAndSettle();

      expect(find.text('Quiz submitted successfully.'), findsWidgets);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);

      final ratingRequest = requestsOf('SaveQuickQuizResponse').single;
      final answerRequest = requestsOf('InsertQuickQuizResponse').single;
      expect(
        transport.requests.indexOf(ratingRequest) <
            transport.requests.indexOf(answerRequest),
        isTrue,
      );
      expect(ratingRequest.xml, contains('<QuestionId>R1</QuestionId>'));
      expect(ratingRequest.xml, contains('<OptionId>RO1</OptionId>'));
      expect(ratingRequest.xml, isNot(contains('RO2')));
      expect(answerRequest.xml, contains('<QuestionId>Q1</QuestionId>'));
      expect(answerRequest.xml, contains('<OptionId>QO1</OptionId>'));
      expect(answerRequest.xml, isNot(contains('QO2')));

      // Direct handler re-entry after confirmed completion is blocked.
      onSubmitBefore();
      await tester.pump(const Duration(milliseconds: 100));
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
    });

    testWidgets('02. direct handler re-entry creates exactly one request',
        (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      final onSubmit = tester.widget<ElevatedButton>(submitFinder()).onPressed!;
      onSubmit();
      onSubmit();
      onSubmit();
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      expect(countOf('SaveQuickQuizResponse'), 1);
      gate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
    });

    testWidgets('03. validation errors make zero requests and release guard',
        (tester) async {
      await pumpQuiz(tester);

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Please answer all rating questions.'), findsWidgets);
      expect(countOf('SaveQuickQuizResponse'), 0);
      expect(countOf('InsertQuickQuizResponse'), 0);

      await tapOption(tester, 'Rating option A');
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Please answer all questions.'), findsWidgets);
      expect(countOf('SaveQuickQuizResponse'), 0);
      expect(countOf('InsertQuickQuizResponse'), 0);

      await tapOption(tester, 'Question option A');
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
    });

    testWidgets('04. payload snapshots quiz identity and selections before '
        'async work', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await ensureSubmitVisible(tester);
      await tester.tap(submitFinder());
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      // Attempt conflicting edits while the request is in flight; locked
      // controls must keep the original selection.
      await tester.tap(find.text('Rating option B'), warnIfMissed: false);
      await tester.pump();
      expect(countOf('SaveQuickQuizResponse'), 1);

      gate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pumpAndSettle();

      final rating = requestsOf('SaveQuickQuizResponse').single.body;
      expect(rating['QuizId'], 'QZ1');
      expect(rating['CourseCode'], 'CSE101');
      expect(rating['LectureDate'], '2026-12-21');
      expect(rating['LectureNumber'], '1');
      expect(rating['TeacherId'], 'SYN-FAC');
      expect(rating['LoginName'], _userId);
      expect(rating['AccessToken'], _token);
      expect(rating['deviceId'], _deviceId);
      expect(
        rating['XMLData'],
        '<DocumentElement><QuizResponseTable><QuestionId>R1</QuestionId>'
        '<OptionId>RO1</OptionId><TimeRemaining>0</TimeRemaining>'
        '</QuizResponseTable></DocumentElement>',
      );
      final answer = requestsOf('InsertQuickQuizResponse').single.body;
      expect(answer['QuizId'], 'QZ1');
      expect(answer['LoginName'], _userId);
      expect(answer['AccessToken'], _token);
      expect(answer['deviceId'], _deviceId);
      expect(
        answer['XMLData'],
        '<DocumentElement><QuizResponseTable><QuestionId>Q1</QuestionId>'
        '<OptionId>QO1</OptionId><TimeRemaining>0</TimeRemaining>'
        '</QuizResponseTable></DocumentElement>',
      );
    });

    testWidgets('05. submission guard is independent per quiz identity',
        (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      final firstGate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/GetQuickQuizQuestions') &&
            options.uri.path.contains('QZ2')) {
          return Future<ResponseBody>.value(_jsonBody(_questionData(
            ratings: const [],
            questions: [
              {
                'QuestionId': 'BQ1',
                'QuestionText': 'Question B',
                'options': [
                  {'Id': 'BQO1', 'OptionText': 'B option A'},
                ],
              },
            ],
          )));
        }
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return firstGate.future;
        }
        return baseHandler(options);
      };

      await ensureSubmitVisible(tester);
      await tester.tap(submitFinder());
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      // Replace with a different quiz in the same widget position.
      await tester.pumpWidget(
        MaterialApp(
          home: QuizDetailScreen(quiz: _quiz(id: 'QZ2'), subject: _subject),
        ),
      );
      await pumpUntil(
        tester,
        () => find.text('B option A').evaluate().isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('B option A'), findsOneWidget);
      expect(find.text('Rating option A'), findsNothing);

      // The old quiz's pending rating response must not dispatch answers or
      // leak its stage/result into the new quiz.
      firstGate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pump(const Duration(milliseconds: 100));

      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.text('Quiz submitted successfully.'), findsNothing);

      await tapOption(tester, 'B option A');
      await tapSubmit(tester);
      await tester.pumpAndSettle();

      final saves = requestsOf('SaveQuickQuizResponse');
      expect(saves, hasLength(1));
      expect(saves.single.body['QuizId'], 'QZ1');
      final inserts = requestsOf('InsertQuickQuizResponse');
      expect(inserts, hasLength(1));
      expect(inserts.single.body['QuizId'], 'QZ2');
      expect(inserts.single.xml, contains('<OptionId>BQO1</OptionId>'));
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
    });
  });

  group('B. quiz submission variants and stage ordering', () {
    testWidgets('06. ratings-only submits only SaveQuickQuizResponse',
        (tester) async {
      questionData = _questionData(questions: []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Rating option A']);

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.text('Quiz feedback submitted successfully.'), findsWidgets);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);

      await tester.tap(submitFinder(), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
    });

    testWidgets('07. questions-only submits only InsertQuickQuizResponse',
        (tester) async {
      questionData = _questionData(ratings: const []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Question option A']);

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(countOf('SaveQuickQuizResponse'), 0);
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);
      final body = requestsOf('InsertQuickQuizResponse').single.body;
      expect(body.containsKey('CourseCode'), isFalse);
      expect(
        body['XMLData'],
        contains('<QuestionId>Q1</QuestionId><OptionId>QO1</OptionId>'),
      );
    });

    testWidgets('08. combined flow sends ratings then answers once', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      final saves = requestsOf('SaveQuickQuizResponse');
      final inserts = requestsOf('InsertQuickQuizResponse');
      expect(
        transport.requests.indexOf(saves.single) <
            transport.requests.indexOf(inserts.single),
        isTrue,
      );
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
    });

    testWidgets('09. confirmed rating rejection stops answer dispatch and '
        'allows corrected deliberate retry', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.value(_jsonBody({
            'SaveQuickQuizResponseResult': {
              'ReturnValue': '0',
              'ReturnValue2': 'Invalid feedback',
            },
          }));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.text('Invalid feedback'), findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNotNull);
      expect(find.text('Previous submission unconfirmed'), findsNothing);

      // Confirmed rejection preserves selections and allows correction.
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));
      await tapOption(tester, 'Rating option B');
      transport.handler = baseHandler;
      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 2);
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(
        requestsOf('SaveQuickQuizResponse').last.xml,
        contains('<OptionId>RO2</OptionId>'),
      );
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
    });

    testWidgets('10. uncertain rating timeout stops answers and warns on '
        'resubmission', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.text(_ratingUncertain), findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));

      await tester.pump(const Duration(seconds: 2));
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);

      // Uncertain resubmission requires explicit duplicate-risk confirmation.
      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));
    });

    testWidgets('11. rating success then answer timeout keeps stage and '
        'never replays ratings', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.textContaining('Your feedback was saved'), findsWidgets);
      expect(find.textContaining('Automatic resubmission is disabled'),
          findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));

      await tester.pump(const Duration(seconds: 2));
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);

      // Tapping again shows the explicit partial-submission limitation and
      // dispatches no mutation.
      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      expect(find.text('Submission partially completed'), findsOneWidget);
      expect(find.textContaining('Automatic resubmission is disabled'),
          findsWidgets);
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
    });

    testWidgets('12. answer rejection preserves selections and partial state',
        (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.value(
            _jsonBody({'message': 'Invalid answer'}, status: 400),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.textContaining('Your feedback was saved'), findsWidgets);
      expect(find.textContaining('rejected your quiz answers'), findsWidgets);
      expect(find.textContaining('Automatic resubmission is disabled'),
          findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));

      await tester.tap(find.text('Question option B'), warnIfMissed: false);
      await tester.pump();
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));

      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      expect(find.text('Submission partially completed'), findsOneWidget);
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });
  });

  group('C. response classification, ambiguity, recovery and privacy', () {
    testWidgets('13. empty response never implies success', (tester) async {
      questionData = _questionData(questions: []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Rating option A']);

      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.value(_jsonBody({}));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(find.text(_ratingUncertain), findsWidgets);
      expect(find.text('Quiz feedback submitted successfully.'), findsNothing);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));
    });

    testWidgets('14. malformed response never implies success', (tester) async {
      questionData = _questionData(ratings: const []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Question option A']);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.value(_textBody('OK'));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text(_quizUncertain), findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));
    });

    testWidgets('15. unknown/message-only response never implies success',
        (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.value(_jsonBody({
            'InsertQuickQuizResponseResult': {
              'ReturnValue': '',
              'ReturnValue2': 'Request received',
            },
          }));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.textContaining('Your feedback was saved'), findsWidgets);
      expect(find.textContaining("we couldn't confirm your quiz answers"),
          findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
    });

    testWidgets('16. malformed nested result value never implies success',
        (tester) async {
      questionData = _questionData(ratings: const []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Question option A']);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.value(_jsonBody({
            'InsertQuickQuizResponseResult': {
              'ReturnValue': {'unexpected': true},
              'ReturnValue2': 'Saved',
            },
          }));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text(_quizUncertain), findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
    });

    testWidgets('17. HTTP 409 on combined ratings is uncertain and stops '
        'answers', (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.value(
            _jsonBody({'message': 'Conflict'}, status: 409),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.text(_ratingUncertain), findsWidgets);
      expect(find.textContaining('rejected your feedback'), findsNothing);

      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
    });

    testWidgets('18. HTTP 408 on questions-only is uncertain and not retried',
        (tester) async {
      questionData = _questionData(ratings: const []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Question option A']);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.value(
            _jsonBody({'message': 'Request Timeout'}, status: 408),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text(_quizUncertain), findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('InsertQuickQuizResponse'), 1);
    });

    testWidgets('19. connection loss never auto-resubmits', (tester) async {
      questionData = _questionData(ratings: const []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Question option A']);

      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text(_quizUncertain), findsWidgets);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));
    });

    testWidgets('20. auth recovery on 401 never replays the mutation',
        (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': _userId,
        'lpu_token': _token,
        'lpu_password': 'SYN-PASSWORD',
        'lpu_deviceId': _deviceId,
      });
      await pumpQuiz(tester);
      await answerDefaults(tester);

      var saveCalls = 0;
      var pvrCalls = 0;
      transport.handler = (options) async {
        final url = options.uri.toString();
        if (url.contains('/SaveQuickQuizResponse')) {
          saveCalls++;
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
          return _jsonBody([]);
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await pumpUntil(
        tester,
        () =>
            saveCalls == 1 &&
            find.textContaining('Your session expired').evaluate().isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(saveCalls, 1);
      expect(pvrCalls, 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(find.textContaining('Your session expired'), findsWidgets);
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(saveCalls, 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
    });

    testWidgets('21. deliberate uncertain resubmission sends exactly one new '
        'request after confirmation', (tester) async {
      questionData = _questionData(questions: []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Rating option A']);

      var saveCalls = 0;
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          saveCalls++;
          if (saveCalls == 1) {
            return Future<ResponseBody>.error(
              _dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(find.text(_ratingUncertain), findsWidgets);

      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.text('Submit anyway'));
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 2);
      expect(find.text('Quiz feedback submitted successfully.'), findsWidgets);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));

      await tester.tap(submitFinder(), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 2);
    });

    testWidgets('22. read-only quiz status check never dispatches mutations',
        (tester) async {
      questionData = _questionData(questions: []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Rating option A']);

      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.error(
            _dioFailure(options, DioExceptionType.receiveTimeout),
          );
        }
        if (options.uri.path.contains('/GetLectureQuizCount')) {
          return Future<ResponseBody>.value(_jsonBody([
            {
              'QuizId': 'QZ1',
              'CourseCode': 'CSE101',
              'LectureType': 'Lecture',
              'LectureDate': '2026-12-21',
              'LectureFromTime': '09:00 AM',
              'NoOfQuestions': '0',
              'RightAnswers': '0',
              'LectureNumber': '1',
              'FacultyLogin': 'SYN-FAC',
              'AlongWithFeedback': '',
            },
          ]));
        }
        if (options.uri.path.contains('/GetQuickQuizCompletedQuizs')) {
          return Future<ResponseBody>.value(_jsonBody([]));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(countOf('SaveQuickQuizResponse'), 1);

      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      await tester.tap(find.text('Check quiz status'));
      await tester.pumpAndSettle();

      expect(countOf('GetLectureQuizCount'), 1);
      expect(countOf('GetQuickQuizCompletedQuizs'), 1);
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(find.textContaining('still appears in your pending quizzes'),
          findsWidgets);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));

      // A later read-only check that shows the quiz as completed locks the
      // completed attempt without dispatching a mutation.
      transport.handler = (options) {
        if (options.uri.path.contains('/GetLectureQuizCount')) {
          return Future<ResponseBody>.value(_jsonBody([]));
        }
        if (options.uri.path.contains('/GetQuickQuizCompletedQuizs')) {
          return Future<ResponseBody>.value(_jsonBody([
            {
              'QuizId': 'QZ1',
              'CourseCode': 'CSE101',
              'LectureType': 'Lecture',
              'LectureDate': '2026-12-21',
              'LectureFromTime': '09:00 AM',
              'NoOfQuestions': '1',
              'RightAnswers': '1',
              'LectureNumber': '1',
              'FacultyLogin': 'SYN-FAC',
              'AlongWithFeedback': '',
            },
          ]));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await pumpDialogOpen(tester);
      await tester.tap(find.text('Check quiz status'));
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(find.text('This quiz is marked as completed.'), findsWidgets);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);
    });

    testWidgets('23. raw/sensitive server text is never rendered', (tester) async {
      questionData = _questionData(questions: []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Rating option A']);

      const sensitive =
          'OTP 654321 token=SYN-TOKEN RegNo 12345678 phone 9876543210 '
          '<DocumentElement>DioException stackTrace';
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.value(_jsonBody({
            'SaveQuickQuizResponseResult': {
              'ReturnValue': 'false',
              'ReturnValue2': sensitive,
            },
          }));
        }
        return baseHandler(options);
      };

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('rejected your feedback submission'),
          findsWidgets);
      expect(find.textContaining('OTP 654321'), findsNothing);
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('12345678'), findsNothing);
      expect(find.textContaining('9876543210'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('stackTrace'), findsNothing);
      expect(find.textContaining('<DocumentElement>'), findsNothing);

      // A successful response that carries sensitive text in ReturnValue2
      // still shows only the local success message.
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return Future<ResponseBody>.value(_jsonBody({
            'SaveQuickQuizResponseResult': {
              'ReturnValue': '1',
              'ReturnValue2': sensitive,
            },
          }));
        }
        return baseHandler(options);
      };
      await tapSubmit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Quiz feedback submitted successfully.'), findsWidgets);
      expect(find.textContaining('OTP 654321'), findsNothing);
      expect(find.textContaining('SYN-TOKEN'), findsNothing);
      expect(find.textContaining('<DocumentElement>'), findsNothing);
    });
  });

  group('D. lifecycle, rebuild, timer and completion', () {
    testWidgets('24. disposal during pending submission is lifecycle-safe',
        (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await ensureSubmitVisible(tester);
      await tester.tap(submitFinder());
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Center(child: Text('gone')))),
      );
      await tester.pump();
      gate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
    });

    testWidgets('25. navigating away during pending submission is safe',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute(
                    builder: (_) => QuizDetailScreen(
                      quiz: _quiz(),
                      subject: _subject,
                    ),
                  ),
                ),
                child: const Text('Open quiz'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open quiz'));
      await tester.pumpAndSettle();
      await answerDefaults(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await ensureSubmitVisible(tester);
      await tester.tap(submitFinder());
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      Navigator.of(tester.element(find.byType(QuizDetailScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Open quiz'), findsOneWidget);

      gate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 0);
    });

    testWidgets('26. rebuild while pending does not duplicate or reset',
        (tester) async {
      await pumpQuiz(tester);
      await answerDefaults(tester);

      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/SaveQuickQuizResponse')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await ensureSubmitVisible(tester);
      await tester.tap(submitFinder());
      await pumpUntil(tester, () => countOf('SaveQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      await tester.pumpWidget(
        MaterialApp(home: QuizDetailScreen(quiz: _quiz(), subject: _subject)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);

      gate.complete(_jsonBody({
        'SaveQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pumpAndSettle();

      expect(countOf('SaveQuickQuizResponse'), 1);
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
    });

    testWidgets('27. timer countdown freezes on selection and timeRemaining '
        'is sent per question', (tester) async {
      questionData = _questionData(
        ratings: const [],
        questions: [
          {
            'QuestionId': 'Q1',
            'QuestionText': 'Timed question one',
            'TimeAllowedInSeconds': 5,
            'options': [
              {'Id': 'Q1O1', 'OptionText': 'Timed one A'},
            ],
          },
          {
            'QuestionId': 'Q2',
            'QuestionText': 'Timed question two',
            'TimeAllowedInSeconds': 5,
            'options': [
              {'Id': 'Q2O1', 'OptionText': 'Timed two A'},
            ],
          },
        ],
      );
      final gate = Completer<ResponseBody>();
      transport.handler = (options) {
        if (options.uri.path.contains('/InsertQuickQuizResponse')) {
          return gate.future;
        }
        return baseHandler(options);
      };

      await pumpQuiz(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.text('00:05'), findsNWidgets(2));

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:04'), findsOneWidget);
      expect(find.text('00:05'), findsOneWidget);

      // Selecting Q1 freezes its countdown and lets the timer continue on Q2.
      await tester.ensureVisible(find.text('Timed one A'));
      await tester.pump();
      await tester.tap(find.text('Timed one A'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:04'), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:04'), findsOneWidget);
      expect(find.text('00:03'), findsOneWidget);

      await tester.ensureVisible(find.text('Timed two A'));
      await tester.pump();
      await tester.tap(find.text('Timed two A'));
      await tester.pump();
      await ensureSubmitVisible(tester);
      await tester.tap(submitFinder());
      await pumpUntil(tester, () => countOf('InsertQuickQuizResponse') == 1);
      await tester.pump(const Duration(milliseconds: 20));

      final xml = requestsOf('InsertQuickQuizResponse').single.xml;
      expect(xml, contains('</QuizResponseTable><QuizResponseTable>')); // 2 rows
      expect(xml, contains('<QuestionId>Q1</QuestionId><OptionId>Q1O1</OptionId><TimeRemaining>4</TimeRemaining>'));
      expect(xml, contains('<QuestionId>Q2</QuestionId><OptionId>Q2O1</OptionId><TimeRemaining>3</TimeRemaining>'));

      gate.complete(_jsonBody({
        'InsertQuickQuizResponseResult': {
          'ReturnValue': '1',
          'ReturnValue2': 'Saved',
        },
      }));
      await tester.pumpAndSettle();
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNull);

      // Timer is stopped after confirmed completion.
      await tester.pump(const Duration(seconds: 2));
      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
    });

    testWidgets('28. pre-dispatch credential failure releases guard and '
        'allows safe deliberate retry', (tester) async {
      questionData = _questionData(ratings: const []);
      await pumpQuiz(tester);
      await answerDefaults(tester, labels: const ['Question option A']);

      // Remove the stored session so the request fails before dispatch.
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': _userId,
        'lpu_deviceId': _deviceId,
      });

      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 0);
      expect(
        find.text(
          'Could not submit your quiz answers. Please check your connection '
          'and try again.',
        ),
        findsWidgets,
      );
      expect(find.text('Quiz submitted successfully.'), findsNothing);
      expect(find.text('Previous submission unconfirmed'), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(1));
      expect(tester.widget<ElevatedButton>(submitFinder()).onPressed, isNotNull);

      // Restore the synthetic session; a deliberate retry is not blocked by
      // a duplicate-risk dialog because nothing was dispatched.
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': _userId,
        'lpu_token': _token,
        'lpu_deviceId': _deviceId,
      });
      await tapSubmit(tester);
      await tester.pumpAndSettle();

      expect(countOf('InsertQuickQuizResponse'), 1);
      expect(find.text('Quiz submitted successfully.'), findsWidgets);
    });
  });
}
