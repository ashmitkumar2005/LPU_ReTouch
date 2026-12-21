import '../models/campus_models.dart';
import '../models/model_utils.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'cache_service.dart';

/// Phase D campus APIs — library, hostel/leave, placement, transport,
/// doctor appointment, visitor pass, no-dues, inventory, certificates,
/// mess and laundry.
class CampusService {
  CampusService._();
  static final CampusService _instance = CampusService._();
  factory CampusService() => _instance;

  final ApiClient _api = ApiClient();
  final CacheService _cache = CacheService();

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<String> _bearer() async {
    final b = await AuthService().fetchBearerToken();
    if (b == null) throw const ApiException('Could not obtain mobile API token');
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

  /// Normalises `[...]`, `{item1: [...]}`, `{<first key>: [...]}` or `{...}`.
  static List<Map<String, dynamic>> rowsOf(dynamic data) {
    if (data is List) return cleanRows(data);
    if (data is Map) {
      if (data['item1'] is List) return cleanRows(data['item1']);
      for (final v in data.values) {
        if (v is List) return cleanRows(v);
      }
      return [asMap(data)!];
    }
    return const [];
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
    final rows = rowsOf(await fetchRaw());
    await _cache.set(key, rows, ttl: ttl);
    return rows;
  }

  // ── Library ───────────────────────────────────────────────────────────────

  /// `GET /GetLibraryLocation/{token}/{deviceId}/{userId}` (raw object).
  Future<dynamic> fetchLibraryLocation({bool forceRefresh = false}) async {
    final key = await _api.cacheKey('library_location');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return hit;
    }
    final data = await _api.get('/GetLibraryLocation',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    await _cache.set(key, data, ttl: CacheService.libraryTTL);
    return data;
  }

  /// `GET /GetLibraryBookSearch/{token}/{deviceId}/{userId}/{library}/{title}/{author}`
  Future<List<LibraryBook>> searchLibraryBooks({
    String library = 'ALL',
    String title = '-',
    String author = '-',
  }) async {
    final data = await _api.get(
      '/GetLibraryBookSearch',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix:
          '/${Uri.encodeComponent(library)}/${Uri.encodeComponent(title.isEmpty ? '-' : title)}/${Uri.encodeComponent(author.isEmpty ? '-' : author)}',
      policy: RequestPolicy.safeRead,
    );
    return rowsOf(data).map(LibraryBook.fromJson).toList();
  }

  /// `GET /GetLibraryBookDetail/{token}/{deviceId}/{userId}/{titleId}/{library}`
  Future<dynamic> fetchBookStatus({required String titleId, required String library}) {
    return _api.get(
      '/GetLibraryBookDetail',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(titleId)}/${Uri.encodeComponent(library)}',
      policy: RequestPolicy.safeRead,
    );
  }

