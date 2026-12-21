import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/engagement/engagement_submission.dart';
import 'package:lpu_touch/core/submission/engagement/timed_assessment.dart';
import 'package:lpu_touch/core/submission/submission_outcome.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';
import 'package:lpu_touch/services/engagement_service.dart';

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

String _kind(SubmissionOutcome outcome) => outcome.kind.name;

void main() {
  group('engagement response helpers', () {
    test('parseExplicitFlag preserves missing and malformed values', () {
      expect(parseExplicitFlag(true), isTrue);
      expect(parseExplicitFlag('true'), isTrue);
      expect(parseExplicitFlag('YES'), isTrue);
      expect(parseExplicitFlag(1), isTrue);
      expect(parseExplicitFlag(false), isFalse);
      expect(parseExplicitFlag('false'), isFalse);
      expect(parseExplicitFlag('No'), isFalse);
      expect(parseExplicitFlag(0), isFalse);
      expect(parseExplicitFlag(null), isNull);
      expect(parseExplicitFlag(''), isNull);
      expect(parseExplicitFlag('arbitrary'), isNull);
      expect(parseExplicitFlag(2), isNull);
      expect(parseExplicitFlag(<String, dynamic>{}), isNull);
    });

    test('parseStrictInt does not collapse missing or malformed to zero', () {
      expect(parseStrictInt(0), 0);
      expect(parseStrictInt(3), 3);
      expect(parseStrictInt('12'), 12);
      expect(parseStrictInt('-1'), -1);
      expect(parseStrictInt(2.0), 2);
      expect(parseStrictInt(2.5), isNull);
      expect(parseStrictInt(null), isNull);
      expect(parseStrictInt(''), isNull);
      expect(parseStrictInt('abc'), isNull);
      expect(parseStrictInt(true), isNull);
    });

    test('BackToBasics attempt classification requires explicit isSubmitted',
        () {
      SubmissionOutcome classify(
        dynamic raw, {
        bool rejection = false,
      }) =>
          classifyBasicsAttemptResponse(
            raw,
            successMessage: 'SUCCESS',
            rejectionMessage: 'REJECTED',
            uncertainMessage: 'UNCERTAIN',
          );

      expect(
        _kind(classify({
          'item1': [
            {'returnMessage': 'Saved successfully', 'isSubmitted': true}
          ],
        })),
        'confirmedSuccess',
      );
      expect(
        _kind(classify({
          'item1': [
            {'returnMessage': 'Invalid answer', 'isSubmitted': 'false'}
          ],
        })),
        'confirmedRejection',
      );
      expect(
        _kind(classify({
          'item1': [
            {'returnMessage': 'Submitted successfully'}
          ],
        })),
        'uncertain',
      );
      expect(
        _kind(classify({
          'item1': [
            {'isSubmitted': 'not-a-flag', 'returnMessage': 'ok'}
          ],
        })),
        'uncertain',
      );
      expect(_kind(classify({'item1': <dynamic>[]})), 'uncertain');
      expect(_kind(classify('Saved successfully')), 'uncertain');
      expect(_kind(classify(null)), 'uncertain');
      final parsed = parseBasicsAttemptPayload({
        'item1': [
          {'returnMessage': 'Synthetic message'}
        ],
      });
      expect(parsed.submitted, isNull);
      expect(parsed.message, 'Synthetic message');
    });

    test('numeric success classification preserves >0 contract and null', () {
      SubmissionOutcome classify(dynamic raw, int? value) =>
          classifyNumericSuccessResponse(
            raw,
            numericValue: value,
            successMessage: 'SAVED',
            rejectionFallback: 'REJECTED',
            uncertainMessage: 'UNCERTAIN',
          );

      expect(_kind(classify({'ReturnValue': 1}, 1)), 'confirmedSuccess');
      expect(_kind(classify({'ReturnValue': -2}, -2)), 'confirmedRejection');
      expect(_kind(classify({'ReturnValue': 0}, 0)), 'confirmedRejection');
      expect(
        _kind(classify({'message': 'Saved successfully'}, null)),
        'uncertain',
      );
      expect(
        _kind(classify({'ReturnValue': 'success'}, null)),
        'uncertain',
      );
      expect(
        _kind(classify({'ReturnValue': 'abc'}, null)),
        'uncertain',
      );
      expect(
        _kind(classify({'error': 'Validation failed'}, null)),
        'confirmedRejection',
      );
      expect(_kind(classify(<String, dynamic>{}, null)), 'uncertain');
    });

    test('generic engagement classifier never promotes message-only to success',
        () {
      SubmissionOutcome classify(dynamic raw) => classifyEngagementResponse(
            raw,
            successMessage: 'SUCCESS',
            rejectionFallback: 'REJECTED',
            uncertainMessage: 'UNCERTAIN',
          );

      expect(_kind(classify({'status': true, 'message': 'ok'})),
          'confirmedSuccess');
      expect(_kind(classify({'status': false, 'message': 'no'})),
          'confirmedRejection');
      expect(_kind(classify({'message': 'Saved successfully'})), 'uncertain');
      expect(_kind(classify({'message': 'Submitted'})), 'uncertain');
      expect(_kind(classify('Saved successfully')), 'uncertain');
      expect(_kind(classify(<dynamic>[])), 'uncertain');
      expect(
        _kind(classify({
          'item1': [
            {'status': true}
          ]
        })),
        'confirmedSuccess',
      );
    });

    test('key validation classification stays conservative', () {
      SubmissionOutcome classify(dynamic raw) => classifyBasicsTestKeyResponse(
            raw,
            successMessage: 'VALID',
            rejectionFallback: 'INVALID',
            uncertainMessage: 'UNCERTAIN',
          );

      expect(_kind(classify({'isValid': true})), 'confirmedSuccess');
      expect(_kind(classify({'canStart': '1'})), 'confirmedSuccess');
      expect(_kind(classify({'isValid': false})), 'confirmedRejection');
      expect(_kind(classify({'ReturnValue': 0})), 'confirmedRejection');
      expect(_kind(classify({'status': false})), 'confirmedRejection');
      expect(_kind(classify({'ReturnValue': 'abc'})), 'uncertain');
      expect(_kind(classify({'message': 'valid'})), 'uncertain');
      expect(_kind(classify(<String, dynamic>{})), 'uncertain');
    });
  });

  group('deadline-based timed assessment', () {
    test('uses fixed deadline, ceiling seconds and non-negative remaining', () {
      var now = DateTime.utc(2026, 12, 21, 10, 0, 0);
      final deadline = TimedAssessmentDeadline(
        duration: const Duration(seconds: 90),
        now: () => now,
      );

      expect(deadline.remainingSeconds, 90);
      expect(deadline.clock, '01:30');
      expect(deadline.isExpired, isFalse);

      // One microsecond elapsed still displays the ceiling second.
      now = now.add(const Duration(microseconds: 1));
      expect(deadline.remainingSeconds, 90);

      // 30.5 seconds elapsed leaves 59.5 seconds -> ceiling 60.
      now = DateTime.utc(2026, 12, 21, 10, 0, 30, 500);
      expect(deadline.remainingSeconds, 60);
      expect(deadline.clock, '01:00');

      // Delayed callbacks/large jumps cannot add extra time.
      now = DateTime.utc(2026, 12, 21, 10, 1, 30);
      expect(deadline.remainingSeconds, 0);
      expect(deadline.clock, '00:00');
      expect(deadline.isExpired, isTrue);

      now = DateTime.utc(2026, 12, 21, 10, 5, 0);
      expect(deadline.remainingSeconds, 0);
      expect(deadline.snapshot().expired, isTrue);

      // Moving the wall clock backwards cannot grant more than the official
      // duration.
      now = DateTime.utc(2026, 12, 21, 9, 0, 0);
      expect(deadline.remainingSeconds, 90);
    });

    test('zero/negative duration expires immediately and snapshot formats', () {
      final zero = TimedAssessmentDeadline(
        duration: Duration.zero,
        now: () => DateTime.utc(2026),
      );
      expect(zero.isExpired, isTrue);
      expect(zero.clock, '00:00');

      final negative = TimedAssessmentDeadline(
        duration: const Duration(seconds: -5),
        now: () => DateTime.utc(2026),
      );
      expect(negative.isExpired, isTrue);
      expect(const TimedAssessmentSnapshot(65).clock, '01:05');
      expect(const TimedAssessmentSnapshot(65).expired, isFalse);
    });
  });

  group('EngagementService endpoint contracts', () {
    late Directory tempDir;
    late _FakeTransport transport;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('lpu_phase5_service_');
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
      transport = _FakeTransport();
      AuthService().rawDio.httpClientAdapter = transport;
    });

    test('RMS create/rating payloads and response semantics', () async {
      transport.handler =
          (options) async => _jsonBody({'status': true, 'message': 'Saved'});
      final service = EngagementService();

      final raw = await service.createRmsRequest(
        messageType: 'Complaint',
        subject: 'Synthetic subject',
        description: 'Synthetic description',
        contactNo: '0000000000',
        categoryId: 'CAT1',
        catSubCatId: 'SUB1',
        block: 'B1',
        roomNo: 'R1',
        priority: 'H',
      );
      expect(raw, isA<Map>());
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single.method, 'POST');
      expect(transport.requests.single.url,
          contains('/api/RMSTouch/RMSMtsInsertMessage'));
      final createBody =
          transport.requests.single.decodedBody as Map<String, dynamic>;
      expect(createBody['messagetype'], 'Complaint');
      expect(createBody['subject'], 'Synthetic subject');
      expect(createBody['description'], 'Synthetic description');
      expect(createBody['contactno'], '0000000000');
      expect(createBody['categoryid'], 'CAT1');
      expect(createBody['catsubcatId'], 'SUB1');
      expect(createBody['block'], 'B1');
      expect(createBody['roomno'], 'R1');
      expect(createBody['priority'], 'H');
      expect(createBody['type'], 'E');
      expect(createBody['status'], 'O');
      expect(createBody['mode'], 'Online');

      transport.requests.clear();
      final legacy = await service.saveRmsFeedback(
        messageId: 'MSG1',
        rating: 2,
        lowReason: 'Other reason',
        remarks: 'Synthetic remarks',
      );
      expect(legacy, 'Saved');
      expect(transport.requests, hasLength(1));
      expect(
          transport.requests.single.url, contains('/api/RMSTouch/SaveRating'));
      final ratingBody =
          transport.requests.single.decodedBody as Map<String, dynamic>;
      expect(ratingBody, {
        'messageId': 'MSG1',
        'rating': '2',
        'lowReason': 'Other reason',
        'remarks': 'Synthetic remarks',
      });

      transport.requests.clear();
      final outcome = await service.saveRmsFeedbackOutcome(
        messageId: 'MSG1',
        rating: 5,
      );
      expect(_kind(outcome), 'confirmedSuccess');
      expect(transport.requests, hasLength(1));
    });

    test('legacy string accessors never invent omitted success messages',
        () async {
      transport.handler = (_) async => _jsonBody(<String, dynamic>{});
      final service = EngagementService();

      expect(
        await service.saveRmsFeedback(messageId: 'M', rating: 5),
        '',
      );
      expect(
        await service.submitGlFeedback(masterId: 'GL1', responses: const []),
        '',
      );
      expect(
        await service.submitTdAnswer(clueId: 'TD1', answer: 'A'),
        '',
      );
      expect(
        await service.submitRefFeedback(
          refNo: 'REF1',
          rating: 4,
          help: 'Yes',
          remarks: 'Synthetic',
        ),
        '',
      );

      final odl = await service.submitOdlFeedback(responses: const []);
      expect(odl.message, '');
      expect(odl.ok, isNull);
      final sdc = await service.submitSdcFeedback(
        courseCode: 'SYN101',
        classDate: '2026-12-21',
        xmlData: const [],
      );
      expect(sdc.message, '');
      expect(sdc.ok, isNull);

      final basics = await service.submitBasicsTest(
        testId: 'T1',
        timeRemaining: '00:59',
        answers: const [],
      );
      expect(basics.message, '');
      expect(basics.submitted, isNull);
      final topic = await service.submitBasicsTopicAttempt(
        topicId: 'TOP1',
        answers: const [],
      );
      expect(topic.message, '');
      expect(topic.submitted, isNull);
    });

    test('GL, odd, TD, ref and SDC payload shapes are preserved', () async {
      transport.handler = (options) async {
        if (options.uri.path.contains('SaveStudentFeedback')) {
          return _jsonBody({'ReturnValue': '4'});
        }
        return _jsonBody({'status': true, 'message': 'OK'});
      };
      final service = EngagementService();

      await service.submitGlFeedbackOutcome(
        masterId: 'GL1',
        responses: const [
          {'qId': 'P1', 'response': 'Agree'},
        ],
      );
      final glBody =
          transport.requests.last.decodedBody as Map<String, dynamic>;
      expect(glBody, {
        'masterId': 'GL1',
        'glFeedbackResponses': [
          {'qId': 'P1', 'response': 'Agree'}
        ],
      });

      transport.requests.clear();
      final studentValue = await service.submitStudentFeedback(
        scheduleId: 'S1',
        qId1: 'Q1',
        rating1: '5',
        qId2: 'Q2',
        rating2: '4',
        qId3: '',
        rating3: '',
        remarks: 'Synthetic',
      );
      expect(studentValue, 4);
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single.url, contains('/SaveStudentFeedback'));
      final studentBody =
          transport.requests.single.decodedBody as Map<String, dynamic>;
      expect(studentBody['ScheduleId'], 'S1');
      expect(studentBody['QId1'], 'Q1');
      expect(studentBody['Rating1'], '5');
      expect(studentBody['QId2'], 'Q2');
      expect(studentBody['Rating2'], '4');
      expect(studentBody['QId3'], '');
      expect(studentBody['Rating3'], '');
      expect(studentBody['Remarks'], 'Synthetic');
      expect(studentBody['RegNo'], _userId);
      expect(studentBody['AccessToken'], _token);
      expect(studentBody['DeviceId'], _deviceId);

      transport.requests.clear();
      final studentMissing = await service.submitStudentFeedback(
        scheduleId: 'S1',
        qId1: 'Q1',
        rating1: '5',
        qId2: '',
        rating2: '',
        qId3: '',
        rating3: '',
      );
      expect(studentMissing, 4);
      final studentOutcome = await service.submitStudentFeedbackOutcome(
        scheduleId: 'S1',
        qId1: 'Q1',
        rating1: '5',
        qId2: '',
        rating2: '',
        qId3: '',
        rating3: '',
      );
      expect(_kind(studentOutcome), 'confirmedSuccess');

      transport.requests.clear();
      await service.submitTdAnswerOutcome(clueId: 'TD1', answer: 'Synthetic');
      expect(
          transport.requests.last.url, contains('/api/Student/SaveTdresult'));
      expect(transport.requests.last.decodedBody, {
        'clueID': 'TD1',
        'answer': 'Synthetic',
      });

      transport.requests.clear();
      final odlOutcome = await service.submitOdlFeedbackOutcome(
        responses: const [
          {
            'questionId': 'Q1',
            'response': '5',
            'remarks': 'note',
            'deviceType': 'android',
          }
        ],
        deviceType: 'android',
      );
      expect(_kind(odlOutcome), 'confirmedSuccess');
      expect(
        transport.requests.last.url,
        contains('/api/Student/AddOdlFeedbackResponse'),
      );
      expect(transport.requests.last.decodedBody, {
        'odlFeedbackResponsesDetail': [
          {
            'questionId': 'Q1',
            'response': '5',
            'remarks': 'note',
            'deviceType': 'android',
          }
        ],
      });

      transport.requests.clear();
      await service.submitRefFeedbackOutcome(
        refNo: 'REF-1',
        rating: 3,
        help: 'No',
        remarks: 'Synthetic remarks',
      );
      expect(transport.requests.last.url,
          contains('/api/Student/UpdateFileRefdetailsDsr'));
      expect(transport.requests.last.decodedBody, {
        'rating': '3',
        'help': 'No',
        'studentRemarks': 'Synthetic remarks',
        'refNo': 'REF-1',
      });

      transport.requests.clear();
      await service.submitSdcFeedbackOutcome(
        courseCode: 'SYN101',
        classDate: '2026-12-21',
        xmlData: const [
          {'QId': '1305', 'Response': 'Agree'},
          {'QId': '100000', 'Response': 'Synthetic feedback'},
        ],
      );
      expect(transport.requests.last.url,
          contains('/api/Student/SaveSDCFeedBack'));
      expect(transport.requests.last.decodedBody, {
        'CourseCode': 'SYN101',
        'ClassDate': '2026-12-21',
        'XmlData': [
          {'QId': '1305', 'Response': 'Agree'},
          {'QId': '100000', 'Response': 'Synthetic feedback'},
        ],
      });
    });

    test('missing/malformed/arbitrary response fields stay uncertain',
        () async {
      final service = EngagementService();
      transport.handler =
          (_) async => _jsonBody({'message': 'Saved successfully'});

      expect(
        _kind(await service.createRmsRequestOutcome(
          messageType: 'Complaint',
          subject: 'S',
          description: 'D',
          contactNo: '0',
          categoryId: 'C',
          catSubCatId: 'SC',
        )),
        'uncertain',
      );
      expect(
        _kind(await service.saveRmsFeedbackOutcome(messageId: 'M', rating: 5)),
        'uncertain',
      );
      expect(
        _kind(await service
            .submitGlFeedbackOutcome(masterId: 'GL1', responses: const [])),
        'uncertain',
      );
      expect(
        _kind(await service.submitTdAnswerOutcome(clueId: 'T', answer: 'A')),
        'uncertain',
      );
      expect(
        _kind(await service.submitOdlFeedbackOutcome(responses: const [])),
        'uncertain',
      );
      expect(
        _kind(await service.submitRefFeedbackOutcome(
            refNo: 'R', rating: 1, help: 'Yes', remarks: 'M')),
        'uncertain',
      );
      expect(
        _kind(await service.submitSdcFeedbackOutcome(
            courseCode: 'C', classDate: '2026-12-21', xmlData: const [])),
        'uncertain',
      );
      expect(
        _kind(await service.submitStudentFeedbackOutcome(
          scheduleId: 'S',
          qId1: 'Q1',
          rating1: '5',
          qId2: '',
          rating2: '',
          qId3: '',
          rating3: '',
        )),
        'uncertain',
      );

      transport.handler = (_) async => _jsonBody({'ReturnValue': 'abc'});
      expect(
        await service.submitStudentFeedback(
          scheduleId: 'S',
          qId1: 'Q1',
          rating1: '5',
          qId2: '',
          rating2: '',
          qId3: '',
          rating3: '',
        ),
        isNull,
      );
      expect(
        _kind(await service.submitStudentFeedbackOutcome(
          scheduleId: 'S',
          qId1: 'Q1',
          rating1: '5',
          qId2: '',
          rating2: '',
          qId3: '',
          rating3: '',
        )),
        'uncertain',
      );

      transport.handler = (_) async => _jsonBody({'ReturnValue': 0});
      expect(
        _kind(await service.submitStudentFeedbackOutcome(
          scheduleId: 'S',
          qId1: 'Q1',
          rating1: '5',
          qId2: '',
          rating2: '',
          qId3: '',
          rating3: '',
        )),
        'confirmedRejection',
      );
    });

    test('BackToBasics test/topic/mark-read/key payloads and classification',
        () async {
      final service = EngagementService();
      transport.handler = (options) async {
        if (options.uri.path.contains('ValidateTestKey')) {
          return _jsonBody({'isValid': true});
        }
        return _jsonBody({
          'item1': [
            {'returnMessage': 'Synthetic result', 'isSubmitted': true}
          ]
        });
      };

      final testOutcome = await service.submitBasicsTestOutcome(
        testId: 'TEST-1',
        timeRemaining: '09:59',
        answers: const [
          {'questionId': 'Q1', 'optionId': 'O1'}
        ],
      );
      expect(_kind(testOutcome), 'confirmedSuccess');
      expect(transport.requests, hasLength(1));
      expect(transport.requests.single.url,
          contains('/api/BackToBasics/BackToBasicsSubmitTestResponse'));
      expect(transport.requests.single.decodedBody, {
        'TestID': 'TEST-1',
        'TimeRemaiing': '09:59',
        'QuestionList': [
          {'questionId': 'Q1', 'optionId': 'O1'}
        ],
      });

      transport.requests.clear();
      final topicOutcome = await service.submitBasicsTopicAttemptOutcome(
        topicId: 'TOP-1',
        answers: const [
          {'QuestionId': 'Q1', 'OptionId': 'O1'}
        ],
      );
      expect(_kind(topicOutcome), 'confirmedSuccess');
      expect(transport.requests.single.url,
          contains('/api/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt'));
      expect(transport.requests.single.decodedBody, {
        'topicID': 'TOP-1',
        'questionList': [
          {'QuestionId': 'Q1', 'OptionId': 'O1'}
        ],
      });

      transport.requests.clear();
      transport.handler = (_) async => _jsonBody({
            'item1': [
              {'returnMessage': 'Rejected', 'isSubmitted': false}
            ]
          });
      expect(
        _kind(await service.submitBasicsTestOutcome(
          testId: 'T',
          timeRemaining: '00:01',
          answers: const [],
        )),
        'confirmedRejection',
      );
      transport.handler = (_) async => _jsonBody({
            'item1': [
              {'returnMessage': 'Saved'}
            ]
          });
      expect(
        _kind(await service.submitBasicsTopicAttemptOutcome(
          topicId: 'TOP',
          answers: const [],
        )),
        'uncertain',
      );

      transport.requests.clear();
      transport.handler = (_) async => _jsonBody({'status': true});
      await service.markBasicsTopicReadOutcome('TOP/1 2');
      expect(transport.requests.single.method, 'POST');
      expect(transport.requests.single.url,
          contains('MarkTopicAsRead?TopicId=TOP%2F1%202'));
      expect(transport.requests.single.decodedBody, <String, dynamic>{});

      transport.requests.clear();
      final keyOutcome = await service.validateBasicsTestKeyOutcome('KEY 1/2');
      expect(_kind(keyOutcome), 'confirmedSuccess');
      expect(transport.requests.single.method, 'GET');
      expect(transport.requests.single.url,
          contains('GetBackToBasicsValidateTestKey?TestKey=KEY%201%2F2'));

      transport.requests.clear();
      transport.handler = (_) async => _jsonBody({'message': 'valid'});
      expect(
        _kind(await service.validateBasicsTestKeyOutcome('KEY')),
        'uncertain',
      );
    });
  });
}
