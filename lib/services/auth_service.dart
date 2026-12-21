import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'lpu_crypto.dart';
import 'cache_fetch_result.dart';
import 'cache_service.dart';
import 'student_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

class AuthService {
  static const String _pvrUrl =
      'https://ums.lpu.in/umswebservice/umswebservice.svc/PVR';
  static const String _dexUrl =
      'https://ums.lpu.in/umswebservice/umswebservice.svc/GetDEx';
  static const String _createTokenUrl =
      'https://mobileapi.lpu.in/security/createToken';
  static const String _profileQrUrl =
      'https://mobileapi.lpu.in/api/Student/GetProfile';

  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;

  AuthService._internal() {
    _setupInterceptors();
  }

  final Dio _dio = Dio();

  /// Shared Dio carrying the session-expiry interceptor. Used by [ApiClient]
  /// so every service goes through the same auth/relogin pipeline.
  Dio get rawDio => _dio;

  /// Interceptor-free client. Used for the session probe so that a rejected
  /// probe can be handled explicitly instead of wiping the stored session.
  final Dio _probeDio = Dio();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final CacheService _cache = CacheService();

  // ── Session Invalidation Handling ──────────────────────────────────────────

  bool _reloginInFlight = false;
  DateTime? _lastReloginAt;
  static const Duration _reloginCooldown = Duration(seconds: 15);

  /// Incremented after a silent re-login so screens can reload their data.
  static final ValueNotifier<int> sessionRefreshes = ValueNotifier<int>(0);

  static const String _browserUserAgent =
      'Mozilla/5.0 (Linux; Android 17; POCO M4 Pro) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36';

  void _setupInterceptors() {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        // mobileapi needs a browser UA; ums.lpu.in (PVR/.svc) rejects it.
        if (options.uri.host.contains('mobileapi')) {
          options.headers.putIfAbsent('User-Agent', () => _browserUserAgent);
        }
        handler.next(options);
      },
      onResponse: (response, handler) async {
        // Never react to responses produced by our own re-login request.
        // Note: this flag is process-wide, so concurrent requests also bypass
        // recovery while a re-login is running (Phase 06 concurrency work).
        if (_reloginInFlight) return handler.next(response);

        if (_isSessionExpired(response.data)) {
          print('[AUTH_SERVICE] UMS rejected the session. Body: ${response.data}');

          if (await _silentRelogin()) {
            sessionRefreshes.value++;
            // Auth recovery rejects the original request; it never replays it.
            // Automatic retry remains exclusively in ApiClient's explicit
            // safe-read retry loop (Phase 05A).
            return handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                response: response,
                type: DioExceptionType.badResponse,
                error: 'Session refreshed',
              ),
            );
          }

