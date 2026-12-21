import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/engagement/engagement_submission.dart';
import 'package:lpu_touch/screens/feedback_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';
import 'package:lpu_touch/utils/feature_eligibility.dart';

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

Map<String, dynamic> _bodyMap(Object? raw) {
  if (raw is String) return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return <String, dynamic>{};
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

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 220,
}) async {
  for (var i = 0; i < maxPumps && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> _pumpDialogOpen(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(finder);
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;

  late Map<String, dynamic> studentData;
  late Map<String, dynamic> glData;
  late List<Map<String, dynamic>> categories;
  late Map<String, Future<ResponseBody> Function()> categoryQuestionHandlers;
  late List<Map<String, dynamic>> tdClues;
  late List<Map<String, dynamic>> sdcCourses;
  late List<Map<String, dynamic>> sdcQuestions;
  late List<Map<String, dynamic>> refList;
  late List<Map<String, dynamic>> refDetails;
  late Future<ResponseBody> Function(RequestOptions options) submitHandler;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase5_feedback_');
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
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;

    studentData = {'Questions': <dynamic>[], 'Schedule': <dynamic>[]};
    glData = {
      'guestLectures': <dynamic>[],
      'feedbackQuestions': <dynamic>[],
    };
    categories = [];
    categoryQuestionHandlers = {};
    tdClues = [];
    sdcCourses = [];
    sdcQuestions = [];
    refList = [];
    refDetails = [];
    submitHandler =
        (_) async => _jsonBody({'status': true, 'message': 'Saved'});

    transport = _FakeTransport();
    transport.handler = (options) async {
      final path = options.uri.path;
      if (options.method == 'POST') return submitHandler(options);
      if (path.contains('GetStudentFeedbackData')) {
        return _jsonBody(studentData);
      }
      if (path.contains('SelectfeedbackCategory')) {
        return _jsonBody({'item1': categories});
      }
      if (path.contains('SelectFeedbackQuestions')) {
        final id = Uri.decodeComponent(
          path.substring(path.indexOf('SelectFeedbackQuestions/') +
              'SelectFeedbackQuestions/'.length),
        );
        final handler = categoryQuestionHandlers[id];
        if (handler != null) return handler();
        return _jsonBody({'item1': <dynamic>[]});
      }
      if (path.contains('GetGLFeedbackQues')) return _jsonBody(glData);
      if (path.contains('ListQuestions')) return _jsonBody(<dynamic>[]);
      if (path.contains('GetQuestionCluesByReg')) {
        return _jsonBody({'item1': tdClues});
      }
      if (path.contains('GetSDCCourses'))
        return _jsonBody({'item1': sdcCourses});
      if (path.contains('GetStudentRefDsr')) {
        return _jsonBody({'item1': refList});
      }
      if (path.contains('GetStudentrefDetailsDsr')) {
        return _jsonBody({'item1': refDetails});
      }
      if (path.endsWith('/api/Student/GetQuestion')) {
        return _jsonBody({'item1': sdcQuestions});
      }
      return _jsonBody(<dynamic>[]);
    };
    AuthService().rawDio.httpClientAdapter = transport;
  });

  Future<void> pumpFeedback(
    WidgetTester tester, {
    FeatureRole role = FeatureRole.student,
    Size size = const Size(900, 3000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(MaterialApp(
      home: FeedbackScreen(role: role),
    ));
    await tester.pump();
    await _pumpUntil(
      tester,
      () =>
          find.text('Feedback').evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  group('Student feedback safety', () {
    testWidgets(
        'payload is snapshotted, duplicate taps blocked, uncertain state preserved and confirmed success clears',
        (tester) async {
      studentData = {
        'Questions': [
          {'Id': 'Q1', 'Question': 'Likely question A', 'Type': 'Theory'},
          {'Id': 'Q2', 'Question': 'Likely question B', 'Type': 'Theory'},
        ],
        'Schedule': [
          {
            'Id': 'S1',
            'CourseCode': 'CSE101',
            'FacultyLogin': 'FAC1',
            'date': '2026-12-21',
            'AttendanceType': 'Theory',
          }
        ],
      };
      final pending = Completer<ResponseBody>();
      var studentCalls = 0;
      submitHandler = (options) {
        if (options.uri.path.contains('SaveStudentFeedback')) {
          studentCalls++;
          if (studentCalls == 1) return pending.future;
          return Future.value(_jsonBody({'ReturnValue': '4'}));
        }
        return Future.value(_jsonBody({'status': true, 'message': 'Saved'}));
      };

      await pumpFeedback(tester);
      expect(find.text('Student Feedback'), findsOneWidget);

      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).first);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.textContaining('CSE101 - FAC1').last);
      await _pumpDialogOpen(tester);
      await _pumpUntil(
        tester,
        () => find.text('1. Likely question A').evaluate().isNotEmpty,
      );
      await tester.tap(find.byType(ChoiceChip).at(4)); // Q1 rating 5
      await tester.tap(find.byType(ChoiceChip).at(8)); // Q2 rating 4
      await tester.enterText(
          find.widgetWithText(TextField, 'Remarks (optional)'),
          'Synthetic remarks');
      await tester.pump();

      await tester.ensureVisible(find.text('Submit Feedback'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Submit Feedback'));
      await tester.tap(find.text('Submit Feedback'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveStudentFeedback') == 1,
      );
      expect(transport.countOf('SaveStudentFeedback'), 1);

      final firstBody = transport
          .requestsOf('SaveStudentFeedback')
          .single
          .decodedBody as Map<String, dynamic>;
      expect(firstBody['ScheduleId'], 'S1');
      expect(firstBody['QId1'], 'Q1');
      expect(firstBody['Rating1'], '5');
      expect(firstBody['QId2'], 'Q2');
      expect(firstBody['Rating2'], '4');
      expect(firstBody['QId3'], '');
      expect(firstBody['Rating3'], '');
      expect(firstBody['Remarks'], 'Synthetic remarks');
      expect(firstBody['RegNo'], _userId);
      expect(firstBody['AccessToken'], _token);
      expect(firstBody['DeviceId'], _deviceId);

      // Message-only response is uncertain, not success.
      pending.complete(_jsonBody({'message': 'Saved successfully'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kStudentFeedbackUncertainMessage).evaluate().isNotEmpty,
      );
      final selectedAfterUncertain = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((c) => c.selected)
          .length;
      expect(selectedAfterUncertain, 2);
      expect(find.text('Synthetic remarks'), findsOneWidget);

      // Retry requires deliberate confirmation; cancel changes nothing.
      await _tapVisible(tester, find.text('Submit Feedback'));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pump();
      await _pumpDialogOpen(tester);
      expect(transport.countOf('SaveStudentFeedback'), 1);
      expect(find.text('Synthetic remarks'), findsOneWidget);

      await _tapVisible(tester, find.text('Submit Feedback'));
      await _pumpDialogOpen(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveStudentFeedback') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text(kStudentFeedbackSuccessMessage).evaluate().isNotEmpty,
      );

      final requests = transport.requestsOf('SaveStudentFeedback');
      expect(requests, hasLength(2));
      expect(requests[1].decodedBody, firstBody);
      final selectedAfterSuccess = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((c) => c.selected)
          .length;
      expect(selectedAfterSuccess, 0);
      expect(find.text('Synthetic remarks'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('GL feedback safety', () {
    testWidgets(
        'uncertain response preserves answers; confirmed retry sends exact payload and success clears',
        (tester) async {
      studentData = {
        'Questions': [
          {'Id': 'Q1', 'Question': 'Likely question A', 'Type': 'Theory'},
        ],
        'Schedule': [
          {
            'Id': 'S1',
            'CourseCode': 'CSE101',
            'FacultyLogin': 'FAC1',
            'date': '2026-12-21',
            'AttendanceType': 'Theory',
          }
        ],
      };
      glData = {
        'guestLectures': [
          {'id': 'GL1', 'glName': 'Synthetic Lecture', 'description': 'desc'}
        ],
        'feedbackQuestions': [
          {
            'pid': 'P1',
            'qno': '1',
            'controlType': 'radio',
            'question': 'How was the lecture?',
          }
        ],
      };
      final pending = Completer<ResponseBody>();
      var glCalls = 0;
      submitHandler = (options) {
        if (options.uri.path.contains('SaveGLFeedbackResponse')) {
          glCalls++;
          if (glCalls == 1) return pending.future;
          return Future.value(
              _jsonBody({'status': true, 'message': 'GL saved'}));
        }
        return Future.value(_jsonBody({'status': true, 'message': 'Saved'}));
      };

      await pumpFeedback(tester);
      // Prepare the student form too so we can assert form-state isolation.
      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).first);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.textContaining('CSE101 - FAC1').last);
      await _pumpDialogOpen(tester);
      await _pumpUntil(
        tester,
        () => find.text('1. Likely question A').evaluate().isNotEmpty,
      );
      await tester.tap(find.byType(ChoiceChip).first);
      await tester.pump();

      // Choose guest lecture and answer.
      final dropdowns = find.byType(DropdownButtonFormField<String>);
      await _tapVisible(tester, dropdowns.last);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.text('Synthetic Lecture').last);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Agree'));
      await tester.pump();

      // Submit GL with a pending request.
      await tester.ensureVisible(find.text('Submit GL Feedback'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Submit GL Feedback'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveGLFeedbackResponse') == 1,
      );
      final studentSubmit = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Submit Feedback'));
      // Student form remains enabled while GL is in flight.
      expect(studentSubmit.onPressed, isNotNull);

      pending.complete(_jsonBody({'message': 'Saved successfully'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kGlFeedbackUncertainMessage).evaluate().isNotEmpty,
      );
      // GL selection is preserved after uncertainty.
      final glSelected = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((c) => c.label is Text && (c.label as Text).data == 'Agree')
          .single
          .selected;
      expect(glSelected, isTrue);
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.label is Text && (c.label as Text).data == '1')
            .single
            .selected,
        isTrue,
      );

      await _tapVisible(tester, find.text('Submit GL Feedback'));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveGLFeedbackResponse') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text('GL saved').evaluate().isNotEmpty,
      );

      final requests = transport.requestsOf('SaveGLFeedbackResponse');
      expect(requests, hasLength(2));
      expect(requests.last.decodedBody, {
        'masterId': 'GL1',
        'glFeedbackResponses': [
          {'qId': 'P1', 'response': 'Agree'}
        ],
      });
      // Only GL state cleared; student selection remains.
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.label is Text && (c.label as Text).data == 'Agree')
            .single
            .selected,
        isFalse,
      );
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.label is Text && (c.label as Text).data == '1')
            .single
            .selected,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('ODL feedback safety', () {
    testWidgets('hidden for regular students and no undocumented LT submit UI',
        (tester) async {
      categories = [
        {'Id': 'CAT-A', 'Description': 'Category A'}
      ];
      await pumpFeedback(tester);
      expect(find.text('Feedback Categories'), findsNothing);
      expect(find.text('Category A'), findsNothing);
      expect(transport.countOf('SelectfeedbackCategory'), 0);
      // LT questions are displayed read-only without any submit control.
      expect(find.text('Submit LT Feedback'), findsNothing);
      expect(find.text('Submit Feedback'), findsNothing);
    });

    testWidgets(
        'stale category response discarded; uncertain ODL preserves answers and confirmed success clears only ODL',
        (tester) async {
      categories = [
        {'Id': 'CAT-A', 'Description': 'Category A'},
        {'Id': 'CAT-B', 'Description': 'Category B'},
      ];
      final catAPending = Completer<ResponseBody>();
      categoryQuestionHandlers = {
        'CAT-A': () => catAPending.future,
        'CAT-B': () async => _jsonBody({
              'item1': [
                {'id': '12', 'description': 'Question B'}
              ]
            }),
      };
      final pending = Completer<ResponseBody>();
      var odlCalls = 0;
      submitHandler = (options) {
        if (options.uri.path.contains('AddOdlFeedbackResponse')) {
          odlCalls++;
          if (odlCalls == 1) return pending.future;
          return Future.value(
              _jsonBody({'status': true, 'message': 'ODL saved'}));
        }
        return Future.value(_jsonBody({'status': true, 'message': 'Saved'}));
      };

      await pumpFeedback(tester, role: FeatureRole.odl);
      expect(find.text('Feedback Categories'), findsOneWidget);
      expect(find.text('Category A'), findsOneWidget);

      // Select CAT-A (pending), then CAT-B before A resolves.
      await _tapVisible(tester, find.text('Category A'));
      await tester.pump(const Duration(milliseconds: 50));
      await _tapVisible(tester, find.text('Category B'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Question B').evaluate().isNotEmpty,
      );
      catAPending.complete(_jsonBody({
        'item1': [
          {'id': '11', 'description': 'Question A'}
        ]
      }));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Question B'), findsOneWidget);
      expect(find.text('Question A'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, '5')); // rating 5
      await tester.pump();
      await _tapVisible(tester, find.text('Submit ODL Feedback'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('AddOdlFeedbackResponse') == 1,
      );
      pending.complete(_jsonBody({'message': 'Saved'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kOdlUncertainMessage).evaluate().isNotEmpty,
      );
      expect(
        find.widgetWithText(ChoiceChip, '5').evaluate().isNotEmpty &&
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5'))
                .selected,
        isTrue,
      );

      await _tapVisible(tester, find.text('Submit ODL Feedback'));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('AddOdlFeedbackResponse') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text('ODL saved').evaluate().isNotEmpty,
      );
      final requests = transport.requestsOf('AddOdlFeedbackResponse');
      expect(requests, hasLength(2));
      final body = requests.last.decodedBody as Map<String, dynamic>;
      final detail = (body['odlFeedbackResponsesDetail'] as List).single as Map;
      expect(detail['questionId'], 12);
      expect(detail['questionId'], isA<int>());
      expect(detail['response'], '5');
      expect(detail['remarks'], '');
      expect(detail['deviceType'], isA<String>());
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5'))
            .selected,
        isFalse,
      );
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('SDC, reference and TD safety', () {
    testWidgets(
        'SDC preserves special QIds and XML casing; uncertainty preserves inputs and success clears',
        (tester) async {
      sdcCourses = [
        {'courseCode': 'SYN101', 'courseName': 'SYN101: Synthetic Course'}
      ];
      sdcQuestions = [
        {'pid': '1305', 'description': 'Overall outcome'},
        {'pid': '100000', 'description': 'Comments'},
        {'pid': '42', 'description': 'Rate teaching'},
      ];
      final pending = Completer<ResponseBody>();
      var sdcCalls = 0;
      submitHandler = (options) {
        if (options.uri.path.contains('SaveSDCFeedBack')) {
          sdcCalls++;
          if (sdcCalls == 1) return pending.future;
          return Future.value(
              _jsonBody({'status': true, 'message': 'SDC saved'}));
        }
        return Future.value(_jsonBody({'status': true, 'message': 'Saved'}));
      };

      await pumpFeedback(tester);
      expect(find.text('SDC / Skill Feedback'), findsOneWidget);
      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).first);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.text('SYN101: Synthetic Course').last);
      await _pumpDialogOpen(tester);
      await tester.pump();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Strongly Agree'));
      await tester.tap(find.widgetWithText(ChoiceChip, '4'));
      await tester.enterText(
          find.widgetWithText(TextField, 'Your feedback'), 'Synthetic comment');
      await tester.pump();

      final today = DateTime.now();
      final dateStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      await _tapVisible(tester, find.text('Submit SDC Feedback'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveSDCFeedBack') == 1,
      );
      pending.complete(_jsonBody({'message': 'Saved successfully'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kSdcUncertainMessage).evaluate().isNotEmpty,
      );
      expect(find.text('Synthetic comment'), findsOneWidget);
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.selected)
            .length,
        2,
      );

      await _tapVisible(tester, find.text('Submit SDC Feedback'));
      await _pumpDialogOpen(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveSDCFeedBack') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text('SDC saved').evaluate().isNotEmpty,
      );
      final requests = transport.requestsOf('SaveSDCFeedBack');
      expect(requests, hasLength(2));
      expect(requests.last.decodedBody, {
        'CourseCode': 'SYN101',
        'ClassDate': dateStr,
        'XmlData': [
          {'QId': '1305', 'Response': 'Strongly Agree'},
          {'QId': '100000', 'Response': 'Synthetic comment'},
          {'QId': '42', 'Response': '4'},
        ],
      });
      expect(find.text('Synthetic comment'), findsNothing);
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.selected)
            .length,
        0,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
        'reference feedback preserves payload casing, uncertainty preserves inputs and success clears',
        (tester) async {
      refList = [
        {'refNo': 'REF1', 'concernDept': 'Synthetic Dept'}
      ];
      refDetails = [
        {'refNo': 'REF1', 'completion': 'Pending'}
      ];
      final pending = Completer<ResponseBody>();
      var refCalls = 0;
      submitHandler = (options) {
        if (options.uri.path.contains('UpdateFileRefdetailsDsr')) {
          refCalls++;
          if (refCalls == 1) return pending.future;
          return Future.value(
              _jsonBody({'status': true, 'message': 'Ref saved'}));
        }
        return Future.value(_jsonBody({'status': true, 'message': 'Saved'}));
      };

      await pumpFeedback(tester);
      expect(find.text('Feedback by Reference'), findsOneWidget);
      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).first);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.textContaining('REF1').last);
      await _pumpDialogOpen(tester);
      await tester.pump();
      await tester.tap(find.widgetWithText(ChoiceChip, '4★'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Yes'));
      await tester.enterText(find.widgetWithText(TextField, 'Your feedback'),
          'Synthetic ref remarks');
      await tester.pump();

      await _tapVisible(tester, find.text('Submit Reference Feedback'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('UpdateFileRefdetailsDsr') == 1,
      );
      pending.complete(_jsonBody({'message': 'Saved successfully'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kRefUncertainMessage).evaluate().isNotEmpty,
      );
      expect(find.text('Synthetic ref remarks'), findsOneWidget);
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.selected)
            .length,
        2,
      );

      await _tapVisible(tester, find.text('Submit Reference Feedback'));
      await _pumpDialogOpen(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('UpdateFileRefdetailsDsr') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text('Ref saved').evaluate().isNotEmpty,
      );
      final requests = transport.requestsOf('UpdateFileRefdetailsDsr');
      expect(requests, hasLength(2));
      expect(requests.last.decodedBody, {
        'rating': '4',
        'help': 'Yes',
        'studentRemarks': 'Synthetic ref remarks',
        'refNo': 'REF1',
      });
      expect(find.text('Synthetic ref remarks'), findsNothing);
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .where((c) => c.selected)
            .length,
        0,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
        'TD clue submissions are per-clue guarded, preserve answers on uncertainty and clear only on success',
        (tester) async {
      tdClues = [
        {'clueID': 'TD1', 'clue': 'Synthetic clue one', 'courseCode': 'CSE101'},
        {'clueID': 'TD2', 'clue': 'Synthetic clue two', 'courseCode': 'CSE101'},
      ];
      final td1Pending = Completer<ResponseBody>();
      var td1Calls = 0;
      submitHandler = (options) {
        if (options.uri.path.contains('SaveTdresult')) {
          final body = _bodyMap(options.data);
          if (body['clueID'] == 'TD1') {
            td1Calls++;
            if (td1Calls == 1) return td1Pending.future;
            return Future.value(
                _jsonBody({'status': true, 'message': 'TD1 saved'}));
          }
          return Future.value(
              _jsonBody({'status': true, 'message': 'TD2 saved'}));
        }
        return Future.value(_jsonBody({'status': true, 'message': 'Saved'}));
      };

      await pumpFeedback(tester);
      expect(find.text('TD Clues'), findsOneWidget);
      final answerFields = find.widgetWithText(TextField, 'Answer');
      expect(answerFields, findsNWidgets(2));
      await tester.enterText(answerFields.at(0), 'Synthetic clue answer');
      await tester.enterText(answerFields.at(1), 'Second clue answer');
      await tester.pump();

      // Duplicate taps on TD1 dispatch once; TD2 remains usable meanwhile.
      final submitButtons = find.byType(ElevatedButton);
      expect(submitButtons, findsNWidgets(2));
      await tester.ensureVisible(submitButtons.at(0));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byType(ElevatedButton).at(0));
      await tester.tap(find.byType(ElevatedButton).at(0));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveTdresult') == 1,
      );
      final td1Button =
          tester.widget<ElevatedButton>(find.byType(ElevatedButton).at(0));
      expect(td1Button.onPressed, isNull);
      final td2Button =
          tester.widget<ElevatedButton>(find.byType(ElevatedButton).at(1));
      expect(td2Button.onPressed, isNotNull);

      await _tapVisible(tester, find.byType(ElevatedButton).at(1));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveTdresult') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text('TD2 saved').evaluate().isNotEmpty,
      );
      // TD2 cleared; TD1's in-flight draft remains.
      expect(find.text('Synthetic clue answer'), findsOneWidget);
      expect(find.text('Second clue answer'), findsNothing);

      td1Pending.complete(_jsonBody({'message': 'Saved'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kTdUncertainMessage).evaluate().isNotEmpty,
      );
      expect(find.text('Synthetic clue answer'), findsOneWidget);

      await _tapVisible(tester, find.byType(ElevatedButton).at(0));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('SaveTdresult') == 3,
      );
      await _pumpUntil(
        tester,
        () => find.text('TD1 saved').evaluate().isNotEmpty,
      );
      final tdRequests = transport.requestsOf('SaveTdresult');
      expect(tdRequests, hasLength(3));
      expect(tdRequests[0].decodedBody, {
        'clueID': 'TD1',
        'answer': 'Synthetic clue answer',
      });
      expect(tdRequests[2].decodedBody, {
        'clueID': 'TD1',
        'answer': 'Synthetic clue answer',
      });
      expect(find.text('Synthetic clue answer'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
