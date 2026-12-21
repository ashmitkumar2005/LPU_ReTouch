import 'dart:async';

import '../models/fee_models.dart';
import '../models/model_utils.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'cache_service.dart';

/// Phase C fee APIs — statement, head-wise status, receipts, fee extension,
/// fee undertaking / consent and the DEApp continue-fee payment flow.
///
/// Verified path orders (docs/OFFICIAL_API_INVENTORY.md):
///  - `GetFinYearReceipt`, `GetFeeReceipt` → `{token}/{deviceId}/{userId}` (+ suffix)
///  - `StudentAccountStatmentHeadWise`, `StudentAccountStatmentForServiceNew/{year}`
///    → `{userId}/{token}/{deviceId}`
///  - `mobileapi.lpu.in/api/Student/*`, `…/api/FeeExt/*` → Bearer NToken header
class FeeService {
  FeeService._();
  static final FeeService _instance = FeeService._();
  factory FeeService() => _instance;

  final ApiClient _api = ApiClient();
  final CacheService _cache = CacheService();

  static const String _deAppBase = 'https://apps.lpuonline.com/webapi/api/DEApp';

  // ── Helpers ───────────────────────────────────────────────────────────────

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

  Future<dynamic> _mobileGet(
    String path, {
    String? cacheName,
    bool forceRefresh = false,
    Duration ttl = CacheService.feesTTL,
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

  // ── UMS statement / receipts ──────────────────────────────────────────────

  /// `GET /GetFinYearReceipt/{token}/{deviceId}/{userId}`
  Future<FeeYearData> fetchFeeYears({bool forceRefresh = false}) async {
    final key = await _api.cacheKey('fee_years');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return FeeYearData.fromJson(hit);
    }
    final data = await _api.get('/GetFinYearReceipt',
        order: ParamOrder.tokenDeviceIdUserId,
        policy: RequestPolicy.safeRead);
    await _cache.set(key, data, ttl: CacheService.feesTTL);
    return FeeYearData.fromJson(data);
  }

  /// `GET /StudentAccountStatmentForServiceNew/{userId}/{token}/{deviceId}/{year}`
  Future<List<FeeStatementRow>> fetchFeeStatement(String year,
      {bool forceRefresh = false}) {
    return _cachedList(
      'fee_statement_$year',
      CacheService.feesTTL,
      () async {
        final data = await _api.get('/StudentAccountStatmentForServiceNew',
            order: ParamOrder.userIdTokenDeviceId,
            suffix: '/${Uri.encodeComponent(year)}',
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(FeeStatementRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /StudentAccountStatmentHeadWise/{userId}/{token}/{deviceId}`
  Future<List<FeeHeadWiseRow>> fetchFeeHeadWise({bool forceRefresh = false}) {
    return _cachedList(
      'fee_head_wise',
      CacheService.feesTTL,
      () async {
        final data = await _api.get('/StudentAccountStatmentHeadWise',
            order: ParamOrder.userIdTokenDeviceId,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(FeeHeadWiseRow.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /GetFeeReceipt/{token}/{deviceId}/{userId}/{AccountCode}/{FinYear}/{ReceiptNo}`
  Future<FeeReceipt?> fetchFeeReceipt({
    required String accountCode,
    required String finYear,
    required String receiptNo,
  }) async {
    final data = await _api.get(
      '/GetFeeReceipt',
      order: ParamOrder.tokenDeviceIdUserId,
      suffix:
          '/${Uri.encodeComponent(accountCode)}/${Uri.encodeComponent(finYear)}/${Uri.encodeComponent(receiptNo)}',
      policy: RequestPolicy.safeRead,
    );
    final map = data is List && data.isNotEmpty ? asMap(data.first) : asMap(data);
    if (map == null) return null;
    return FeeReceipt.fromJson(map);
  }

  // ── Student fee balance / consent / undertaking (mobileapi) ──────────────

  /// mobileapi `GET /api/Student/GetFeeBalance` → `{item1: [{balance, lastDate, term}]}`.
  Future<FeeBalanceInfo?> fetchFeeBalance({bool forceRefresh = false}) async {
    final data = await _mobileGet('/api/Student/GetFeeBalance',
        cacheName: 'fee_balance',
        forceRefresh: forceRefresh,
        policy: RequestPolicy.safeRead);
    final root = asMap(data);
    final rows = asMapList(root?['item1'] ?? data);
    if (rows.isEmpty) return null;
    return FeeBalanceInfo.fromJson(rows.first);
  }

  /// mobileapi `POST /api/Student/SaveFeeConsent` body `{feePayDate, feeBalance}`.
  ///
  /// Raw response variant used by the safety-classified screen flow so the
  /// `{message}`-only contract is never mistaken for verified success.
  Future<dynamic> saveFeeConsentRaw({
    required String feePayDate,
    required String feeBalance,
  }) async {
    final data = await _mobilePost('/api/Student/SaveFeeConsent', body: {
      'feePayDate': feePayDate,
      'feeBalance': feeBalance,
    });
    unawaited(_invalidateFeeBalanceCache());
    return data;
  }

  /// Best-effort cache invalidation after a successful consent mutation.
  /// Cache cleanup never changes the classified submission outcome.
  Future<void> _invalidateFeeBalanceCache() async {
    try {
      final key = await _api.cacheKey('fee_balance');
      await Zone.root.run(() => _cache.invalidate(key));
    } catch (_) {
      // Best-effort only.
    }
  }

  /// Legacy string wrapper preserved for existing callers/tests.
  Future<String> saveFeeConsent({
    required String feePayDate,
    required String feeBalance,
  }) async {
    final data = await saveFeeConsentRaw(
      feePayDate: feePayDate,
      feeBalance: feeBalance,
    );
    final root = asMap(data);
    return asString(root?['message'], 'Submitted');
  }

  /// mobileapi `POST /api/Student/FeeUndertaking` body `{FeeBalance, Remarks}`.
  ///
  /// Raw response variant used by the safety-classified screen flow.
  Future<dynamic> submitFeeUndertakingRaw({
    required String feeBalance,
    required String remarks,
  }) {
    return _mobilePost('/api/Student/FeeUndertaking', body: {
      'FeeBalance': feeBalance,
      'Remarks': remarks,
    });
  }

  /// Legacy string wrapper preserved for existing callers/tests.
  Future<String> submitFeeUndertaking({
    required String feeBalance,
    required String remarks,
  }) async {
    final data = await submitFeeUndertakingRaw(
      feeBalance: feeBalance,
      remarks: remarks,
    );
    final root = asMap(data);
    return asString(root?['message'], 'Submitted');
  }

  // ── Fee extension (mobileapi /api/FeeExt/*) ───────────────────────────────

  /// `GET /api/FeeExt/GetFeeExtensionCategory` → `[{id, name}]`.
  Future<List<FeeExtensionCategory>> fetchFeeExtensionCategories(
      {bool forceRefresh = false}) {
    return _cachedList(
      'fee_ext_categories',
      CacheService.feesTTL,
      () async {
        final data = await _mobileGet('/api/FeeExt/GetFeeExtensionCategory',
            forceRefresh: forceRefresh,
            policy: RequestPolicy.safeRead);
        return cleanRows(data);
      },
      (rows) => rows.map(FeeExtensionCategory.fromJson).toList(),
      forceRefresh: forceRefresh,
    );
  }

  /// `GET /api/FeeExt/GetFeeBalance/{regNo}` → array of fee-head balances.
  Future<List<FeeExtBalanceRow>> fetchFeeExtensionBalance(String regNo) async {
    final data = await _mobileGet(
        '/api/FeeExt/GetFeeBalance/${Uri.encodeComponent(regNo)}',
        policy: RequestPolicy.safeRead);
    return cleanRows(data).map(FeeExtBalanceRow.fromJson).toList();
  }

  /// `GET /api/FeeExt/GetFeeSchedule/{regNo}`
  Future<List<FeeExtScheduleRow>> fetchFeeExtensionSchedule(String regNo) async {
    final data = await _mobileGet(
        '/api/FeeExt/GetFeeSchedule/${Uri.encodeComponent(regNo)}',
        policy: RequestPolicy.safeRead);
    return cleanRows(data).map(FeeExtScheduleRow.fromJson).toList();
  }

  /// `GET /api/FeeExt/GetFeeDateExtensionRecord/{regNo}`
  Future<List<FeeExtRecordRow>> fetchFeeExtensionRecords(String regNo) async {
    final data = await _mobileGet(
        '/api/FeeExt/GetFeeDateExtensionRecord/${Uri.encodeComponent(regNo)}',
        policy: RequestPolicy.safeRead);
    return cleanRows(data).map(FeeExtRecordRow.fromJson).toList();
  }

  /// `GET /api/FeeExt/GetFeeExtensionStudentDetails/{regNo}`
  Future<FeeExtStudentDetails?> fetchFeeExtensionStudentDetails(String regNo) async {
    final data = await _mobileGet(
        '/api/FeeExt/GetFeeExtensionStudentDetails/${Uri.encodeComponent(regNo)}',
        policy: RequestPolicy.safeRead);
    if (data == null) return null;
    return FeeExtStudentDetails.fromJson(data);
  }

  /// `GET /api/FeeExt/GetFeeDateExtensionPopup`
  Future<dynamic> fetchFeeExtensionPopup() => _mobileGet(
      '/api/FeeExt/GetFeeDateExtensionPopup',
      policy: RequestPolicy.safeRead);

  /// `POST /api/FeeExt/SaveStudentFeeExtension`
  /// body `{RegNo, FeeExtDate, FeeAccountCode, TermID, Reason, Category}`.
  Future<dynamic> submitFeeExtension({
    required String regNo,
    required String feeExtDate,
    required String feeAccountCode,
    required String termId,
    required String reason,
    required String category,
  }) {
    return _mobilePost('/api/FeeExt/SaveStudentFeeExtension', body: {
      'RegNo': regNo,
      'FeeExtDate': feeExtDate,
      'FeeAccountCode': feeAccountCode,
      'TermID': termId,
      'Reason': reason,
      'Category': category,
    });
  }

  /// `POST /api/FeeExt/UpdateStudentFeeExtensionConsent` body `{FeeExtensionID}`.
  Future<dynamic> updateFeeExtensionConsent(String feeExtensionId) {
    return _mobilePost('/api/FeeExt/UpdateStudentFeeExtensionConsent',
        body: {'FeeExtensionID': feeExtensionId});
  }

  // ── DEApp continue-fee flow (apps.lpuonline.com) ──────────────────────────

  /// `POST https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee`
  /// body `{regno}` with the Bearer token → `{feeDetails: {message, lst}, userPaids}`.
  Future<ContinueFeeData> fetchContinueFee({bool forceRefresh = false}) async {
    final key = await _api.cacheKey('de_continue_fee');
    if (!forceRefresh) {
      final hit = await _cache.get(key);
      if (hit != null) return ContinueFeeData.fromJson(hit);
    }
    final userId = await _api.userId;
    final data = await _api.post(
      '$_deAppBase/GetDEContinueFee',
      order: ParamOrder.none,
      data: {'regno': userId},
      headers: {'Authorization': await _bearer()},
      // Read-shaped POST endpoint: POSTs are never retried automatically.
      policy: RequestPolicy.noRetry,
    );
    await _cache.set(key, data, ttl: CacheService.feesTTL);
    return ContinueFeeData.fromJson(data);
  }

  /// `GET …/DEApp/GetDEPaymentLink?RegistrationNumber=&StudentName=&Email=&Mobile=&caTotalFee=&frmcontinuefee_Session=`
  Future<Map<String, dynamic>?> fetchContinueFeePaymentLink({
    required String registrationNumber,
    required String studentName,
    required String email,
    required String mobile,
    required String caTotalFee,
    required String session,
  }) async {
    final data = await _api.get(
      '$_deAppBase/GetDEPaymentLink',
      order: ParamOrder.none,
      queryParameters: {
        'RegistrationNumber': registrationNumber,
        'StudentName': studentName,
        'Email': email,
        'Mobile': mobile,
        'caTotalFee': caTotalFee,
        'frmcontinuefee_Session': session,
      },
      headers: {'Authorization': await _bearer()},
      // Generates/returns a payment link: side-effecting GET, never retried.
      policy: RequestPolicy.noRetry,
    );
    final root = asMap(data);
    final details = asMap(root?['feeDetails']);
    return details ?? root;
  }
}