  /// `GET /GetUserLibraryBook/{token}/{deviceId}/{userId}` → issued books.
  Future<List<IssuedBook>> fetchIssuedBooks({bool forceRefresh = false}) {
    return _cachedRows(
      'library_issued',
      CacheService.libraryTTL,
      () => _api.get('/GetUserLibraryBook',
          order: ParamOrder.tokenDeviceIdUserId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(IssuedBook.fromJson).toList());
  }

  /// mobileapi `GET /api/Student/GetLibraryData` → `{LibraryData: [...]}`.
  Future<List<LibraryDataBook>> fetchLibraryData({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetLibraryData',
        cacheName: 'library_data',
        forceRefresh: forceRefresh,
        ttl: CacheService.libraryTTL,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(LibraryDataBook.fromJson).toList();
  }

  // ── Hostel / leave (mobileapi, Bearer) ────────────────────────────────────

  /// `GET /api/HL/GetLeaveBalance/1` (casual) or `/3` (night) → `item1[0]`.
  Future<LeaveBalanceInfo?> fetchLeaveBalance({bool night = false, bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/HL/GetLeaveBalance/${night ? 3 : 1}',
        cacheName: 'leave_balance_$night',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    final rows = rowsOf(data);
    if (rows.isEmpty) return null;
    return LeaveBalanceInfo.fromJson(rows.first);
  }

  /// `GET /api/HL/GetLeaveRecord`
  Future<List<LeaveRecord>> fetchLeaveRecords({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/HL/GetLeaveRecord',
        cacheName: 'leave_records',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(LeaveRecord.fromJson).toList();
  }

  /// `GET /api/HL/GetLeaveType`
  Future<List<Map<String, dynamic>>> fetchLeaveTypes({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/HL/GetLeaveType',
        cacheName: 'leave_types',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data);
  }

  /// `GET /api/HL/GetReasonType/{leaveTypeId}`
  Future<List<Map<String, dynamic>>> fetchLeaveReasonTypes(String leaveTypeId) async {
    final data = await _mobileGet(
        '/api/HL/GetReasonType/${Uri.encodeComponent(leaveTypeId)}',
        policy: RequestPolicy.safeRead);
    return rowsOf(data);
  }

  /// `GET /api/HL/GetLeaveTypeDates/{leaveTypeId}`
  Future<dynamic> fetchLeaveTypeDates(String leaveTypeId) {
    return _mobileGet('/api/HL/GetLeaveTypeDates/${Uri.encodeComponent(leaveTypeId)}',
        policy: RequestPolicy.safeRead);
  }

  /// `GET /api/HL/GetLeaveGateStatus?leavetypeid={id}`
  Future<dynamic> fetchLeaveGateStatus(String leaveTypeId) {
    return _mobileGet('/api/HL/GetLeaveGateStatus',
        queryParameters: {'leavetypeid': leaveTypeId},
        policy: RequestPolicy.safeRead);
  }

  /// `GET /api/HL/GetStudentInfo`
  Future<dynamic> fetchLeaveStudentInfo() => _mobileGet('/api/HL/GetStudentInfo',
      policy: RequestPolicy.safeRead);

  /// `GET /api/HL/GenerateLeaveOTP`
  Future<dynamic> generateLeaveOTP() => _mobileGet(
      '/api/HL/GenerateLeaveOTP',
      // Side-effecting GET: generates an OTP and must never be retried.
      policy: RequestPolicy.noRetry);

  /// `GET /api/HL/ValidateLeaveOTP/{otp}`
  Future<dynamic> validateLeaveOTP(String otp) => _mobileGet(
      '/api/HL/ValidateLeaveOTP/${Uri.encodeComponent(otp)}',
      // Side-effecting GET: validates/consumes an OTP; never retry.
      policy: RequestPolicy.noRetry);

  /// `POST /api/HL/InsertLeaveApplication` (body supplied by caller).
  Future<dynamic> insertLeaveApplication(Map<String, dynamic> body) =>
      _mobilePost('/api/HL/InsertLeaveApplication', body: body);

  /// `GET /api/Student/GetHostelAtt` → hostel attendance rows.
  Future<List<HostelAttendanceRow>> fetchHostelAttendance({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetHostelAtt',
        cacheName: 'hostel_attendance',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(HostelAttendanceRow.fromJson).toList();
  }

  // ── Placement ─────────────────────────────────────────────────────────────

  /// `GET /GetPlacementDetails/{userId}/{token}/{deviceId}`
  Future<List<PlacementDrive>> fetchUpcomingDrives({bool forceRefresh = false}) {
    return _cachedRows(
      'placement_upcoming',
      CacheService.placementTTL,
      () => _api.get('/GetPlacementDetails',
          order: ParamOrder.userIdTokenDeviceId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(PlacementDrive.fromJson).toList());
  }

  /// `GET /GetDrivesandRounds/{token}/{deviceId}/{userId}` — each row has
  /// `DriveCode` + `Rounds[{RoundName, ...}]`; returned raw.
  Future<List<Map<String, dynamic>>> fetchDriveRounds({bool forceRefresh = false}) {
    return _cachedRows(
      'placement_drive_rounds',
      CacheService.placementTTL,
      () => _api.get('/GetDrivesandRounds',
          order: ParamOrder.tokenDeviceIdUserId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetRecentDrives/{userId}/{token}/{deviceId}`
  Future<List<PlacementDrive>> fetchRecentDrives({bool forceRefresh = false}) {
    return _cachedRows(
      'placement_recent',
      CacheService.placementTTL,
      () => _api.get('/GetRecentDrives',
          order: ParamOrder.userIdTokenDeviceId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(PlacementDrive.fromJson).toList());
  }

  /// `GET /GetDriveResult/{userId}/{token}/{deviceId}`
  Future<List<PlacementDrive>> fetchDriveResult({bool forceRefresh = false}) {
    return _cachedRows(
      'placement_result',
      CacheService.placementTTL,
      () => _api.get('/GetDriveResult',
          order: ParamOrder.userIdTokenDeviceId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(PlacementDrive.fromJson).toList());
  }

  /// `GET /GetPlacementSelectionStatus/{token}/{deviceId}/{userId}`
  Future<List<Map<String, dynamic>>> fetchSelectionStatus({bool forceRefresh = false}) {
    return _cachedRows(
      'placement_selection',
      CacheService.placementTTL,
      () => _api.get('/GetPlacementSelectionStatus',
          order: ParamOrder.tokenDeviceIdUserId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetPreviousRounds/{token}/{deviceId}/{userId}/{driveId}/{roundId}`
  Future<List<Map<String, dynamic>>> fetchPreviousRounds(String driveId, String roundId) async {
    final data = await _api.get(
      '/GetPreviousRounds',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(driveId)}/${Uri.encodeComponent(roundId)}',
      policy: RequestPolicy.safeRead,
    );
    return rowsOf(data);
  }

  /// mobileapi `GET /api/Student/GetDriveSummaryAll`
  Future<List<DriveSummaryRow>> fetchDriveSummaryAll({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetDriveSummaryAll',
        cacheName: 'drive_summary_all',
        forceRefresh: forceRefresh,
        ttl: CacheService.placementTTL,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(DriveSummaryRow.fromJson).toList();
  }

  /// mobileapi `GET /api/Student/GetDriveSummaryTotal`
  Future<dynamic> fetchDriveSummaryTotal({bool forceRefresh = false}) =>
      _mobileGet('/api/Student/GetDriveSummaryTotal',
          cacheName: 'drive_summary_total',
          forceRefresh: forceRefresh,
          ttl: CacheService.placementTTL,
          policy: RequestPolicy.safeRead);

  // ── Transport (mobileapi, Bearer) ─────────────────────────────────────────

  /// `GET /api/Student/GetBusRoutes` → `{item1: [...]}`
  Future<List<BusRoute>> fetchBusRoutes({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetBusRoutes',
        cacheName: 'bus_routes',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(BusRoute.fromJson).toList();
  }

  /// `GET /api/Student/GetPickUpPoint/{routeId}` → `{item1: [...]}`
  Future<List<PickupPoint>> fetchPickupPoints(String routeId) async {
    final data = await _mobileGet(
        '/api/Student/GetPickUpPoint/${Uri.encodeComponent(routeId)}',
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(PickupPoint.fromJson).toList();
  }

  /// `GET /api/Student/GetTransportSession` → `{item1: [...]}`
  Future<List<TransportSessionInfo>> fetchTransportSessions({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetTransportSession',
        cacheName: 'transport_sessions',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(TransportSessionInfo.fromJson).toList();
  }

  // ── Doctor appointment ────────────────────────────────────────────────────

  /// `GET /GetDoctors/{token}/{deviceId}/{userId}`
  Future<List<Doctor>> fetchDoctors({bool forceRefresh = false}) {
    return _cachedRows(
      'doctors',
      CacheService.generalTTL,
      () => _api.get('/GetDoctors',
          order: ParamOrder.tokenDeviceIdUserId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(Doctor.fromJson).toList());
  }

  /// `GET /GetDoctorData/{token}/{deviceId}/{userId}/{doctorId}/{date}`
  /// where `date` is `M-D-YYYY` (official format).
  Future<List<DoctorSlot>> fetchDoctorSlots({
    required String doctorId,
    required DateTime date,
  }) async {
    final d = '${date.month}-${date.day}-${date.year}';
    final data = await _api.get(
      '/GetDoctorData',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(doctorId)}/${Uri.encodeComponent(d)}',
      policy: RequestPolicy.safeRead,
    );
    return rowsOf(data).map(DoctorSlot.fromJson).toList();
  }

  /// `POST /SaveAppointment` body
  /// `{AccessToken, deviceId, LoginName, Name, DoctorName, SelectedDate,
  ///   DoctorId, SelectedSlot, Description}`.
  Future<dynamic> saveAppointment({
    required String userName,
    required String doctorName,
    required String selectedDate,
    required String doctorId,
    required String selectedSlot,
    required String description,
  }) async {
    return _api.post('/SaveAppointment',
        order: ParamOrder.none,
        policy: RequestPolicy.mutation,
        data: {
      'AccessToken': await _api.token,
      'deviceId': await _api.deviceId,
      'LoginName': await _api.userId,
      'Name': userName,
      'DoctorName': doctorName,
      'SelectedDate': selectedDate,
      'DoctorId': doctorId,
      'SelectedSlot': selectedSlot,
      'Description': description,
    });
  }

  // ── Visitor gate pass ─────────────────────────────────────────────────────

  /// `GET /GetVisitorPassCategory/{token}/{deviceId}/{userId}/{loginType}`
  Future<List<Map<String, dynamic>>> fetchVisitorCategories({String loginType = 'S'}) async {
    final data = await _api.get(
      '/GetVisitorPassCategory',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(loginType)}',
      policy: RequestPolicy.safeRead,
    );
    return rowsOf(data);
  }

  /// `GET /GetVisitorPassSubCategory/{token}/{deviceId}/{userId}/{categoryId}`
  Future<List<Map<String, dynamic>>> fetchVisitorSubCategories(String categoryId) async {
    final data = await _api.get(
      '/GetVisitorPassSubCategory',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(categoryId)}',
      policy: RequestPolicy.safeRead,
    );
    return rowsOf(data);
  }

  /// `GET /GetVisitorPassListing/{userId}/{token}/{deviceId}`
  Future<List<VisitorPassRow>> fetchVisitorPasses({bool forceRefresh = false}) {
    return _cachedRows(
      'visitor_passes',
      CacheService.generalTTL,
      () => _api.get('/GetVisitorPassListing',
          order: ParamOrder.userIdTokenDeviceId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(VisitorPassRow.fromJson).toList());
  }

  /// `POST /SaveVisitorGatePassRequest` (body = gatepass data map).
  Future<dynamic> saveVisitorPass(Map<String, dynamic> data) => _api.post(
      '/SaveVisitorGatePassRequest',
      order: ParamOrder.none,
      data: data,
      policy: RequestPolicy.mutation);

  /// `POST /UpdateVisitorPass` body
  /// `{AccessToken, deviceId, LoginName, VisitorID, Action: "C"}`.
  Future<dynamic> cancelVisitorPass(String visitorId) async {
    return _api.post('/UpdateVisitorPass',
        order: ParamOrder.none,
        policy: RequestPolicy.mutation,
        data: {
      'AccessToken': await _api.token,
      'deviceId': await _api.deviceId,
      'LoginName': await _api.userId,
      'VisitorID': visitorId,
      'Action': 'C',
    });
  }

  // ── No dues ───────────────────────────────────────────────────────────────

  /// `GET /GetStudentNoDues/{userId}/{token}/{deviceId}` → `{NoDueId: [...]}`
  /// (elements may be scalar ids or objects; both are normalised to maps).
  Future<List<Map<String, dynamic>>> fetchNoDuesList({bool forceRefresh = false}) async {
    final key = await _api.cacheKey('no_dues_list');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return asMapList(hit);
    }
    final data = await _api.get('/GetStudentNoDues',
        order: ParamOrder.userIdTokenDeviceId, policy: RequestPolicy.safeRead);
    List<Map<String, dynamic>> rows = const [];
    if (data is List) {
      rows = data
          .map((e) => e is Map ? asMap(e)! : <String, dynamic>{'NoDueId': e.toString()})
          .toList();
    } else if (data is Map) {
      final v = data['NoDueId'] ?? data['NoDueID'] ?? data['noDueId'];
      if (v is List) {
        rows = v
            .map((e) => e is Map ? asMap(e)! : <String, dynamic>{'NoDueId': e.toString()})
            .toList();
      } else {
        rows = rowsOf(data);
      }
    }
    await _cache.set(key, rows, ttl: CacheService.generalTTL);
    return rows;
  }

  /// `GET /GetStudentNoDueDetails/{token}/{deviceId}/{userId}/{noDueId}`
  Future<NoDueDetail?> fetchNoDueDetail(String noDueId) async {
    final data = await _api.get(
      '/GetStudentNoDueDetails',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix: '/${Uri.encodeComponent(noDueId)}',
      policy: RequestPolicy.safeRead,
    );
    final map = data is List && data.isNotEmpty ? asMap(data.first) : asMap(data);
    if (map == null) return null;
    return NoDueDetail.fromJson(map);
  }

  // ── Inventory ─────────────────────────────────────────────────────────────

  /// `GET /GetInventoryReport/{token}/{deviceId}/{userId}`
  Future<List<InventoryItem>> fetchInventory({bool forceRefresh = false}) {
    return _cachedRows(
      'inventory',
      CacheService.generalTTL,
      () => _api.get('/GetInventoryReport',
          order: ParamOrder.tokenDeviceIdUserId,
          policy: RequestPolicy.safeRead),
      forceRefresh: forceRefresh,
    ).then((rows) => rows.map(InventoryItem.fromJson).toList());
  }

  // ── Certificates ──────────────────────────────────────────────────────────

  /// `GET /GetCertificateRequest/{token}/{deviceId}/{userId}` →
  /// `{user: {...}, Grades: [...], GradeCount, Defaulters: [...]}`.
  Future<Map<String, dynamic>?> fetchCertificateRequests({bool forceRefresh = false}) async {
    final key = await _api.cacheKey('certificate_requests');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return asMap(hit);
    }
    final data = await _api.get('/GetCertificateRequest',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    final map = asMap(data);
    if (map != null) await _cache.set(key, map, ttl: CacheService.generalTTL);
    return map;
  }

  // ── Mess / laundry (mobileapi, Bearer) ────────────────────────────────────

  /// `GET /api/Mess/GetMeals`
  Future<List<Map<String, dynamic>>> fetchMeals({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Mess/GetMeals',
        cacheName: 'mess_meals',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data);
  }

  /// `GET /api/Mess/Log`
  Future<List<Map<String, dynamic>>> fetchMessHistory({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Mess/Log',
        cacheName: 'mess_log',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data);
  }

  /// `GET /api/Vendor/GetLaundryItem`
  Future<List<Map<String, dynamic>>> fetchLaundryItems({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Vendor/GetLaundryItem',
        cacheName: 'laundry_items',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data);
  }

  /// `POST /api/Vendor/SaveLaundry` body `{deviceId, items: [{itemId, itemCount}]}`
  /// → `{item1: [{qrCodeString, message}]}` (`7320.…js`).
  Future<dynamic> saveLaundry({
    required String deviceId,
    required List<Map<String, String>> items,
  }) {
    return _mobilePost('/api/Vendor/SaveLaundry', body: {
      'deviceId': deviceId,
      'items': items,
    });
  }

  /// `POST /api/Vendor/CancelLaundry` body `{Id, Remarks}`.
  Future<dynamic> cancelLaundry({required String id, String remarks = ''}) {
    return _mobilePost('/api/Vendor/CancelLaundry', body: {
      'Id': id,
      'Remarks': remarks,
    });
  }

  /// `POST /api/Mess/MessResponseQR` body `{MealName, MessName, DeviceId}`
  /// → `{item1: [{mealDate, mealTime, studentName, ...}]}` (`3415.…js`).
  Future<dynamic> submitMessScan({
    required String mealName,
    required String messName,
    required String deviceId,
  }) {
    return _mobilePost('/api/Mess/MessResponseQR', body: {
      'MealName': mealName,
      'MessName': messName,
      'DeviceId': deviceId,
    });
  }

  /// `GET /api/Vendor/StudentLaundryList`
  Future<List<LaundryRecord>> fetchLaundryRecords({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Vendor/StudentLaundryList',
        cacheName: 'laundry_records',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    return rowsOf(data).map(LaundryRecord.fromJson).toList();
  }
}
