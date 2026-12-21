import 'dart:convert';
import 'dart:io' show Platform;

import '../core/submission/engagement/engagement_submission.dart';
import '../core/submission/submission_outcome.dart';
import '../models/engagement_models.dart';
import '../models/model_utils.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'cache_service.dart';
import 'campus_service.dart';

/// Phase E services — RMS, teacher-on-leave, minor polling, EduRev,
/// gamification, TenToThrive and feedback.
///
/// Most endpoints live on `https://mobileapi.lpu.in/api` and use the
/// `Authorization: Bearer <NToken>` header; the two UMS endpoints
/// (`GetRMSViewResponseForService`, `GetStudentFeedbackData`,
/// `GetStudentFeedbackData`) use `{userId}/{token}/{deviceId}` path auth.
class EngagementService {
  EngagementService._();
  static final EngagementService _instance = EngagementService._();
  factory EngagementService() => _instance;

  final ApiClient _api = ApiClient();
  final CacheService _cache = CacheService();

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<String> _bearer() async {
    final b = await AuthService().fetchBearerToken();
    if (b == null)
      throw const ApiException('Could not obtain mobile API token');
    return b;
  }

  Future<dynamic> _mobileGet(
    String path, {
    Map<String, dynamic>? queryParameters,
    String? cacheName,
    bool forceRefresh = false,
    Duration ttl = CacheService.generalTTL,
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

  Future<dynamic> _mobilePost(String path, {required Object body}) async {
    return _api.post(
      '${ApiConfig.mobileBase}$path',
      order: ParamOrder.none,
      data: body,
      headers: {'Authorization': await _bearer()},
      policy: RequestPolicy.mutation,
    );
  }

  Future<List<Map<String, dynamic>>> _cachedRows(
    String name,
    Duration ttl,
    Future<dynamic> Function() fetchRaw, {
    bool forceRefresh = false,
  }) async {
    final key = await _api.cacheKey(name);
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return asMapList(hit);
    }
    final rows = CampusService.rowsOf(await fetchRaw());
    await _cache.set(key, rows, ttl: ttl);
    return rows;
  }

  // ── RMS ───────────────────────────────────────────────────────────────────

  /// `GET /GetRMSViewResponseForService/{userId}/{token}/{deviceId}`
  Future<List<RmsRequest>> fetchRmsRequests({bool forceRefresh = false}) async {
    final rows = await _cachedRows(
      'rms_requests',
      CacheService.generalTTL,
      () => _api.get(
        '/GetRMSViewResponseForService',
        order: ParamOrder.userIdTokenDeviceId,
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
    return rows.map(RmsRequest.fromJson).toList();
  }

  /// `GET /api/RMS/GetRMSByUserId`
  Future<List<Map<String, dynamic>>> fetchRmsHistory({
    bool forceRefresh = false,
  }) {
    return _cachedRows(
      'rms_history',
      CacheService.generalTTL,
      () =>
          _mobileGet('/api/RMS/GetRMSByUserId', policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /api/RMS/GetRMSHistory?messageId={id}`
  Future<dynamic> fetchRmsHistoryPopup(String messageId) => _mobileGet(
        '/api/RMS/GetRMSHistory',
        queryParameters: {'messageId': messageId},
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/RMSTouch/GetRMSCategories`
  Future<List<Map<String, dynamic>>> fetchRmsCategories({
    bool forceRefresh = false,
  }) {
    return _cachedRows(
      'rms_categories',
      CacheService.generalTTL,
      () => _mobileGet(
        '/api/RMSTouch/GetRMSCategories',
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /api/RMSTouch/RMSMasterCategory?categorytype=S`
  Future<List<Map<String, dynamic>>> fetchRmsMasterCategories({
    bool forceRefresh = false,
  }) {
    return _cachedRows(
      'rms_master_categories',
      CacheService.generalTTL,
      () => _mobileGet(
        '/api/RMSTouch/RMSMasterCategory',
        queryParameters: {'categorytype': 'S'},
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /api/RMSTouch/RMSSubCategoryAll?categoryid={id}`
  Future<List<Map<String, dynamic>>> fetchRmsSubCategories(
    String categoryId,
  ) async {
    final data = await _mobileGet(
      '/api/RMSTouch/RMSSubCategoryAll',
      queryParameters: {'categoryid': categoryId},
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /api/RMSTouch/RMSGetCatSubCat?categoryid={c}&subcategoryid={p}`
  Future<List<Map<String, dynamic>>> fetchRmsCatSubCat(
    String categoryId,
    String subCategoryId,
  ) async {
    final data = await _mobileGet(
      '/api/RMSTouch/RMSGetCatSubCat',
      queryParameters: {
        'categoryid': categoryId,
        'subcategoryid': subCategoryId,
      },
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /api/RMSTouch/RMSGetRooms`
  Future<List<Map<String, dynamic>>> fetchRmsRooms() async {
    final data = await _mobileGet(
      '/api/RMSTouch/RMSGetRooms',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `POST /api/RMSTouch/RMSMtsInsertMessage` — create RMS request.
  /// Official `maintenance` object (`643.…js`).
  Future<dynamic> createRmsRequest({
    required String messageType,
    required String subject,
    required String description,
    required String contactNo,
    required String categoryId,
    required String catSubCatId,
    String block = '',
    String roomNo = '',
    String priority = 'M',
  }) =>
      _postRmsRequest(
        messageType: messageType,
        subject: subject,
        description: description,
        contactNo: contactNo,
        categoryId: categoryId,
        catSubCatId: catSubCatId,
        block: block,
        roomNo: roomNo,
        priority: priority,
      );

  Future<dynamic> _postRmsRequest({
    required String messageType,
    required String subject,
    required String description,
    required String contactNo,
    required String categoryId,
    required String catSubCatId,
    required String block,
    required String roomNo,
    required String priority,
  }) {
    final body = {
      'filename': '',
      'ext': 'JPEG',
      'LoggedBy': '',
      'orgindate': '',
      'type': 'E',
      'messagetype': messageType,
      'subject': subject,
      'description': description,
      'status': 'O',
      'catsubcatId': catSubCatId,
      'priority': priority,
      'categoryid': categoryId,
      'block': block,
      'roomno': roomNo,
      'aoinspectstatus': false,
      'mode': 'Online',
      'opertorremarks': '',
      'opertaorlogin': '',
      'isread': false,
      'subblock': '',
      'contactno': contactNo,
      'etype': null,
      'availabledate': '',
      'availabletime': '',
      'brandname': '',
      'specificcategory': null,
      'ishiderms': false,
      'modeid': null,
      'ticketno': '',
      'eventName': null,
      'coordinatorName': null,
      'eventDate': null,
    };
    return _mobilePost('/api/RMSTouch/RMSMtsInsertMessage', body: body);
  }

  /// Structured outcome classification for RMS request creation. The
  /// documented request contract does not define a verified success field, so
  /// message-only or empty responses remain uncertain rather than fabricating
  /// success from HTTP 200.
  Future<SubmissionOutcome> createRmsRequestOutcome({
    required String messageType,
    required String subject,
    required String description,
    required String contactNo,
    required String categoryId,
    required String catSubCatId,
    String block = '',
    String roomNo = '',
    String priority = 'M',
  }) async {
    final data = await _postRmsRequest(
      messageType: messageType,
      subject: subject,
      description: description,
      contactNo: contactNo,
      categoryId: categoryId,
      catSubCatId: catSubCatId,
      block: block,
      roomNo: roomNo,
      priority: priority,
    );
    return classifyEngagementResponse(
      data,
      successMessage: kRmsSuccessMessage,
      rejectionFallback: kRmsRejectionMessage,
      uncertainMessage: kRmsUncertainMessage,
    );
  }

  /// `POST /api/RMSTouch/SaveRating` body `{messageId, rating, lowReason,
  /// remarks}` → `{message}` (`8476.…js`).
  Future<dynamic> _postRmsFeedback({
    required String messageId,
    required int rating,
    required String lowReason,
    required String remarks,
  }) =>
      _mobilePost(
        '/api/RMSTouch/SaveRating',
        body: {
          'messageId': messageId,
          'rating': rating.toString(),
          'lowReason': lowReason,
          'remarks': remarks,
        },
      );

  /// Legacy message-only accessor; returns `''` when the response carries no
  /// message instead of inventing a `'Saved'` success value.
  Future<String> saveRmsFeedback({
    required String messageId,
    required int rating,
    String lowReason = '',
    String remarks = '',
  }) async {
    final data = await _postRmsFeedback(
      messageId: messageId,
      rating: rating,
      lowReason: lowReason,
      remarks: remarks,
    );
    return parseMessagePayload(data).message;
  }

  /// Structured outcome classification for RMS rating submission.
  Future<SubmissionOutcome> saveRmsFeedbackOutcome({
    required String messageId,
    required int rating,
    String lowReason = '',
    String remarks = '',
  }) async {
    final data = await _postRmsFeedback(
      messageId: messageId,
      rating: rating,
      lowReason: lowReason,
      remarks: remarks,
    );
    return classifyEngagementResponse(
      data,
      successMessage: kRmsRatingSuccessMessage,
      rejectionFallback: kRmsRatingRejectionMessage,
      uncertainMessage: kRmsRatingUncertainMessage,
    );
  }

  /// `GET /api/RMSTouch/LowRatingReasons`
  Future<List<Map<String, dynamic>>> fetchRmsLowRatingReasons() async {
    final data = await _mobileGet(
      '/api/RMSTouch/LowRatingReasons',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  // ── Teacher on leave ──────────────────────────────────────────────────────

  /// `GET /api/Student/OnLeaveFaculty`
  Future<List<TeacherOnLeave>> fetchTeachersOnLeave({
    bool forceRefresh = false,
  }) async {
    final rows = await _cachedRows(
      'teachers_on_leave',
      CacheService.generalTTL,
      () => _mobileGet(
        '/api/Student/OnLeaveFaculty',
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
    return rows.map(TeacherOnLeave.fromJson).toList();
  }

  // ── Minor polling (OpenMinorEngineeringMinor) ─────────────────────────────

  String _minorRoot(String area) =>
      '/api/OpenMinorEngineeringMinor/${area == 'OM' ? 'OMTimings' : 'EMTimings'}';

  /// Timings: `/api/OpenMinorEngineeringMinor/EMTimings` or `OMTimings`.
  Future<dynamic> fetchMinorTimings({
    String area = 'EM',
    bool forceRefresh = false,
  }) =>
      _mobileGet(
        _minorRoot(area),
        cacheName: 'minor_timings_$area',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `/api/OpenMinorEngineeringMinor/GetEmAreaCount/{EM|OM}`
  Future<dynamic> fetchMinorAreaCount({
    String area = 'EM',
    bool forceRefresh = false,
  }) =>
      _mobileGet(
        '/api/OpenMinorEngineeringMinor/GetEmAreaCount/${area == 'OM' ? 'OM' : 'EM'}',
        cacheName: 'minor_area_count_$area',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `/api/OpenMinorEngineeringMinor/GetEngineeringMinorsPreferenceSelection/{EM|OM}`
  Future<List<MinorPollingArea>> fetchMinorPreferences({
    String area = 'EM',
    bool forceRefresh = false,
  }) async {
    final rows = await _cachedRows(
      'minor_prefs_$area',
      CacheService.generalTTL,
      () => _mobileGet(
        '/api/OpenMinorEngineeringMinor/GetEngineeringMinorsPreferenceSelection/${area == 'OM' ? 'OM' : 'EM'}',
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
    return rows.map(MinorPollingArea.fromJson).toList();
  }

  /// `/api/OpenMinorEngineeringMinor/GetSelectedEngineeringMinorCourse/{EM|OM}`
  Future<dynamic> fetchMinorSelected({
    String area = 'EM',
    bool forceRefresh = false,
  }) =>
      _mobileGet(
        '/api/OpenMinorEngineeringMinor/GetSelectedEngineeringMinorCourse/${area == 'OM' ? 'OM' : 'EM'}',
        cacheName: 'minor_selected_$area',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `/api/OpenMinorEngineeringMinor/GetEngineeringMinorsDetailInfoOfSeats/{EM|OM}`
  Future<dynamic> fetchMinorSeatInfo({
    String area = 'EM',
    bool forceRefresh = false,
  }) =>
      _mobileGet(
        '/api/OpenMinorEngineeringMinor/GetEngineeringMinorsDetailInfoOfSeats/${area == 'OM' ? 'OM' : 'EM'}',
        cacheName: 'minor_seats_$area',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `/api/OpenMinorEngineeringMinor/GetEngineeringMinorsAreaName/{id}`
  Future<dynamic> fetchMinorAreaName(String id) => _mobileGet(
        '/api/OpenMinorEngineeringMinor/GetEngineeringMinorsAreaName/${Uri.encodeComponent(id)}',
        policy: RequestPolicy.safeRead,
      );

  /// `/api/OpenMinorEngineeringMinor/LandingPage/{EM|OM}`
  Future<dynamic> fetchMinorLanding({
    String area = 'EM',
    bool forceRefresh = false,
  }) =>
      _mobileGet(
        '/api/OpenMinorEngineeringMinor/LandingPage/${area == 'OM' ? 'OM' : 'EM'}',
        cacheName: 'minor_landing_$area',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  // ── EduRev ────────────────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _edurevList(
    String cacheName,
    String path,
  ) =>
      _cachedRows(
        cacheName,
        CacheService.generalTTL,
        () => _mobileGet(path, policy: RequestPolicy.safeRead),
      );

  /// `GET /api/EduRev/EduRevCategories` (POST in official wrapper — see note).
  Future<List<Map<String, dynamic>>> fetchEduRevCategories({
    bool forceRefresh = false,
  }) {
    return _cachedRows(
      'edurev_categories',
      CacheService.generalTTL,
      () =>
          _mobileGet('/api/EduRev/Categories', policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /api/EduRev/CategoryNotes?CategoryId={id}`
  Future<dynamic> fetchEduRevCategoryNotes(String categoryId) => _mobileGet(
        '/api/EduRev/CategoryNotes',
        queryParameters: {'CategoryId': categoryId},
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/EduRev/EduRevCoreCourses`
  Future<List<Map<String, dynamic>>> fetchEduRevCoreCourses({
    bool forceRefresh = false,
  }) =>
      _edurevList('edurev_core', '/api/EduRev/EduRevCoreCourses');

  /// `GET /api/EduRev/EduRevNonCoreCourses`
  Future<List<Map<String, dynamic>>> fetchEduRevNonCoreCourses({
    bool forceRefresh = false,
  }) =>
      _edurevList('edurev_noncore', '/api/EduRev/EduRevNonCoreCourses');

  /// `GET /api/EduRev/EduRevExtraOptions`
  Future<List<Map<String, dynamic>>> fetchEduRevExtraOptions() =>
      _edurevList('edurev_extra', '/api/EduRev/EduRevExtraOptions');

  /// `GET /api/EduRev/GetAppliedData`
  Future<dynamic> fetchEduRevApplied({bool forceRefresh = false}) => _mobileGet(
        '/api/EduRev/GetAppliedData',
        cacheName: 'edurev_applied',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/EduRev/SavedData`
  Future<dynamic> fetchEduRevSaved({bool forceRefresh = false}) => _mobileGet(
        '/api/EduRev/SavedData',
        cacheName: 'edurev_saved',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/EduRev/CartData`
  Future<dynamic> fetchEduRevCart() =>
      _mobileGet('/api/EduRev/CartData', policy: RequestPolicy.safeRead);

  /// `GET /api/EduRev/AchievementTypes`
  Future<List<Map<String, dynamic>>> fetchEduRevAchievementTypes() =>
      _edurevList('edurev_achievements', '/api/EduRev/AchievementTypes');

  /// `GET /api/EduRev/Search/{query}`
  Future<List<Map<String, dynamic>>> searchEduRevFaculty(String query) async {
    final data = await _mobileGet(
      '/api/EduRev/Search/${Uri.encodeComponent(query)}',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  // ── Gamification ──────────────────────────────────────────────────────────

  /// `GET /api/Gamification/GetSchoolList`
  Future<List<GamificationSchool>> fetchGamificationSchools({
    bool forceRefresh = false,
  }) async {
    final rows = await _cachedRows(
      'game_schools',
      CacheService.generalTTL,
      () => _mobileGet(
        '/api/Gamification/GetSchoolList',
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
    return rows.map(GamificationSchool.fromJson).toList();
  }

  /// `GET /api/Gamification/GetGamificationParameterList`
  Future<List<Map<String, dynamic>>> fetchGamificationParameters({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'game_params',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/Gamification/GetGamificationParameterList',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `GET /api/Gamification/GamificationGetMonthYear`
  Future<dynamic> fetchGamificationMonths({bool forceRefresh = false}) =>
      _mobileGet(
        '/api/Gamification/GamificationGetMonthYear',
        cacheName: 'game_months',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/Gamification/GetGamificationLeaderBoard?MonthYear={value}`
  Future<List<Map<String, dynamic>>> fetchGamificationLeaderboard(
    String monthYear,
  ) async {
    final data = await _mobileGet(
      '/api/Gamification/GetGamificationLeaderBoard',
      queryParameters: {'MonthYear': monthYear},
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /api/Gamification/GetGamificationSchoolCurrentStatus?SchoolId={id}`
  Future<dynamic> fetchSchoolCurrentStatus(String schoolId) => _mobileGet(
        '/api/Gamification/GetGamificationSchoolCurrentStatus',
        queryParameters: {'SchoolId': schoolId},
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/Gamification/GetGamificationSchoolPointsParameterWise?SchoolId={id}`
  Future<List<Map<String, dynamic>>> fetchSchoolPointsParameterWise(
    String schoolId,
  ) async {
    final data = await _mobileGet(
      '/api/Gamification/GetGamificationSchoolPointsParameterWise',
      queryParameters: {'SchoolId': schoolId},
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /api/Gamification/GetSchoolPointsDetailsParameterWise?SchoolId={id}`
  Future<List<Map<String, dynamic>>> fetchSchoolPointsDetails(
    String schoolId,
  ) async {
    final data = await _mobileGet(
      '/api/Gamification/GetSchoolPointsDetailsParameterWise',
      queryParameters: {'SchoolId': schoolId},
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  // ── TenToThrive ───────────────────────────────────────────────────────────

  /// `GET /api/TenToThrive/GetTenToThriveDialogue`
  Future<List<Map<String, dynamic>>> fetchThriveDialogue({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'thrive_dialogue',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/TenToThrive/GetTenToThriveDialogue',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `GET /api/TenToThrive/GetTodaysDialogueForStudent`
  Future<dynamic> fetchThriveTodayStudent({bool forceRefresh = false}) =>
      _mobileGet(
        '/api/TenToThrive/GetTodaysDialogueForStudent',
        cacheName: 'thrive_today',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  /// `GET /api/TenToThrive/GetPreviousDialoguesForStudent`
  Future<List<ThriveDialogue>> fetchThrivePreviousStudent({
    bool forceRefresh = false,
  }) async {
    final rows = await _cachedRows(
      'thrive_previous',
      CacheService.generalTTL,
      () => _mobileGet(
        '/api/TenToThrive/GetPreviousDialoguesForStudent',
        policy: RequestPolicy.safeRead,
      ),
      forceRefresh: forceRefresh,
    );
    return rows.map(ThriveDialogue.fromJson).toList();
  }

  /// `GET /api/TenToThrive/GetDialogueForStudent`
  Future<dynamic> fetchThriveCurrentStudent({bool forceRefresh = false}) =>
      _mobileGet(
        '/api/TenToThrive/GetDialogueForStudent',
        cacheName: 'thrive_current',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead,
      );

  // ── Feedback ──────────────────────────────────────────────────────────────

  /// `GET /api/Student/SelectfeedbackCategory`
  Future<List<Map<String, dynamic>>> fetchFeedbackCategories({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'feedback_categories',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/Student/SelectfeedbackCategory',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `GET /api/Student/SelectFeedbackQuestions/{categoryId}`
  Future<List<Map<String, dynamic>>> fetchFeedbackQuestions(
    String categoryId,
  ) async {
    final data = await _mobileGet(
      '/api/Student/SelectFeedbackQuestions/${Uri.encodeComponent(categoryId)}',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `GET /api/Student/GetGLFeedbackQues` —
  /// `{guestLectures: [{id, glName, description}], feedbackQuestions:
  /// [{pid, qno, controlType, question}]}` (`3927.…js`).
  Future<Map<String, dynamic>> fetchGlFeedbackData({
    bool forceRefresh = false,
  }) async {
    final key = await _api.cacheKey('feedback_gl');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return asMap(hit) ?? <String, dynamic>{};
    }
    final data = await _mobileGet(
      '/api/Student/GetGLFeedbackQues',
      policy: RequestPolicy.safeRead,
    );
    final map = asMap(data) ?? <String, dynamic>{};
    await _cache.set(key, map, ttl: CacheService.generalTTL);
    return map;
  }

  /// Kept for callers that only need the question list.
  Future<List<Map<String, dynamic>>> fetchGlFeedbackQuestions() async {
    final data = await fetchGlFeedbackData();
    return asMapList(data['feedbackQuestions']);
  }

  /// `POST /api/Student/SaveGLFeedbackResponse` body
  /// `{masterId: lecture.id, glFeedbackResponses: [{qId, response}]}` →
  /// `{message}` (`3927.…js`).
  Future<dynamic> _postGlFeedback({
    required String masterId,
    required List<Map<String, String>> responses,
  }) =>
      _mobilePost(
        '/api/Student/SaveGLFeedbackResponse',
        body: {'masterId': masterId, 'glFeedbackResponses': responses},
      );

  /// Legacy message-only accessor; never fabricates a default success string.
  Future<String> submitGlFeedback({
    required String masterId,
    required List<Map<String, String>> responses,
  }) async {
    final data = await _postGlFeedback(
      masterId: masterId,
      responses: responses,
    );
    return parseMessagePayload(data).message;
  }

  /// Structured outcome classification for GL feedback submission.
  Future<SubmissionOutcome> submitGlFeedbackOutcome({
    required String masterId,
    required List<Map<String, String>> responses,
  }) async {
    final data = await _postGlFeedback(
      masterId: masterId,
      responses: responses,
    );
    return classifyEngagementResponse(
      data,
      successMessage: kGlFeedbackSuccessMessage,
      rejectionFallback: kGlFeedbackRejectionMessage,
      uncertainMessage: kGlFeedbackUncertainMessage,
    );
  }

  /// `POST /SaveStudentFeedback` (UMS) — body is a JSON string:
  /// `{ScheduleId, QId1, Rating1, QId2, Rating2, QId3, Rating3, Remarks,
  ///   RegNo, AccessToken, DeviceId}` (`2873.…js`).
  /// Response `{ReturnValue}` (> 0 = saved).
  Future<dynamic> _postStudentFeedback({
    required String scheduleId,
    required String qId1,
    required String rating1,
    required String qId2,
    required String rating2,
    required String qId3,
    required String rating3,
    required String remarks,
  }) async {
    final body = {
      'ScheduleId': scheduleId,
      'QId1': qId1,
      'Rating1': rating1,
      'QId2': qId2,
      'Rating2': rating2,
      'QId3': qId3,
      'Rating3': rating3,
      'Remarks': remarks,
      'RegNo': await _api.userId,
      'AccessToken': await _api.token,
      'DeviceId': await _api.deviceId,
    };
    return _api.post(
      '/SaveStudentFeedback',
      order: ParamOrder.none,
      data: jsonEncode(body),
      policy: RequestPolicy.mutation,
    );
  }

  /// Returns the documented numeric `ReturnValue` (`> 0` = saved), or `null`
  /// when the field is missing/malformed so callers do not collapse it to `0`.
  Future<int?> submitStudentFeedback({
    required String scheduleId,
    required String qId1,
    required String rating1,
    required String qId2,
    required String rating2,
    required String qId3,
    required String rating3,
    String remarks = '',
  }) async {
    final data = await _postStudentFeedback(
      scheduleId: scheduleId,
      qId1: qId1,
      rating1: rating1,
      qId2: qId2,
      rating2: rating2,
      qId3: qId3,
      rating3: rating3,
      remarks: remarks,
    );
    return parseStrictInt(asMap(data)?['ReturnValue']);
  }

  /// Structured outcome classification for student feedback using the
  /// documented numeric `ReturnValue > 0` success contract.
  Future<SubmissionOutcome> submitStudentFeedbackOutcome({
    required String scheduleId,
    required String qId1,
    required String rating1,
    required String qId2,
    required String rating2,
    required String qId3,
    required String rating3,
    String remarks = '',
  }) async {
    final data = await _postStudentFeedback(
      scheduleId: scheduleId,
      qId1: qId1,
      rating1: rating1,
      qId2: qId2,
      rating2: rating2,
      qId3: qId3,
      rating3: rating3,
      remarks: remarks,
    );
    final numericValue = parseStrictInt(asMap(data)?['ReturnValue']);
    return classifyNumericSuccessResponse(
      data,
      numericValue: numericValue,
      successMessage: kStudentFeedbackSuccessMessage,
      rejectionFallback: kStudentFeedbackRejectionMessage,
      uncertainMessage: kStudentFeedbackUncertainMessage,
    );
  }

  /// `GET /api/LTFeedback/ListQuestions`
  Future<List<Map<String, dynamic>>> fetchLtFeedbackQuestions() => _cachedRows(
        'feedback_lt',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/LTFeedback/ListQuestions',
          policy: RequestPolicy.safeRead,
        ),
      );

  /// `GET /GetStudentFeedbackData/{userId}/{token}/{deviceId}` →
  /// `{Questions: [...], Schedule: ...}`.
  Future<StudentFeedbackData> fetchStudentFeedback({
    bool forceRefresh = false,
  }) async {
    final key = await _api.cacheKey('student_feedback');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return StudentFeedbackData.fromJson(hit);
    }
    final data = await _api.get(
      '/GetStudentFeedbackData',
      order: ParamOrder.userIdTokenDeviceId,
      policy: RequestPolicy.safeRead,
    );
    await _cache.set(key, data, ttl: CacheService.generalTTL);
    return StudentFeedbackData.fromJson(data);
  }

  /// `GET /api/Student/GetQuestionCluesByReg`
  Future<List<Map<String, dynamic>>> fetchTdClues({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'td_clues',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/Student/GetQuestionCluesByReg',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `POST /api/Student/SaveTdresult` body `{clueID, answer}` → `{message}`
  /// (`381.…js`).
  Future<dynamic> _postTdAnswer({
    required String clueId,
    required String answer,
  }) =>
      _mobilePost(
        '/api/Student/SaveTdresult',
        body: {'clueID': clueId, 'answer': answer},
      );

  /// Legacy message-only accessor; never fabricates a default success string.
  Future<String> submitTdAnswer({
    required String clueId,
    required String answer,
  }) async {
    final data = await _postTdAnswer(clueId: clueId, answer: answer);
    return parseMessagePayload(data).message;
  }

  /// Structured outcome classification for TD clue answer submission.
  Future<SubmissionOutcome> submitTdAnswerOutcome({
    required String clueId,
    required String answer,
  }) async {
    final data = await _postTdAnswer(clueId: clueId, answer: answer);
    return classifyEngagementResponse(
      data,
      successMessage: kTdSuccessMessage,
      rejectionFallback: kTdRejectionMessage,
      uncertainMessage: kTdUncertainMessage,
    );
  }

  /// `POST /api/Student/AddOdlFeedbackResponse` body
  /// `{odlFeedbackResponsesDetail: [{questionId, response, remarks,
  /// deviceType}]}` → `{message, status}` (`8759.…js`).
  Future<dynamic> _postOdlFeedback({
    required List<Map<String, dynamic>> responses,
    required String deviceType,
  }) {
    final dev = deviceType.isNotEmpty
        ? deviceType
        : (Platform.isAndroid ? 'android' : (Platform.isIOS ? 'ios' : 'web'));
    return _mobilePost(
      '/api/Student/AddOdlFeedbackResponse',
      body: {
        'odlFeedbackResponsesDetail': [
          for (final r in responses)
            {
              'questionId': r['questionId'],
              'response': r['response'],
              'remarks': r['remarks'] ?? '',
              'deviceType': r['deviceType'] ?? dev,
            },
        ],
      },
    );
  }

  /// Legacy structured accessor; `ok` is `null` when the response does not
  /// contain a recognised status flag (never collapsed to `false`/success).
  Future<({String message, bool? ok})> submitOdlFeedback({
    required List<Map<String, dynamic>> responses,
    String deviceType = '',
  }) async {
    final data = await _postOdlFeedback(
      responses: responses,
      deviceType: deviceType,
    );
    final parsed = parseStatusPayload(data);
    return (message: parsed.message, ok: parsed.ok);
  }

  /// Structured outcome classification for ODL feedback (`{message, status}`).
  Future<SubmissionOutcome> submitOdlFeedbackOutcome({
    required List<Map<String, dynamic>> responses,
    String deviceType = '',
  }) async {
    final data = await _postOdlFeedback(
      responses: responses,
      deviceType: deviceType,
    );
    return classifyEngagementResponse(
      data,
      successMessage: kOdlSuccessMessage,
      rejectionFallback: kOdlRejectionMessage,
      uncertainMessage: kOdlUncertainMessage,
    );
  }

  // ── Feedback by reference number (DSR) ────────────────────────────────────

  /// `GET /api/Student/GetStudentRefDsr` → `{item1: [{name,
  /// registerationNumber, progname, refNo, request_Date, completion,
  /// concernDept, …}]}` (`6502.…js`).
  Future<List<Map<String, dynamic>>> fetchRefFeedbackList({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'ref_feedback_list',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/Student/GetStudentRefDsr',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `GET /api/Student/GetStudentrefDetailsDsr?RefNo={refNo}` →
  /// `{item1: [{refNo, …}]}`.
  Future<List<Map<String, dynamic>>> fetchRefFeedbackDetails(
    String refNo,
  ) async {
    final data = await _mobileGet(
      '/api/Student/GetStudentrefDetailsDsr',
      queryParameters: {'RefNo': refNo},
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `POST /api/Student/UpdateFileRefdetailsDsr` (Bearer) body
  /// `{rating, help, studentRemarks, refNo}` → `{message}` (`6502.…js`).
  Future<dynamic> _postRefFeedback({
    required String refNo,
    required int rating,
    required String help,
    required String remarks,
  }) =>
      _mobilePost(
        '/api/Student/UpdateFileRefdetailsDsr',
        body: {
          'rating': rating.toString(),
          'help': help,
          'studentRemarks': remarks,
          'refNo': refNo,
        },
      );

  /// Legacy message-only accessor; never fabricates a default success string.
  Future<String> submitRefFeedback({
    required String refNo,
    required int rating,
    required String help,
    required String remarks,
  }) async {
    final data = await _postRefFeedback(
      refNo: refNo,
      rating: rating,
      help: help,
      remarks: remarks,
    );
    return parseMessagePayload(data).message;
  }

  /// Structured outcome classification for reference feedback submission.
  Future<SubmissionOutcome> submitRefFeedbackOutcome({
    required String refNo,
    required int rating,
    required String help,
    required String remarks,
  }) async {
    final data = await _postRefFeedback(
      refNo: refNo,
      rating: rating,
      help: help,
      remarks: remarks,
    );
    return classifyEngagementResponse(
      data,
      successMessage: kRefSuccessMessage,
      rejectionFallback: kRefRejectionMessage,
      uncertainMessage: kRefUncertainMessage,
    );
  }

  // ── BackToBasics / BackToBasics tests ─────────────────────────────────────

  /// `GET /api/BackToBasics/GetAllTopicsListByLoginUser` (or
  /// `/GetArchievedTopicsListByLoginUser`) → `{item1: [{topicID,
  /// topicDescription, topicDate, link, tip, isAttempt, topicRead}]}`
  /// (`7186.…js`).
  Future<List<Map<String, dynamic>>> fetchBasicsTopics({
    bool archived = false,
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'basics_topics_$archived',
        CacheService.generalTTL,
        () => _mobileGet(
          archived
              ? '/api/BackToBasics/GetArchievedTopicsListByLoginUser'
              : '/api/BackToBasics/GetAllTopicsListByLoginUser',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `POST /api/BackToBasics/MarkTopicAsRead?TopicId={id}` body `{}`.
  Future<dynamic> markBasicsTopicRead(String topicId) => _mobilePost(
        '/api/BackToBasics/MarkTopicAsRead?TopicId=${Uri.encodeComponent(topicId)}',
        body: const <String, dynamic>{},
      );

  /// Structured outcome classification for the supplementary mark-read call.
  Future<SubmissionOutcome> markBasicsTopicReadOutcome(String topicId) async {
    final data = await markBasicsTopicRead(topicId);
    return classifyEngagementResponse(
      data,
      successMessage: kMarkReadSuccessMessage,
      rejectionFallback: kMarkReadRejectionMessage,
      uncertainMessage: kMarkReadUncertainMessage,
    );
  }

  /// `GET /api/BackToBasics/GetBackToBasicsGetTestDtails` →
  /// `{item1: [{testId, testName, testTime, numberOfQuestions, startDateTime,
  /// endDateTime, canStart, attemptMessage}]}` (`1838.…js`).
  Future<List<Map<String, dynamic>>> fetchBasicsTests({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'basics_tests',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/BackToBasics/GetBackToBasicsGetTestDtails',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `GET /api/BackToBasics/GetBackToBasicsValidateTestKey?TestKey={key}`.
  Future<dynamic> validateBasicsTestKey(String key) => _mobileGet(
        '/api/BackToBasics/GetBackToBasicsValidateTestKey?TestKey=${Uri.encodeComponent(key)}',
        // Side-effecting GET: validates a test key; never retry.
        policy: RequestPolicy.noRetry,
      );

  /// Structured conservative classification for the undocumented key
  /// validation response.
  Future<SubmissionOutcome> validateBasicsTestKeyOutcome(String key) async {
    final data = await validateBasicsTestKey(key);
    return classifyBasicsTestKeyResponse(
      data,
      successMessage: 'Test key validated',
      rejectionFallback: 'Invalid test key',
      uncertainMessage: "We couldn't confirm the test key. Please try again.",
    );
  }

  /// `GET /api/BackToBasics/GetBackToBasicsGetTestQuestions?TestID={id}` →
  /// `{item1: [{questionId, questionDescription, Options / optionsList:
  /// {Options: [{OptionId, OptionDescription}]}}]}` (`4775.…js`).
  Future<List<Map<String, dynamic>>> fetchBasicsTestQuestions(
    String testId,
  ) async {
    final data = await _mobileGet(
      '/api/BackToBasics/GetBackToBasicsGetTestQuestions?TestID=${Uri.encodeComponent(testId)}',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `POST /api/BackToBasics/BackToBasicsSubmitTestResponse` body
  /// `{TestID, TimeRemaiing, QuestionList: [{questionId, optionId}]}` →
  /// `{item1: [{returnMessage, isSubmitted}]}`.
  Future<dynamic> _postBasicsTest({
    required String testId,
    required String timeRemaining,
    required List<Map<String, dynamic>> answers,
  }) =>
      _mobilePost(
        '/api/BackToBasics/BackToBasicsSubmitTestResponse',
        body: {
          'TestID': testId,
          'TimeRemaiing': timeRemaining,
          'QuestionList': answers,
        },
      );

  /// Documented response `{item1: [{returnMessage, isSubmitted}]}`. The
  /// `submitted` flag is `null` when missing/malformed, never collapsed to
  /// `false`; `message` is never defaulted to a success string.
  Future<({String message, bool? submitted})> submitBasicsTest({
    required String testId,
    required String timeRemaining,
    required List<Map<String, dynamic>> answers,
  }) async {
    final data = await _postBasicsTest(
      testId: testId,
      timeRemaining: timeRemaining,
      answers: answers,
    );
    final parsed = parseBasicsAttemptPayload(data);
    return (message: parsed.message, submitted: parsed.submitted);
  }

  /// Structured outcome classification for timed BackToBasics test submission.
  Future<SubmissionOutcome> submitBasicsTestOutcome({
    required String testId,
    required String timeRemaining,
    required List<Map<String, dynamic>> answers,
  }) async {
    final data = await _postBasicsTest(
      testId: testId,
      timeRemaining: timeRemaining,
      answers: answers,
    );
    return classifyBasicsAttemptResponse(
      data,
      successMessage: kBasicsTestSuccessMessage,
      rejectionMessage: kBasicsTestRejectionMessage,
      uncertainMessage: kBasicsTestUncertainMessage,
    );
  }

  /// `GET /api/BackToBasics/GetBackToBasicsTopicQuestions?TopicID={id}` →
  /// `{item1: [{questionId, questionDescription, optionsList: {Options:
  /// [{OptionId, OptionDescription}]}}]}` (`2896.…js`).
  Future<List<Map<String, dynamic>>> fetchBasicsTopicQuestions(
    String topicId,
  ) async {
    final data = await _mobileGet(
      '/api/BackToBasics/GetBackToBasicsTopicQuestions?TopicID=${Uri.encodeComponent(topicId)}',
      policy: RequestPolicy.safeRead,
    );
    return CampusService.rowsOf(data);
  }

  /// `POST /api/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt` body
  /// `{topicID, questionList: [{QuestionId, OptionId}]}` →
  /// `{item1: [{returnMessage, isSubmitted}]}`.
  Future<dynamic> _postBasicsTopicAttempt({
    required String topicId,
    required List<Map<String, dynamic>> answers,
  }) =>
      _mobilePost(
        '/api/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt',
        body: {'topicID': topicId, 'questionList': answers},
      );

  /// Documented response `{item1: [{returnMessage, isSubmitted}]}`. The
  /// `submitted` flag is `null` when missing/malformed, never collapsed to
  /// `false`; `message` is never defaulted to a success string.
  Future<({String message, bool? submitted})> submitBasicsTopicAttempt({
    required String topicId,
    required List<Map<String, dynamic>> answers,
  }) async {
    final data = await _postBasicsTopicAttempt(
      topicId: topicId,
      answers: answers,
    );
    final parsed = parseBasicsAttemptPayload(data);
    return (message: parsed.message, submitted: parsed.submitted);
  }

  /// Structured outcome classification for BackToBasics topic attempt.
  Future<SubmissionOutcome> submitBasicsTopicAttemptOutcome({
    required String topicId,
    required List<Map<String, dynamic>> answers,
  }) async {
    final data = await _postBasicsTopicAttempt(
      topicId: topicId,
      answers: answers,
    );
    return classifyBasicsAttemptResponse(
      data,
      successMessage: kBasicsTopicSuccessMessage,
      rejectionMessage: kBasicsTopicRejectionMessage,
      uncertainMessage: kBasicsTopicUncertainMessage,
    );
  }

  /// `GET /api/BackToBasics/GetBackToBasicsGetTopicQuestionAttemptSummary?TopicID={id}`
  /// → `{summary: {totalAttempted, rightAttempt}}` + extras.
  Future<Map<String, dynamic>> fetchBasicsTopicSummary(String topicId) async {
    final data = await _mobileGet(
      '/api/BackToBasics/GetBackToBasicsGetTopicQuestionAttemptSummary?TopicID=${Uri.encodeComponent(topicId)}',
      policy: RequestPolicy.safeRead,
    );
    return asMap(data) ?? <String, dynamic>{};
  }

  /// `GET /api/Student/Holidays` → `{item1: [{holiday, holidayDate}]}`.
  Future<List<Map<String, dynamic>>> fetchHolidays({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'holidays',
        CacheService.generalTTL,
        () =>
            _mobileGet('/api/Student/Holidays', policy: RequestPolicy.safeRead),
        forceRefresh: forceRefresh,
      );

  // ── SDC feedback ──────────────────────────────────────────────────────────

  /// `GET /api/Student/GetSDCCourses` → `{item1: [{courseCode, courseName, …}]}`
  /// (`3724.…js`).
  Future<List<Map<String, dynamic>>> fetchSdcCourses({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'sdc_courses',
        CacheService.generalTTL,
        () => _mobileGet(
          '/api/Student/GetSDCCourses',
          policy: RequestPolicy.safeRead,
        ),
        forceRefresh: forceRefresh,
      );

  /// `GET /api/Student/GetQuestion` → `{item1: [{pid, description}]}`.
  /// Special pids: `1305` (overall outcome select), `100000` (free-text).
  Future<List<Map<String, dynamic>>> fetchSdcQuestions({
    bool forceRefresh = false,
  }) =>
      _cachedRows(
        'sdc_questions',
        CacheService.generalTTL,
        () => _mobileGet('/api/Student/GetQuestion',
            policy: RequestPolicy.safeRead),
        forceRefresh: forceRefresh,
      );

  /// `POST /api/Student/SaveSDCFeedBack` body `{CourseCode, ClassDate,
  /// XmlData: [{QId, Response}]}` → `{message, status}` (`3724.…js`).
  Future<dynamic> _postSdcFeedback({
    required String courseCode,
    required String classDate,
    required List<Map<String, String>> xmlData,
  }) =>
      _mobilePost(
        '/api/Student/SaveSDCFeedBack',
        body: {
          'CourseCode': courseCode,
          'ClassDate': classDate,
          'XmlData': xmlData,
        },
      );

  /// Legacy structured accessor; `ok` is `null` when the response does not
  /// contain a recognised status flag (never collapsed to `false`/success).
  Future<({String message, bool? ok})> submitSdcFeedback({
    required String courseCode,
    required String classDate,
    required List<Map<String, String>> xmlData,
  }) async {
    final data = await _postSdcFeedback(
      courseCode: courseCode,
      classDate: classDate,
      xmlData: xmlData,
    );
    final parsed = parseStatusPayload(data);
    return (message: parsed.message, ok: parsed.ok);
  }

  /// Structured outcome classification for SDC feedback (`{message, status}`).
  Future<SubmissionOutcome> submitSdcFeedbackOutcome({
    required String courseCode,
    required String classDate,
    required List<Map<String, String>> xmlData,
  }) async {
    final data = await _postSdcFeedback(
      courseCode: courseCode,
      classDate: classDate,
      xmlData: xmlData,
    );
    return classifyEngagementResponse(
      data,
      successMessage: kSdcSuccessMessage,
      rejectionFallback: kSdcRejectionMessage,
      uncertainMessage: kSdcUncertainMessage,
    );
  }
}
