import '../models/academic_models.dart';
import '../models/model_utils.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'cache_service.dart';
import 'campus_service.dart';

/// Phase B academic APIs — results, marks, report card, seating plan, admit
/// card, exam attendance, sample papers, quick quiz and events.
///
/// Path orders (verified in the official bundle, see
/// `docs/OFFICIAL_API_INVENTORY.md`):
///  - `UserTokenDevice`  = `{userId}/{token}/{deviceId}`
///  - `TokenDeviceUser`  = `{token}/{deviceId}/{userId}` (+ optional suffix)
///  - mobileapi endpoints use the `Authorization: Bearer <NToken>` header.
class AcademicService {
  AcademicService._();
  static final AcademicService _instance = AcademicService._();
  factory AcademicService() => _instance;

  final ApiClient _api = ApiClient();
  final CacheService _cache = CacheService();

  // ── Cache + bearer helpers ────────────────────────────────────────────────

  Future<T> _cachedList<T>(
    String name,
    Duration ttl,
    Future<List<Map<String, dynamic>>> Function() fetchRaw,
    T Function(List<Map<String, dynamic>> rows) parse, {
    bool forceRefresh = false,
  }) async {
    final key = await _api.cacheKey(name);
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return parse(asMapList(hit));
    }
    final fresh = await fetchRaw();
    await _cache.set(key, fresh, ttl: ttl);
    return parse(fresh);
  }

  Future<String> _bearer() async {
    final b = await AuthService().fetchBearerToken();
    if (b == null) {
      throw const ApiException('Could not obtain mobile API token');
    }
    return b;
  }

  /// GET on `https://mobileapi.lpu.in` with the JWT bearer token.
  Future<dynamic> _mobileGet(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool forceRefresh = false,
    String? cacheName,
    Duration ttl = CacheService.resultsTTL,
    RequestPolicy policy = RequestPolicy.noRetry,
  }) async {
    String? key;
    if (cacheName != null) {
      key = await _api.cacheKey(cacheName);
      if (!forceRefresh) {
        final hit = await _cache.get(key);
        if (hit != null) return hit;
      }
    }
    final data = await _api.get(
      '${ApiConfig.mobileBase}$path',
      order: ParamOrder.none,
      queryParameters: queryParameters,
      headers: {'Authorization': await _bearer()},
      policy: policy,
    );
    if (key != null) await _cache.set(key, data, ttl: ttl);
    return data;
  }

  // ── Results & marks ───────────────────────────────────────────────────────

  /// `GET /StudentResultForService/{userId}/{token}/{deviceId}`
  Future<List<SemesterResultRow>> fetchSemesterResults({bool forceRefresh = false}) {
    return _cachedList(
      'result_semester',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/StudentResultForService',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(SemesterResultRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /StudentResultMarksForService/{userId}/{token}/{deviceId}`
  Future<List<MarksDetailRow>> fetchMarksDetail({bool forceRefresh = false}) {
    return _cachedList(
      'result_marks_detail',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/StudentResultMarksForService',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(MarksDetailRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /StudentReappearResultForService/{userId}/{token}/{deviceId}`
  Future<List<ReappearResultRow>> fetchReappearResults({bool forceRefresh = false}) {
    return _cachedList(
      'result_reappear',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/StudentReappearResultForService',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(ReappearResultRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetODLStudentAllMarks/{token}/{deviceId}/{userId}`
  Future<List<OdlMarksRow>> fetchOdlMarks({bool forceRefresh = false}) {
    return _cachedList(
      'result_odl_marks',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/GetODLStudentAllMarks',
            order: ParamOrder.tokenDeviceIdUserId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(OdlMarksRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetStudentAcademicTaskMarks/{token}/{deviceId}/{userId}`
  Future<List<AssignmentMarksRow>> fetchAssignmentMarks({bool forceRefresh = false}) {
    return _cachedList(
      'result_assignment_marks',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/GetStudentAcademicTaskMarks',
            order: ParamOrder.tokenDeviceIdUserId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(AssignmentMarksRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// mobileapi `GET /api/Student/GetStudentMarks` → `{item1: [...]}`.
  Future<List<SubjectMarksRow>> fetchStudentMarks({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetStudentMarks',
        forceRefresh: forceRefresh,
        cacheName: 'result_student_marks',
        policy: RequestPolicy.safeRead);
    final root = asMap(data);
    final rows = asMapList(root?['item1'] ?? data);
    return cleanRows(rows).map(SubjectMarksRow.fromJson).toList();
  }

  /// mobileapi `GET /api/Student/GetStudentResult` (list with a single object
  /// carrying `failGradeDescription` and `result`).
  Future<List<Map<String, dynamic>>> fetchMobileResult({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetStudentResult',
        forceRefresh: forceRefresh,
        cacheName: 'result_mobile',
        policy: RequestPolicy.safeRead);
    return asMapList(data);
  }

  // ── Admit card ────────────────────────────────────────────────────────────

  /// `GET /GetStudentAdmitCard/{token}/{deviceId}/{userId}`
  Future<AdmitCard?> fetchAdmitCard({bool forceRefresh = false}) async {
    final key = await _api.cacheKey('admit_card');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) {
        final map = asMap(hit);
        if (map != null) return AdmitCard.fromJson(map);
      }
    }
    final data = await _api.get('/GetStudentAdmitCard',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    final map = data is List && data.isNotEmpty
        ? asMap(data.first)
        : asMap(data);
    if (map == null) return null;
    await _cache.set(key, map, ttl: CacheService.resultsTTL);
    return AdmitCard.fromJson(map);
  }

  // ── Seating plan / exam attendance / sample papers (mobileapi) ────────────

  /// mobileapi `GET /api/Student/SeatingPlan` (array).
  Future<List<SeatingPlanRow>> fetchSeatingPlan({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/SeatingPlan',
        forceRefresh: forceRefresh,
        cacheName: 'seating_plan',
        policy: RequestPolicy.safeRead);
    final root = asMap(data);
    final rows = root != null && root['item1'] is List ? asMapList(root['item1']) : asMapList(data);
    return cleanRows(rows).map(SeatingPlanRow.fromJson).toList();
  }

  /// mobileapi `GET /api/Student/DisplayExamAttendance` → `{item1: [...]}`.
  Future<List<ExamAttendanceRow>> fetchExamAttendance({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/DisplayExamAttendance',
        forceRefresh: forceRefresh,
        cacheName: 'exam_attendance',
        policy: RequestPolicy.safeRead);
    final root = asMap(data);
    final rows = asMapList(root?['item1'] ?? data);
    return cleanRows(rows).map(ExamAttendanceRow.fromJson).toList();
  }

  /// mobileapi `GET /api/Student/GetSamplePaper` → `{item1: [...]}`.
  Future<List<SamplePaperRow>> fetchSamplePapers({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetSamplePaper',
        forceRefresh: forceRefresh,
        cacheName: 'sample_papers',
        policy: RequestPolicy.safeRead);
    final root = asMap(data);
    final rows = asMapList(root?['item1'] ?? data);
    return cleanRows(rows).map(SamplePaperRow.fromJson).toList();
  }

  // ── Events ────────────────────────────────────────────────────────────────

  /// `GET /GetEventsListingForService/{userId}/F/{token}/{deviceId}`
  Future<List<EventItem>> fetchEvents({bool forceRefresh = false}) {
    return _cachedList(
      'events',
      CacheService.generalTTL,
      () async {
        final u = await _api.userId;
        final t = await _api.token;
        final d = await _api.deviceId;
        final data = await _api.get('/GetEventsListingForService/$u/F/$t/$d',
            order: ParamOrder.none, policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(EventItem.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  // ── Quick quiz ────────────────────────────────────────────────────────────

  /// `GET /GetQuizCount/{token}/{deviceId}/{userId}`
  Future<List<QuizSubject>> fetchQuizSubjects({bool forceRefresh = false}) {
    return _cachedList(
      'quiz_subjects',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/GetQuizCount',
            order: ParamOrder.tokenDeviceIdUserId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(QuizSubject.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetLectureQuizCount/{token}/{deviceId}/{userId}/{subject}`
  Future<List<QuizItem>> fetchPendingQuizzes(String subject, {bool forceRefresh = false}) {
    return _cachedList(
      'quiz_pending_$subject',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/GetLectureQuizCount',
            order: ParamOrder.tokenDeviceIdUserId,
            suffix: '/${Uri.encodeComponent(subject)}',
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(QuizItem.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetQuickQuizCompletedQuizs/{token}/{deviceId}/{userId}/{subject}`
  Future<List<QuizItem>> fetchCompletedQuizzes(String subject, {bool forceRefresh = false}) {
    return _cachedList(
      'quiz_completed_$subject',
      CacheService.resultsTTL,
      () async {
        final data = await _api.get('/GetQuickQuizCompletedQuizs',
            order: ParamOrder.tokenDeviceIdUserId,
            suffix: '/${Uri.encodeComponent(subject)}',
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(QuizItem.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetQuickQuizQuestions/{token}/{deviceId}/{userId}/{quizId}/{lectureType}`
  Future<QuizQuestionData> fetchQuizQuestions({
    required String quizId,
    required String lectureType,
  }) async {
    final data = await _api.get('/GetQuickQuizQuestions',
        order: ParamOrder.tokenDeviceIdUserId,
        suffix: '/${Uri.encodeComponent(quizId)}/${Uri.encodeComponent(lectureType)}',
        policy: RequestPolicy.safeRead);
    return QuizQuestionData.fromJson(data);
  }

  // ── Quick quiz submission ─────────────────────────────────────────────────

  static String _quizXml(List<Map<String, String>> rows, {bool withTime = false}) {
    final b = StringBuffer('<DocumentElement>');
    for (final r in rows) {
      b.write('<QuizResponseTable>');
      b.write('<QuestionId>${r['questionId'] ?? ''}</QuestionId>');
      b.write('<OptionId>${r['optionId'] ?? ''}</OptionId>');
      b.write('<TimeRemaining>${withTime ? (r['timeRemaining'] ?? '0') : '0'}</TimeRemaining>');
      b.write('</QuizResponseTable>');
    }
    b.write('</DocumentElement>');
    return b.toString();
  }

  /// The quick-quiz result fields are documented as scalars. Map/list values
  /// are malformed for these fields and must not be flattened into strings
  /// that could later look like a success token.
  static String _quizResultScalar(dynamic value) {
    if (value is String) return value.trim();
    if (value is num || value is bool) return value.toString();
    return '';
  }

  /// Resolves the credentials embedded in quiz submission bodies before any
  /// mutation is dispatched. Missing credentials must fail pre-dispatch so
  /// the UI never sends a quiz request with empty auth fields or treats it as
  /// a confirmed rejection/uncertain in-flight mutation.
  Future<({String userId, String token, String deviceId})>
      _quizCredentials() async {
    final userId = await _api.userId;
    final token = await _api.token;
    if (userId.isEmpty || token.isEmpty) {
      throw const ApiException(
        'Not logged in',
        statusCode: 401,
        isSessionExpired: true,
        failureKind: ApiFailureKind.unauthorized,
      );
    }
    return (userId: userId, token: token, deviceId: await _api.deviceId);
  }

  /// `POST /SaveQuickQuizResponse` — feedback/ratings step.
  /// Official body (`5157.…js`): `{XMLData, QuizId, CourseCode, LectureDate,
  /// LectureNumber, TeacherId (FacultyLogin), LoginName, AccessToken, deviceId}`;
  /// XML rows `{QuestionId, OptionId, TimeRemaining: 0}`.
  /// Response `{SaveQuickQuizResponseResult: {ReturnValue, ReturnValue2}}`.
  Future<({String returnValue, String returnValue2})> submitQuizRatings({
    required String quizId,
    required String courseCode,
    required String lectureDate,
    required String lectureNumber,
    required String teacherId,
    required List<Map<String, String>> answers,
  }) async {
    final credentials = await _quizCredentials();
    final body = {
      'XMLData': _quizXml(answers),
      'QuizId': quizId,
      'CourseCode': courseCode,
      'LectureDate': lectureDate,
      'LectureNumber': lectureNumber,
      'TeacherId': teacherId,
      'LoginName': credentials.userId,
      'AccessToken': credentials.token,
      'deviceId': credentials.deviceId,
    };
    final data = await _api.post('/SaveQuickQuizResponse',
        order: ParamOrder.none, data: body, policy: RequestPolicy.mutation);
    final root = asMap(data);
    final res = asMap(root?['SaveQuickQuizResponseResult']);
    return (
      returnValue: _quizResultScalar(res?['ReturnValue']),
      returnValue2: _quizResultScalar(res?['ReturnValue2']),
    );
  }

  /// `POST /InsertQuickQuizResponse` — answers step.
  /// Official body (`2474.…js`): `{XMLData, QuizId, LoginName, AccessToken,
  /// deviceId}`; XML rows `{QuestionId, OptionId, TimeRemaining}`.
  /// Response `{InsertQuickQuizResponseResult: {ReturnValue, ReturnValue2}}`.
  Future<({String returnValue, String returnValue2})> submitQuizAnswers({
    required String quizId,
    required List<Map<String, String>> answers,
  }) async {
    final credentials = await _quizCredentials();
    final body = {
      'XMLData': _quizXml(answers, withTime: true),
      'QuizId': quizId,
      'LoginName': credentials.userId,
      'AccessToken': credentials.token,
      'deviceId': credentials.deviceId,
    };
    final data = await _api.post('/InsertQuickQuizResponse',
        order: ParamOrder.none, data: body, policy: RequestPolicy.mutation);
    final root = asMap(data);
    final res = asMap(root?['InsertQuickQuizResponseResult']);
    return (
      returnValue: _quizResultScalar(res?['ReturnValue']),
      returnValue2: _quizResultScalar(res?['ReturnValue2']),
    );
  }

  // ── Exam tasks / schedule appointments / phone directory ──────────────────

  /// `GET /GetExminationTasks/{token}/{deviceId}/{userId}` — call order
  /// `(userid, token, deviceid)` with template `${c}/${p}/${l}` (`2407.…js`)
  /// → rows `{Title, Value, Total, Option}`.
  Future<List<Map<String, dynamic>>> fetchExamTasks({bool forceRefresh = false}) {
    return _cachedList(
      'exam_tasks',
      CacheService.generalTTL,
      () async {
        final data = await _api.get('/GetExminationTasks',
            order: ParamOrder.tokenDeviceIdUserId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows,
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetExminationData/{token}/{deviceId}/{userId}/{duty}` → list of
  /// `{Title, Value, …}` (`2407.…js`).
  Future<List<Map<String, dynamic>>> fetchExamTaskData(String duty) async {
    final data = await _api.get(
      '/GetExminationData',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(duty)}',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /GetScheduleAppointment/{token}/{deviceId}/{userId}/{search}` →
  /// rows `{PersonName, DateOfAppointment, AppointmentWith, Purpose,
  /// EntryDate, TimeRequested, Status}` (`4435.…js`).
  Future<List<Map<String, dynamic>>> fetchScheduleAppointments(String search) async {
    final data = await _api.get(
      '/GetScheduleAppointment',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(search)}',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /GetPhoneDirectory/{token}/{deviceId}/{userId}` → rows
  /// `{Name, PhoneNumbers, …}` (`3219.…js`).
  Future<List<Map<String, dynamic>>> fetchPhoneDirectory({bool forceRefresh = false}) {
    return _cachedList(
      'phone_directory',
      CacheService.generalTTL,
      () async {
        final data = await _api.get('/GetPhoneDirectory',
            order: ParamOrder.tokenDeviceIdUserId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows,
      forceRefresh: forceRefresh,
    );
  }

  // ── Report card (mobileapi, ?Reg={userId}) ────────────────────────────────

  /// Report-card sections exposed by `StudentReportCard/<method>?Reg=<userId>`
  /// with the JWT bearer token (`1280.…js`).
  static const Map<String, String> reportCardSections = {
    'Student Details': 'GetStudentDetails',
    'Semester Wise Summary': 'GetStudentSemWiseSummary',
    'Course Summary': 'GetStudentCourseSummary',
    'Result Summary': 'GetStudentResultSummary',
    'Current Term CA Summary': 'GetStuCurrentTermCASummary',
    'Current Term Marks Summary': 'GetStuCurrentTermMarksSummary',
    'Mentor Meeting Count': 'GetStudentCountMentorMeeting',
    'Mentor Meeting Details': 'GetStudentMentorMeetingDetails',
    'Contact Details': 'GetStudentContactDetails',
    'Calling Details': 'GetStudentCallingDetails',
    'Indiscipline Cases': 'GetStudentIndisciplineCaseDetails',
    'UMC Summary': 'GetStudentUMCSummary',
    'Upcoming Exams': 'GetStudentUpcomingExams',
  };

  /// Fetches one report-card section. Returns raw decoded JSON (shape varies
  /// per section; callers render it dynamically).
  Future<dynamic> fetchReportCardSection(String method, {bool forceRefresh = false}) async {
    final userId = await _api.userId;
    return _mobileGet(
      '/api/StudentReportCard/$method',
      queryParameters: {'Reg': userId},
      forceRefresh: forceRefresh,
      cacheName: 'report_card_$method',
      ttl: CacheService.resultsTTL,
      policy: RequestPolicy.safeRead,
    );
  }
}
