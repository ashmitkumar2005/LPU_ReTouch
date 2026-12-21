import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_service.dart';

/// Where the auth triple goes in the URL path for a given endpoint.
///
/// UMS is a WCF service and the segment order is NOT uniform — always pick the
/// value verified against the official app's call site (see
/// `docs/OFFICIAL_API_INVENTORY.md` → "Path parameter order").
enum ParamOrder {
  /// `{userId}/{token}/{deviceId}` — the majority of student endpoints:
  /// timetable, attendance list, announcements, messages.
  userIdTokenDeviceId,

  /// `{token}/{deviceId}/{userId}` — GetMakeupandAdjustmentforStudents,
  /// GetStaffMakeupAdjustment, Profile, GetAttendanceRectificationReasons,
  /// CheckLeaveAuthorityExists, GetMyAttendanceRectificationRequest.
  tokenDeviceIdUserId,

  /// `{userId}/{token}/{deviceId}/{courseCode}` —
  /// StudentAttendanceDetailForService.
  userIdTokenDeviceIdCourseCode,

  /// No credentials appended to the path (login, security, public feeds).
  none,
}

/// Static endpoint configuration.
class ApiConfig {
  ApiConfig._();

  static const String umsBase =
      'https://ums.lpu.in/umswebservice/umswebservice.svc';
  static const String mobileBase = 'https://mobileapi.lpu.in';