          await forceLogout();
          return handler.reject(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
              error: 'Session Expired',
            ),
          );
        }
        return handler.next(response);
      },
      onError: (DioException e, handler) async {
        if (_reloginInFlight) return handler.next(e);

        if (e.response?.statusCode == 401) {
          if (await _silentRelogin()) {
            sessionRefreshes.value++;
            // Pass the 401 through for auth recovery only; never replay the
            // failed request (mutations and side-effecting GETs included).
            return handler.next(e);
          }
          print('[AUTH_SERVICE] 401 with no silent re-login available — '
              'signing out.');
          await forceLogout();
        }
        return handler.next(e);
      },
    ));
  }

  /// Signs back in using the credentials kept in secure storage.
  ///
  /// LPU keeps effectively ONE live session per student, so signing in on a
  /// second device invalidates the first device's token. This lets the affected
  /// device take a fresh token back automatically instead of ejecting the user
  /// to the login screen. Returns true when a new token was obtained.
  /// Never throws; refuses to run when the user has genuinely signed out
  /// (logout clears the stored password).
  Future<bool> _silentRelogin() async {
    if (_reloginInFlight) return false;

    final last = _lastReloginAt;
    if (last != null && DateTime.now().difference(last) < _reloginCooldown) {
      print('[AUTH_SERVICE] Silent re-login skipped (cooldown).');
      return false;
    }

    final userId = await _storage.read(key: 'lpu_userId');
    final password = await _storage.read(key: 'lpu_password');
    if (userId == null || password == null) {
      print('[AUTH_SERVICE] Silent re-login unavailable (no credentials).');
      return false;
    }

    _reloginInFlight = true;
    _lastReloginAt = DateTime.now();
    try {
      print('[AUTH_SERVICE] Silent re-login as $userId ...');
      final result = await login(userId, password);
      final ok = result['success'] == true;
      print('[AUTH_SERVICE] Silent re-login ${ok ? 'succeeded' : 'failed'}');
      if (!ok) print('[AUTH_SERVICE] Reason: ${result['error']}');
      return ok;
    } catch (e) {
      print('[AUTH_SERVICE] Silent re-login error: $e');
      return false;
    } finally {
      _reloginInFlight = false;
    }
  }

  bool _isSessionExpired(dynamic data) {
    if (data == null) return false;

    // LPU UMS often returns errors as: [{"Error": "Session Expired"}] or {"Error": "..."}
    // We explicitly check the content of fields named 'Error', 'Message', or 'msg'.

    // Precise phrases only. The previous list matched a bare 'unauthorized'
    // substring, so any endpoint answering e.g. "You are not authorized to
    // view this module" wiped the whole session.
    const sessionSignals = [
      'session expired',
      'session has expired',
      'session is expired',
      'your session has expired',
      'invalid token',
      'token expired',
      'token is invalid',
      'please login again',
      'please log in again',
      'already logged in',
      'logged in from another device',
      'logged in on another device',
    ];

    bool checkValue(dynamic val) {
      if (val == null) return false;
      final s = val.toString().toLowerCase();
      return sessionSignals.any(s.contains);
    }

    if (data is Map) {
      if (checkValue(data['Error']) ||
          checkValue(data['Message']) ||
          checkValue(data['msg'])) return true;
    } else if (data is List) {
      for (var item in data) {
        if (item is Map) {
          if (checkValue(item['Error']) ||
              checkValue(item['Message']) ||
              checkValue(item['msg'])) return true;
        }
      }
    }

    return false;
  }

  Future<void> forceLogout() async {
    await logout();
    // We'll use a static flag or callback to trigger GlobalLayout refresh
    _forceLogoutTrigger.value = true;
  }

  static final ValueNotifier<bool> _forceLogoutTrigger =
      ValueNotifier<bool>(false);
  static ValueListenable<bool> get onForceLogout => _forceLogoutTrigger;
  static void resetForceLogout() => _forceLogoutTrigger.value = false;

  final ValueNotifier<bool> _isLoggedInNotifier = ValueNotifier<bool>(false);
  ValueListenable<bool> get isLoggedInNotifier => _isLoggedInNotifier;

  bool get currentLoginState => _isLoggedInNotifier.value;

  void updateLoginState(bool loggedIn) {
    if (_isLoggedInNotifier.value != loggedIn) {
      _isLoggedInNotifier.value = loggedIn;
    }
  }

  // ── Login ─────────────────────────────────────────────────────────────────

  // ── Device Identity ────────────────────────────────────────────────────────
  //
  // The UMS binds a session to the DeviceId sent to PVR at login, and every
  // later request must present that same value as .../$userId/$token/$deviceId.
  //
  // Two defects used to break multi-device use:
  //   1. login built the id as 'flutter-${DateTime.now().millisecondsSinceEpoch}',
  //      so the app announced a brand-new device on EVERY login.
  //   2. every other call fell back to the literal 'flutter-123', so any two
  //      devices reaching that path presented an identical device identity.
  //
  // The id is now generated once per install and persisted, so one device ==
  // one stable identity. (uuid and device_info_plus were already declared in
  // pubspec for exactly this purpose but had never been wired up.)

  static const String _deviceIdKey = 'lpu_deviceId';
  String? _deviceIdCache;

  Future<String> getDeviceId() async {
    if (_deviceIdCache != null) return _deviceIdCache!;

    final stored = await _storage.read(key: _deviceIdKey);
    if (stored != null && stored.trim().isNotEmpty) {
      _deviceIdCache = stored;
      print('[DEVICE_ID] Reusing stored device id.');
      return stored;
    }

    final generated = 'flutter-${const Uuid().v4()}';
    await _storage.write(key: _deviceIdKey, value: generated);
    _deviceIdCache = generated;
    print('[DEVICE_ID] Generated new stable device id.');
    return generated;
  }

  Future<Map<String, dynamic>> login(String userId, String password) async {
    final deviceId = await getDeviceId();
    final loginData = {
      'UserId': userId,
      'password': password,
      'Identity': 'aphone',
      'DeviceId': deviceId,
      'PlayerId': 'null',
    };

    final encrypted = LpuCrypto.encryptPayload(
        data: loginData, url: 'milkyway', action: 'post');
    print('[AUTH_SERVICE] Sending login request to PVR...');
    final response = await _dio.post(_pvrUrl, data: encrypted);
    print('[AUTH_SERVICE] Response status: ${response.statusCode}');

    if (response.statusCode == 200 && response.data != null) {
      final pvrResult = response.data['PVRResult'];
      print(
          '[AUTH_SERVICE] PVRResult received (length: ${pvrResult?.toString().length})');
      if (pvrResult != null) {
        final List<dynamic> parsed = jsonDecode(pvrResult);
        print('[AUTH_SERVICE] PVRResult parsed. Item count: ${parsed.length}');

        Map<String, dynamic>? tokenItem;
        for (final e in parsed) {
          if (e is Map &&
              e['AccessToken'] != null &&
              e['AccessToken'].toString().isNotEmpty) {
            tokenItem = Map<String, dynamic>.from(e);
            break;
          }
        }

        if (tokenItem == null) {
          print('[AUTH_SERVICE] AccessToken NOT FOUND in parsed PVRResult.');
          // Log keys of first item for debugging
          if (parsed.isNotEmpty) {
            print('[AUTH_SERVICE] First item keys: ${parsed[0].keys}');
          }
        } else {
          print('[AUTH_SERVICE] AccessToken found.');
        }
        if (tokenItem != null) {
          final token = tokenItem['AccessToken'].toString();
          final regNo = (tokenItem['RegNo'] ?? userId).toString();

          final Map<String, dynamic> tempUser = {'RegNo': regNo};
          for (var item in parsed) {
            if (item is Map<String, dynamic>) {
              item.forEach((key, value) {
                if (key != 'MenuText' &&
                    key != 'Url' &&
                    key != 'RouteName' &&
                    value != null &&
                    value.toString().isNotEmpty) {
                  tempUser[key] = value;
                }
              });
            }
          }
          final possibleName = tempUser['Name'] ??
              tempUser['StudentName'] ??
              tempUser['ApplicantName'] ??
              tempUser['userName'] ??
              tempUser['FullName'] ??
              tempUser['FirstName'];
          tempUser['ExtractedName'] = possibleName ?? regNo;

          await _storage.write(key: 'lpu_token', value: token);
          await _storage.write(key: 'lpu_userId', value: userId);
          await _storage.write(key: 'lpu_password', value: password);
          await _storage.write(key: 'lpu_deviceId', value: deviceId);
          await _storage.write(key: 'lpu_user', value: jsonEncode(tempUser));
          await _storage.write(key: 'lpu_menus', value: pvrResult);

          // Clear any stale profile cache from a previous session
          await _cache.invalidate('profile');

          // Fire background profile fetch to update name immediately
          fetchProfile()
              .catchError((e) => print('Login fetchProfile Error: $e'));

          updateLoginState(true);
          return {'success': true, 'data': parsed};
        } else {
          final msg = parsed.isNotEmpty
              ? (parsed[0]['Message'] ??
                  parsed[0]['MenuText'] ??
                  'Login failed')
              : 'Login failed';
          return {'success': false, 'error': msg.toString().trim()};
        }
      }
    }
    return {'success': false, 'error': 'Server error'};
  }

  // ── Fetch Full Student Profile ─────────────────────────────────────────────
  // Uses StudentBasicInfoForService to bypass Cloudflare on mobileapi.lpu.in.

  Future<void> fetchProfile({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      // ── Fresh cache hit: serve immediately, skip network ──────────────────
      final cached = await _cache.get('profile');
      if (cached != null) {
        print('[PROFILE] Serving from cache (fresh).');
        await _mergeToSecureStorage(cached as Map<String, dynamic>);
        return;
      }
      // ── Stale-while-revalidate: serve old data instantly, refresh below ───
      final stale = await _cache.getStale('profile');
      if (stale != null) {
        print('[PROFILE] Serving stale cache, refreshing in background...');
        await _mergeToSecureStorage(stale as Map<String, dynamic>);
        // fall through to fetch fresh data
      }
    }

    final token = await _storage.read(key: 'lpu_token');
    final userId = await _storage.read(key: 'lpu_userId');
    final deviceId = await getDeviceId();

    if (token == null || userId == null) {
      print('[PROFILE] Missing credentials. Aborting fetch.');
      return;
    }

    print('[PROFILE] Fetching StudentProfile from BasicInfo API...');
    final url =
        'https://ums.lpu.in/umswebservice/umswebservice.svc/StudentBasicInfoForService'
        '/$userId/$token/$deviceId/null/null';
    final resp = await _dio.get(url);
    if (resp.statusCode == 200 && resp.data != null) {
      await _processProfileResult(resp.data);
    }
  }

  Future<void> _mergeToSecureStorage(Map<String, dynamic> data) async {
    final existingJson = await _storage.read(key: 'lpu_user');
    final existing = existingJson != null
        ? jsonDecode(existingJson) as Map<String, dynamic>
        : <String, dynamic>{};
    existing.addAll(data);
    await _storage.write(key: 'lpu_user', value: jsonEncode(existing));
  }

  Future<void> _processProfileResult(dynamic rawData) async {
    Map<String, dynamic>? profileData;
    if (rawData is List && rawData.isNotEmpty) {
      profileData = rawData[0] as Map<String, dynamic>;
    } else if (rawData is Map) {
      profileData = rawData as Map<String, dynamic>;
    }
    if (profileData == null) return;

    if (profileData['Error'] != null &&
        profileData['Error'].toString().trim().isNotEmpty) {
      print('[PROFILE] API returned Error: ${profileData['Error']}');
      return;
    }

    final existingJson = await _storage.read(key: 'lpu_user');
    final Map<String, dynamic> existing =
        existingJson != null ? jsonDecode(existingJson) : {};
    existing.addAll(profileData);

    String? _str(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final name = _str(profileData['StudentName']) ??
        _str(profileData['Name']) ??
        _str(profileData['FullName']) ??
        existing['RegNo'];

    existing['ExtractedName'] = name;
    await _storage.write(key: 'lpu_user', value: jsonEncode(existing));

    // Cache the fresh data (1h TTL)
    await _cache.set('profile', profileData, ttl: CacheService.profileTTL);
    print('[PROFILE] Saved: $name (cached 1h)');
  }

  // ── Fetch Timetable ───────────────────────────────────────────────────────

  Future<List<dynamic>?> fetchTimetable({bool forceRefresh = false}) async {
    final result = await fetchTimetableResult(forceRefresh: forceRefresh);
    return result?.data;
  }

  /// Same as [fetchTimetable] but carries freshness metadata so schedule
  /// screens can label retained data shown after a network failure.
  Future<CacheFetchResult<List<dynamic>>?> fetchTimetableResult({
    bool forceRefresh = false,
  }) async {
    try {
      final result = await StudentService()
          .fetchTimetableRowsResult(forceRefresh: forceRefresh);
      return CacheFetchResult<List<dynamic>>(
        result.data,
        isStale: result.isStale,
        writtenAt: result.writtenAt,
      );
    } catch (e) {
      print('[TIMETABLE] Fetch failed: $e');
      return null;
    }
  }

  /// Makeup / adjustment classes for the student.
  ///
  /// NOTE the path order for this endpoint is token/deviceId/userId — unlike
  /// most student endpoints (userId/token/deviceId). See
  /// docs/OFFICIAL_API_INVENTORY.md, "Path parameter order" and
  /// "Makeup / adjustment endpoints — resolved".
  Future<List<dynamic>?> fetchMakeupAdjustments({
    bool forceRefresh = false,
  }) async {
    final result =
        await fetchMakeupAdjustmentsResult(forceRefresh: forceRefresh);
    return result?.data;
  }

  /// Same as [fetchMakeupAdjustments] but carries freshness metadata so
  /// schedule screens can label retained data shown after a network failure.
  Future<CacheFetchResult<List<dynamic>>?> fetchMakeupAdjustmentsResult({
    bool forceRefresh = false,
  }) async {
    try {
      final result =
          await StudentService().fetchMakeupsResult(forceRefresh: forceRefresh);
      return CacheFetchResult<List<dynamic>>(
        result.data.map((m) => m.raw).toList(),
        isStale: result.isStale,
        writtenAt: result.writtenAt,
      );
    } catch (e) {
      print('[MAKEUP] Fetch failed: $e');
      return null;
    }
  }

  // ── Fetch Announcements ───────────────────────────────────────────────────

  // ── Fetch Announcements ───────────────────────────────────────────────────

  Future<List<dynamic>?> fetchAnnouncements({bool forceRefresh = false}) async {
    try {
      final list = await StudentService().fetchAnnouncements(forceRefresh: forceRefresh);
      return list.map((a) => a.raw).toList();
    } catch (e) {
      print('[ANNOUNCEMENTS] Fetch Error: $e');
      return null;
    }
  }

  // ── Fetch My Messages ─────────────────────────────────────────────────────

  Future<List<dynamic>?> fetchMyMessages({bool forceRefresh = false}) async {
    try {
      final list = await StudentService().fetchMessages(forceRefresh: forceRefresh);
      return list.map((m) => m.raw).toList();
    } catch (e) {
      print('[MY_MESSAGES] Fetch Error: $e');
      return null;
    }
  }

  // ── Fetch Announcement Details ──────────────────────────────────────────────

  Future<Map<String, dynamic>?> fetchAnnouncementDetails(
      String aId, String tbl) async {
    try {
      final details = await StudentService().fetchAnnouncementDetails(aId, tbl);
      return details?.raw;
    } catch (e) {
      print('[ANNOUNCEMENTS] Fetch Details Error: $e');
      return null;
    }
  }

  // ── Bearer Token (JWT for mobileapi) ──────────────────────────────────────

  Future<String?> fetchBearerToken() async {
    // Cache hit (55min TTL — JWT expires at 60min)
    final cachedToken = await _cache.get('bearer_token');
    if (cachedToken != null) {
      print('[BEARER_TOKEN] Serving from cache.');
      final t = cachedToken.toString();
      await _storage.write(key: 'lpu_bearer_token', value: t);
      return t;
    }

    final userId = await _storage.read(key: 'lpu_userId');
    final password = await _storage.read(key: 'lpu_password');
    if (userId == null || password == null) {
      print('[BEARER_TOKEN] Missing credentials.');
      return null;
    }

    try {
      print('[BEARER_TOKEN] Fetching new JWT...');
      final response = await _dio.post(_createTokenUrl,
          data: {'userName': userId, 'password': password});
      if (response.statusCode == 200 && response.data != null) {
        final token = response.data['token'];
        if (token != null) {
          final bearerToken = 'Bearer $token';
          await _storage.write(key: 'lpu_bearer_token', value: bearerToken);
          await _cache.set('bearer_token', bearerToken,
              ttl: CacheService.bearerTokenTTL);
          print('[BEARER_TOKEN] Obtained and cached (55min).');
          return bearerToken;
        }
      }
    } catch (e) {
      print('[BEARER_TOKEN] Error: $e');
    }
    return null;
  }

  // ── Student QR ────────────────────────────────────────────────────────────

  Future<String?> fetchStudentQR() async {
    // Cache hit (10min TTL)
    final cachedQR = await _cache.get('student_qr');
    if (cachedQR != null) {
      print('[HOSTEL_QR] Serving from cache.');
      return cachedQR.toString();
    }

    // Resolve bearer token (cache → storage → fetch)
    String? bearerToken = await _cache.get('bearer_token');
    bearerToken ??= await _storage.read(key: 'lpu_bearer_token');
    bearerToken ??= await fetchBearerToken();
    if (bearerToken == null) throw Exception('Failed to obtain Bearer token');

    print('[HOSTEL_QR] Fetching QR from mobileapi.lpu.in...');
    final response = await _dio.get(
      _profileQrUrl,
      options: Options(headers: {'Authorization': bearerToken}),
    );

    if (response.data != null &&
        response.data['item1'] is List &&
        (response.data['item1'] as List).isNotEmpty) {
      final qrData = response.data['item1'][0]['data']?.toString();
      print('[HOSTEL_QR] Fetched QR (length: ${qrData?.length ?? 0})');
      if (qrData != null) {
        await _cache.set('student_qr', qrData, ttl: CacheService.qrDataTTL);
      }
      return qrData;
    }
    return null;
  }

  // ── Generic UMS request ───────────────────────────────────────────────────

  Future<dynamic> umsRequest({
    required String endpoint,
    required String action,
    dynamic data,
  }) async {
    final token = await _storage.read(key: 'lpu_token');
    if (token == null) throw Exception('Not authenticated');
    final encrypted = LpuCrypto.encryptPayload(
        data: data ?? {}, url: endpoint, action: action);
    final response = await _dio.post(
      _dexUrl,
      data: encrypted,
      options: Options(headers: {'Token': token}),
    );
    return response.data;
  }

  // ── Auth State ─────────────────────────────────────────────────────────────

  Future<bool> isLoggedIn() async {
    final token = await _storage.read(key: 'lpu_token');
    return token != null && token.isNotEmpty;
  }

  /// Probes the stored session against the UMS.
  ///
  /// LPU keeps effectively ONE live session per student, so signing in on a
  /// second device invalidates this device's token. Rather than ejecting the
  /// user to the login screen, a rejected session is silently re-established
  /// with the credentials already in secure storage — which is what makes
  /// using the app on two devices at once possible.
  ///
  /// Uses [_probeDio] (no session interceptor) so a rejection is handled here
  /// rather than wiping storage behind our back.
  Future<bool> validateSession() async {
    final token = await _storage.read(key: 'lpu_token');

    if (token == null || token.isEmpty) {
      // There is no stored session, but that does NOT necessarily mean the user
      // signed out. Both of these land here:
      //   * the UMS evicted this device because the account signed in
      //     somewhere else, and the interceptor already wiped the token
      //   * secure storage was reset (key/cipher migration)
      // If we still hold credentials, sign back in silently instead of showing
      // the login screen. A real logout clears the password, so this stays off
      // for anyone who genuinely signed out.
      print('[AUTH_SERVICE] No stored token — attempting silent sign-in.');
      return _silentRelogin();
    }

    final userId = await _storage.read(key: 'lpu_userId');
    final deviceId = await getDeviceId();

    // A 401 is thrown by Dio, so evaluate rejection in both paths.
    bool rejected;
    try {
      final resp = await _probeDio.get(
        'https://ums.lpu.in/umswebservice/umswebservice.svc/'
        'StudentBasicInfoForService/$userId/$token/$deviceId/null/null',
      );
      rejected = _isSessionExpired(resp.data);
    } catch (e) {
      final isDio = e is DioException;
      final status = isDio ? e.response?.statusCode : null;
      final body = isDio ? e.response?.data : null;
      rejected = status == 401 || _isSessionExpired(body);
      if (!rejected) {
        print('[AUTH_SERVICE] Session validation failed (network): $e');
        return false;
      }
    }

    if (!rejected) return true;

    print('[AUTH_SERVICE] UMS rejected the stored session '
        '(another device probably signed in).');
    if (await _silentRelogin()) {
      print('[AUTH_SERVICE] Session restored without disturbing the user.');
      return true;
    }
    return false;
  }

  Future<Map<String, dynamic>?> getUser() async {
    final userJson = await _storage.read(key: 'lpu_user');
    if (userJson == null) return null;
    return jsonDecode(userJson);
  }

  Future<List<dynamic>> getMenus() async {
    final menusJson = await _storage.read(key: 'lpu_menus');
    if (menusJson == null) return [];
    return jsonDecode(menusJson);
  }

  Future<void> logout() async {
    await _cache.invalidateAll(); // clear all API caches
    await _storage.deleteAll();
    updateLoginState(false);
  }
}