  static const String pvrUrl = '$umsBase/PVR';
  static const String dexUrl = '$umsBase/GetDEx';
  static const String createTokenUrl = '$mobileBase/security/createToken';

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 20);

  /// Retries after the first attempt for transient (network/timeout) failures.
  static const int maxRetries = 2;
  static const Duration retryBackoff = Duration(milliseconds: 400);

  /// mobileapi.lpu.in answers 403 to Dio's default User-Agent, so Bearer
  /// calls need a browser UA — but ums.lpu.in (PVR/login, .svc) answers 403
  /// TO the browser UA. The UA is therefore added per-request only when the
  /// target host is mobileapi.lpu.in (see ApiClient.get/post).
  static const String browserUserAgent =
      'Mozilla/5.0 (Linux; Android 17; POCO M4 Pro) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36';

  static const Map<String, String> jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json, text/plain, */*',
  };

  static bool isMobileApiHost(String url) => url.contains('mobileapi.lpu.in');
}

/// Origin classification for [ApiException].
///
/// Kept separate from [ApiException.isNetwork] so callers can distinguish
/// genuine transient availability failures from cancellations, authentication
/// failures and unclassified errors.
enum ApiFailureKind {
  unknown,
  timeout,
  connection,
  cancelled,
  http,
  unauthorized,
  decode,
}

/// Normalised failure from the API layer.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetwork;
  final bool isSessionExpired;
  final dynamic body;
  final ApiFailureKind failureKind;

  const ApiException(
    this.message, {
    this.statusCode,
    this.isNetwork = false,
    this.isSessionExpired = false,
    this.body,
    this.failureKind = ApiFailureKind.unknown,
  });

  @override
  String toString() => message;
}

/// Shared authenticated HTTP layer for UMS endpoints.
///
/// Uses [AuthService]'s Dio instance so the session-expiry interceptor,
/// silent re-login and force-logout behaviour stay in one place.
class ApiClient {
  ApiClient._();
  static final ApiClient _instance = ApiClient._();
  factory ApiClient() => _instance;

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Dio get _dio => AuthService().rawDio;

  // ── Credentials ───────────────────────────────────────────────────────────

  Future<String?> readToken() => _storage.read(key: 'lpu_token');
  Future<String?> readUserId() => _storage.read(key: 'lpu_userId');
  Future<String> readDeviceId() => AuthService().getDeviceId();

  Future<String> get token async => (await readToken()) ?? '';
  Future<String> get userId async => (await readUserId()) ?? '';
  Future<String> get deviceId => readDeviceId();

  Future<({String userId, String token, String deviceId})> _creds() async {
    final token = await readToken();
    final userId = await readUserId();
    if (token == null || token.isEmpty || userId == null || userId.isEmpty) {
      throw const ApiException(
        'Not logged in',
        statusCode: 401,
        isSessionExpired: true,
        failureKind: ApiFailureKind.unauthorized,
      );
    }
    return (userId: userId, token: token, deviceId: await readDeviceId());
  }

  /// Per-user cache key so one account never sees another's cached payload.
  Future<String> cacheKey(String name) async {
    final id = await readUserId();
    return 'u:${id ?? 'anon'}:$name';
  }

  // ── URL building ──────────────────────────────────────────────────────────

  Future<String> buildUrl(
    String endpoint, {
    ParamOrder order = ParamOrder.userIdTokenDeviceId,
    String? courseCode,
    String suffix = '',
  }) async {
    final base = endpoint.startsWith('http') ? endpoint : '${ApiConfig.umsBase}$endpoint';
    if (order == ParamOrder.none) return '$base$suffix';

    final c = await _creds();
    String path;
    switch (order) {
      case ParamOrder.userIdTokenDeviceId:
        path = '$base/${c.userId}/${c.token}/${c.deviceId}';
        break;
      case ParamOrder.tokenDeviceIdUserId:
        path = '$base/${c.token}/${c.deviceId}/${c.userId}';
        break;
      case ParamOrder.userIdTokenDeviceIdCourseCode:
        if (courseCode == null || courseCode.isEmpty) {
          throw const ApiException('courseCode is required for this endpoint');
        }
        path = '$base/${c.userId}/${c.token}/${c.deviceId}/${Uri.encodeComponent(courseCode)}';
        break;
      case ParamOrder.none:
        path = base;
        break;
    }
    return '$path$suffix';
  }

  // ── Public requests ───────────────────────────────────────────────────────

  Future<dynamic> get(
    String endpoint, {
    ParamOrder order = ParamOrder.userIdTokenDeviceId,
    String? courseCode,
    String suffix = '',
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
    bool checkQuitApp = true,
  }) async {
    final url = await buildUrl(endpoint,
        order: order, courseCode: courseCode, suffix: suffix);
    return _execute(
      () => _dio.get(
        url,
        queryParameters: queryParameters,
        options: Options(
          headers: {
            ...ApiConfig.jsonHeaders,
            if (ApiConfig.isMobileApiHost(url))
              'User-Agent': ApiConfig.browserUserAgent,
            ...?headers,
          },
          receiveTimeout: ApiConfig.receiveTimeout,
        ),
      ),
      checkQuitApp: checkQuitApp,
    );
  }

  Future<dynamic> post(
    String endpoint, {
    Object? data,
    ParamOrder order = ParamOrder.none,
    String? courseCode,
    String suffix = '',
    Map<String, dynamic>? headers,
    bool checkQuitApp = true,
  }) async {
    final url = await buildUrl(endpoint,
        order: order, courseCode: courseCode, suffix: suffix);
    return _execute(
      () => _dio.post(
        url,
        data: data,
        options: Options(
          headers: {
            ...ApiConfig.jsonHeaders,
            if (ApiConfig.isMobileApiHost(url))
              'User-Agent': ApiConfig.browserUserAgent,
            ...?headers,
          },
          receiveTimeout: ApiConfig.receiveTimeout,
          sendTimeout: ApiConfig.sendTimeout,
        ),
      ),
      checkQuitApp: checkQuitApp,
    );
  }

  // ── Core execution: retry → decode → QuitApp check ────────────────────────

  Future<dynamic> _execute(
    Future<Response<dynamic>> Function() request, {
    bool checkQuitApp = true,
  }) async {
    Response<dynamic> response;
    var attempt = 0;
    while (true) {
      try {
        response = await request();
        break;
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        final transient = switch (e.type) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout ||
          DioExceptionType.connectionError ||
          DioExceptionType.unknown =>
            status == null,
          _ => false,
        };
        if (transient && attempt < ApiConfig.maxRetries) {
          attempt++;
          await Future<void>.delayed(ApiConfig.retryBackoff * attempt);
          continue;
        }
        if (status == 401) {
          throw const ApiException(
            'Session expired',
            statusCode: 401,
            isSessionExpired: true,
            failureKind: ApiFailureKind.unauthorized,
          );
        }
        if (e.type == DioExceptionType.badResponse) {
          throw ApiException(
            'Server error (${status ?? '?'})',
            statusCode: status,
            body: e.response?.data,
            failureKind: ApiFailureKind.http,
          );
        }
        if (e.type == DioExceptionType.cancel) {
          throw ApiException(
            'Request cancelled',
            statusCode: status,
            isNetwork: false,
            failureKind: ApiFailureKind.cancelled,
          );
        }
        final kind = switch (e.type) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout =>
            ApiFailureKind.timeout,
          DioExceptionType.connectionError => ApiFailureKind.connection,
          _ => ApiFailureKind.unknown,
        };
        throw ApiException(
          'Network error: ${e.message ?? e.type.name}',
          statusCode: status,
          isNetwork: status == null,
          failureKind: kind,
        );
      }
    }

    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ApiException(
        'Server error ($status)',
        statusCode: status,
        isSessionExpired: status == 401,
        body: response.data,
        failureKind:
            status == 401 ? ApiFailureKind.unauthorized : ApiFailureKind.http,
      );
    }

    final data = _decodeBody(response);
    if (checkQuitApp) await _checkQuitApp(data);
    return data;
  }

  dynamic _decodeBody(Response<dynamic> response) {
    final raw = response.data;
    if (raw == null) return null;
    if (raw is Map || raw is List) return raw;
    if (raw is String) {
      var text = raw;
      if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) {
        text = text.substring(1);
      }
      text = text.trim();
      if (text.isEmpty) return null;
      try {
        return jsonDecode(text);
      } on FormatException {
        final preview = text.length > 160 ? text.substring(0, 160) : text;
        throw ApiException(
          'Unexpected non-JSON response from server',
          statusCode: response.statusCode,
          body: preview,
          failureKind: ApiFailureKind.decode,
        );
      }
    }
    return raw;
  }

  /// UMS signals a revoked/blocked session with a `QuitApp: "Yes"` flag on the
  /// first record instead of an HTTP error.
  Future<void> _checkQuitApp(dynamic data) async {
    Map? row;
    if (data is Map) {
      row = data;
    } else if (data is List && data.isNotEmpty && data.first is Map) {
      row = data.first as Map;
    }
    if (row == null) return;
    final quit = row['QuitApp']?.toString().trim().toLowerCase();
    if (quit == 'yes') {
      await AuthService().forceLogout();
      throw const ApiException(
        'You are not authorized — please sign in again.',
        statusCode: 401,
        isSessionExpired: true,
        failureKind: ApiFailureKind.unauthorized,
      );
    }
  }
}
