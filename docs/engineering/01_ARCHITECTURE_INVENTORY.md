# 01 — Architectural Inventory (current implementation, Phase 01)

All paths are relative to the repository root. Line numbers refer to HEAD `b79d7cc…`.
No refactoring was performed in Phase 01.

---

## 1. Application initialization sequence

1. `main()` — `lib/main.dart:65-86`
   - `WidgetsFlutterBinding.ensureInitialized()` (66)
   - global `SystemChrome.setSystemUIOverlayStyle` (69-74)
   - `await CacheService().init()` (77) — opens Hive boxes `lpu_cache_data` (`Box<String>`) and
     `lpu_cache_meta` (`Box<int>`), `lib/services/cache_service.dart:35-40`
   - `await ConnectivityService().init()` (78) — initial connectivity check + stream subscription,
     `lib/services/connectivity_service.dart:15-22`
   - `if (Platform.isLinux) await AuthService().logout();` (81-83) — destructive dev shortcut that
     wipes secure storage + cache on every Linux launch.
   - `runApp(const LpuTouchApp())` (85)
2. `LpuTouchApp` — `lib/main.dart:99-121`: `MaterialApp` with `navigatorKey`, `_dockObserver`
   (navigator observer), `theme: AppTheme.light`, `home: _SplashRouter()`, `builder: GlobalLayout`
   (112-114), named routes only `/login` and `/dashboard` (115-118).
3. `_SplashRouter` — `lib/main.dart:124-149`: `FutureBuilder<bool>(future: AuthService().validateSession())`
   shows `_PremiumSplash` until done, then marks `GlobalLayout.isAppReady.value = true` in a
   post-frame callback (137-139) and returns `DashboardScreen` (if `true`) or `LoginScreen`.
4. `GlobalLayout` — `lib/main.dart:261-538`: stack over the navigator child:
   page → `OfflineBanner` (driven by `ConnectivityService().isConnected`) → dock
   (`isAppReady`, `isLoggedInNotifier`, `_dockObserver.modalDepth`). `initState` (284-289) calls
   `refreshAuthState()` and attaches listeners to `AuthService.onForceLogout` and
   `AuthService.isLoggedInNotifier`.

Startup network work is driven by `DashboardScreen.initState` (below), not by `main()`.

---

## 2. Authentication lifecycle

File: `lib/services/auth_service.dart` (singleton, 685 lines).

- Singleton constructor installs interceptors on its private `_dio` (`:24-26`, `_setupInterceptors`
  `:53-108`). `rawDio` getter (`:32`) is the shared Dio used by `ApiClient`.
- Separate `_probeDio` (`:36`) without interceptors for `validateSession` probes.
- **Device identity** (`:237-255`): `lpu_deviceId` in secure storage; generated once as
  `flutter-<uuidv4>` and cached in `_deviceIdCache`.
- **Login** (`:257-353`): builds `{UserId, password, Identity:'aphone', DeviceId, PlayerId:'null'}`,
  AES-256-CBC envelope via `LpuCrypto.encryptPayload(url:'milkyway', action:'post')`, `POST PVR`
  (`:270`), parses `PVRResult` JSON string, picks first item with non-empty `AccessToken`,
  merges fields into `lpu_user` (excluding `MenuText`, `Url`, `RouteName`, empty values), computes
  `ExtractedName` (`:318-324`), stores `lpu_token`, `lpu_userId`, `lpu_password`, `lpu_deviceId`,
  `lpu_user`, `lpu_menus` (`:326-331`), invalidates only cache key `profile` (`:334`), fires
  unawaited `fetchProfile()` (`:337-338`), sets `isLoggedInNotifier = true` (`:340`).
- **Session-expiry detection** (`_isSessionExpired`, `:151-196`): substring list on `Error`/
  `Message`/`msg` fields of Map or List-of-Map (12 phrases, e.g. `session expired`, `invalid token`,
  `logged in from another device`). Deliberately does not match bare "unauthorized".
- **Interceptor** (`:53-108`):
  - `onRequest`: adds browser UA only when host contains `mobileapi` (`:57-59`).
  - `onResponse`: if `_reloginInFlight` → pass through (`:64`). If `_isSessionExpired(data)` →
    logs full response body (`:67`), attempts `_silentRelogin()`; on success increments
    `sessionRefreshes` and **rejects** the original response with a synthetic `DioException`
    (`:70-78`); on failure `forceLogout()` + reject (`:81-89`).
  - `onError`: if `_reloginInFlight` → pass through (`:94`). HTTP 401 → `_silentRelogin()`;
    success increments `sessionRefreshes` and passes the original error on (`:98-99`); failure
    `forceLogout()` (`:101-103`).
- **Silent re-login** (`_silentRelogin`, `:118-149`): returns `false` immediately if
  `_reloginInFlight` (`:119`); 15 s cooldown via `_lastReloginAt` (`:44`, `:121-125`); needs
  `lpu_userId` + `lpu_password` in secure storage; sets `_reloginInFlight = true` then directly
  calls `login(userId, password)` (`:138`); resets flag in `finally` (`:147`).
- **Force logout / state** (`:198-218`): `forceLogout()` → `logout()` then sets static
  `_forceLogoutTrigger.value = true`; `onForceLogout` listenable; `resetForceLogout()`.
- **Logout** (`:680-684`): `_cache.invalidateAll()`, `_storage.deleteAll()`,
  `updateLoginState(false)`. Note `deleteAll` also deletes `lpu_deviceId`; `_deviceIdCache` is not
  cleared in-process.
- **Other methods owned by AuthService**: `fetchProfile` (`:358-440`, cache-first/stale/basic-info
  fetch), `fetchTimetable` (`:444-451` delegate), `fetchMakeupAdjustments` (`:459-467` delegate),
  `fetchAnnouncements` (`:473-481` delegate), `fetchMyMessages` (`:485-493` delegate),
  `fetchAnnouncementDetails` (`:497-506` delegate), `fetchBearerToken` (`:510-546`, cache key
  `bearer_token`, `POST createToken`), `fetchStudentQR` (`:550-581`, cache `student_qr`),
  `umsRequest` (`:585-600`, `POST GetDEx` with encrypted payload), `isLoggedIn` (`:604-607`),
  `validateSession` (`:619-666`), `getUser` (`:668-672`), `getMenus` (`:674-678`).

---

## 3. Session restoration

- Splash gate calls `AuthService().validateSession()` (`lib/main.dart:130`).
- `validateSession` (`auth_service.dart:619-666`):
  - no token → attempts `_silentRelogin()` then returns its bool (`:622-633`);
  - otherwise probes `StudentBasicInfoForService/{userId}/{token}/{deviceId}/null/null` with
    `_probeDio` (`:641-644`), checks `_isSessionExpired`;
  - network/non-401 exception → returns **false** (`:651-653`), so an offline launch with a valid
    stored session lands on `LoginScreen`;
  - rejected → `_silentRelogin()`; true only if it succeeds (`:661-665`).
- On success the splash uses `DashboardScreen`, whose `initState` reads user from secure storage via
  `AuthService.getUser()` in `_load`.

---

## 4. Navigation architecture

- Imperative `Navigator` (no `go_router` in use despite dependency).
- Named routes: only `/login` → `LoginScreen`, `/dashboard` → `DashboardScreen`
  (`lib/main.dart:115-118`).
- `_DockObserver` (`lib/main.dart:26-61`) tracks `modalDepth`; `_mainRoutes` =
  `{'/', '/dashboard', '/timetable', '/profile', '/login'}` (`:24`). Any unnamed route, any
  `PopupRoute`, or any named route not in the set increments depth (dock slides away, `:431-440`).
  `/attendance` is **not** in `_mainRoutes`.
- Dock root switching: `GlobalLayoutState.navigateTo` (`:360-376`): debounce <300 ms, ignores
  same index, sets `_activeIndex` first, `await Future.delayed(50ms)` (`:372`), then
  `pushReplacement(_createRoute(...))` (`:373-375`). `navigateToIndex` (`:338-358`) resolves the
  profile user first (async). `_createRoute` (`:378-404`) is a 300 ms `PageRouteBuilder` with
  horizontal slide from the direction of travel + fade (0.4→1, easeOutCubic).
- Dock UI (`:431-520`): 4 items, height 72, width 75% of screen, black 62% fill, no
  `BackdropFilter`, `LiquidHighlighter` pill (`:481`, class `:541-646`) with spring
  (`mass 1, stiffness 500, damping 48`).
- `TabSwipeArea` (`:692-783`) wraps the 4 tab scaffolds (`index` 0–3): follows finger
  (`Transform.translate`, clamped ±180 px `_maxDrag` at `:704`, `:736-742`), on release a velocity
  threshold `|v| > 300 px/s` (`:705`, `:744-758`) triggers `layout.navigateToIndex`, then a 450 ms
  `Future.delayed` calls `_snapBack` if still mounted (`:763-765`); otherwise snaps back over 200 ms
  (`:714-733`). No displacement threshold, no edge resistance curve.
- Sub-pages: `MenuRouter.open(context, title)` (`lib/utils/menu_router.dart:362-370`) does
  `Navigator.push(MaterialPageRoute(...))` without route settings. `WelcomeScreen`/login navigation:
  `Navigator.pushReplacementNamed('/dashboard')` (`login_screen.dart:178`); logout:
  `pushNamedAndRemoveUntil('/login', false)` (`settings_screen.dart:246`, `main.dart:310`).
- `GlobalLayout._handleForceLogout` (`main.dart:305-321`) clears to `/login` and shows a red
  SnackBar; `_handleLoginStateChange` (`:298-303`) resets `_activeIndex = 0` when logged out.

---

## 5. Screen ownership

- 48 screens in `lib/screens/` (one file per screen), all `StatefulWidget` except `coming_soon`-
  style stateless ones where applicable. Ownership is by `MenuRouter.screenFor(title)`
  (`menu_router.dart`), which maps normalized `MenuText` → screen widget; unknown titles →
  `ComingSoonScreen`.
- Dock owns 4 screens: `DashboardScreen` (index 0), `TimetableScreen` (1), `AttendanceScreen` (2),
  `ProfileScreen(user:)` (3). Each is recreated on every dock switch (pushReplacement).
- `DashboardScreen` additionally opens `MessagesScreen`, `AnnouncementsScreen` and
  `LiquidSearchOverlay` directly (`dashboard_screen.dart`), and `MenuRouter.open` opens all other
  screens.
- Each screen constructs its own service singletons (`AuthService()`, `StudentService()`,
  `AcademicService()`, `FeeService()`, `CampusService()`, `EngagementService()`,
  `AttendanceService(AuthService())`, etc.) and manages its own `_loading/_error/_data` state.
- `AttendanceService` (`lib/services/attendance_service.dart`) is a pure facade delegating to
  `StudentService` to preserve the legacy constructor shape.
- `TimetableScreen` and `DashboardScreen` each independently parse the same timetable rows
  (`TimetableScreen._groupTimetable` `:99-145`, `DashboardScreen._buildTimetable` `:555-660`).

---

## 6. State management

- No state-management framework in practice. `setState(` appears 332 times across `lib/`.
- Per-screen local `State` + `FutureBuilder`/manual `_load()` pattern.
- Shared state is limited to singletons' `ValueNotifier`/`ValueListenable`:
  - `AuthService.isLoggedInNotifier`, static `onForceLogout`, static `sessionRefreshes`
    (incremented at `auth_service.dart:70,98`, **no listener anywhere**), static
    `_forceLogoutTrigger`;
  - `ConnectivityService.isConnected`;
  - `NotificationService.hasUnreadAnnouncements`, `hasUnreadMessages`;
  - `QuickAccessService.selectedItemsNotifier`;
  - `GlobalLayout.isAppReady` (static), `_dockObserver.modalDepth` (top-level final);
  - `LiquidHighlighter`, `TabSwipeArea`, `AnimatedListItem`, `SuccessCheckmark`, `ShimmerLoading`,
    login/profile/coming-soon screens: `AnimationController`s owned by local states.
- `provider` and `flutter_riverpod` are declared but never imported.
- `RefreshIndicator` + manual `_load(forceRefresh: ...)` is the refresh mechanism per screen.

---

## 7. HTTP request lifecycle

1. Screen calls a domain service method (e.g. `StudentService.fetchAttendanceCourses`).
2. Service computes cache key via `ApiClient.cacheKey(name)` → `u:<userId>:<name>`
   (`api_client.dart:121-124`), reads/writes `CacheService` (`student_service.dart:31-48`).
3. On miss it calls `ApiClient.get/post` (`api_client.dart:161-218`), which builds the URL via
   `buildUrl` (`:128-157`, path-param order enum `ParamOrder`, `:14-30`), merges `jsonHeaders`
   and conditional browser UA for `mobileapi.lpu.in`, and calls `_execute` (`:222-274`).
4. `_execute` retries the request closure up to `ApiConfig.maxRetries = 2` with linear backoff
   `400ms × attempt` for transient Dio errors (timeouts/connectionError/unknown with null status)
   (`:232-247`), then maps 401 to `ApiException(isSessionExpired: true)`, badResponse to status
   error, else network error (`:248-263`).
5. Response status checked, body decoded by `_decodeBody` (`:276-299`: passes Map/List through,
   strips BOM from String, `jsonDecode`, else throws non-JSON `ApiException`), then `_checkQuitApp`
   (`:303-320`) looks for `QuitApp == "yes"` on first row → `forceLogout()` + 401 exception.
6. The request itself runs on `AuthService().rawDio`, so the session interceptor (§2) sees every
   response/error. `AuthService` direct `_dio` calls (`login`, `fetchProfile`, `fetchBearerToken`,
   `fetchStudentQR`, `umsRequest`) also carry the interceptor; only `validateSession` uses
   `_probeDio`.
7. `ApiException` (`:69-86`) carries `message`, `statusCode`, `isNetwork`, `isSessionExpired`,
   `body`. Screens surface `ErrorRetryWidget.friendlyMessage(e.toString())`.

No request deduplication/coalescing layer exists; each service call independently hits the cache
or network.

---

## 8. Cache read/write lifecycle

File: `lib/services/cache_service.dart` (singleton, 131 lines).

- Storage: Hive boxes `lpu_cache_data` (`Box<String>`, JSON-encoded values) and `lpu_cache_meta`
  (`Box<int>`, `${key}__ts` epoch ms, `${key}__ttl` ms).
- `set(key, value, ttl)` (`:55-59`): writes data, ts, ttl as three sequential async puts (not
  atomic).
- `get(key)` (`:65-78`): if meta/data missing → null; if `age > ttl` → `await invalidate(key)` then
  null; else `jsonDecode(raw)`.
- `getStale(key)` (`:81-84`): returns decoded raw ignoring ts/ttl (null if key deleted).
- `isExpired(key)` (`:86-91`); `invalidate` (`:95-99`) deletes data + ts + ttl; `invalidateAll`
  (`:101-104`) clears both boxes; `dispose` (`:108-114`) closes boxes and resets singleton.
- TTL constants (`:118-130`): profile 1 h; bearer 55 min; announcements 30 min; timetable 6 h; QR
  10 min; menus 6 h; attendance 15 min; messages 30 min; results/fees/library/placement 30 min;
  general 15 min.
- Callers of the cache:
  - `StudentService._cachedList` (`:31-48`): key via `ApiClient.cacheKey` → per-user
    `u:<userId>:<name>`; on `forceRefresh: false` calls only `CacheService.get` (no `getStale`);
    on miss/fresh-force fetches and `set`s; parses raw JSON rows through the model on every read.
  - `AuthService` legacy global keys: `profile` (`:361,368,438`), `bearer_token`
    (`:512,536,559`), `student_qr` (`:552,576`). These are not per-user scoped.
  - `CacheService.getStale` is called only for `profile` (`auth_service.dart:368`).
- Invalidation: `login` invalidates only `profile` (`:334`); `logout` → `invalidateAll`
  (`:681`); Settings "Clear Cache" → `invalidateAll()` (`settings_screen.dart`).

---

## 9. Data model parsing

- Parsing helpers: `lib/models/model_utils.dart` (97 lines) — `asString`, `asDouble`, `asInt`,
  `asBool`, `asMap`, `asMapList`, `rowsOf`, `isErrorRow`, `cleanRows`, `friendlyDate`;
  tolerant of strings-as-numbers, wrapper keys (`item1`, first-key lists), scalar id normalization.
- 8 model files (`attendance_models`, `announcement_models`, `message_models`,
  `timetable_models`, `academic_models`, `fee_models`, `campus_models`, `engagement_models`):
  every model has a tolerant `fromJson(Map)` that keeps a `raw` map of original fields; read paths
  cache raw JSON and re-parse on read (per README §7/§12).
- Unknown fields are rendered generically by `DynamicFields` (`lib/widgets/dynamic_fields.dart`,
  recursive key:value renderer, strips HTML tags).
- Timetable row filtering/lookup lives in `lib/utils/timetable_parser.dart` (`resolveWeekdayName`,
  `parseMakeupDate`, `makeupEntryForDay`, `isSameDay`).
- Menu title normalization/catalog mapping: `lib/utils/menu_router.dart`.

---

## 10. Rendering and animation architecture

- Neumorphic surfaces: `lib/widgets/neumorphic_surface.dart`.
  - `NeumorphicLighting` (`:11-131`) — 5-layer parameter set + `appLight`/`appDark` presets +
    `copyWith`; 34 `NeumorphicSurface(` construction sites in 21 files.
  - `NeumorphicSurface` (`:134-163`) defaults to `lite = true`, wraps `CustomPaint` in
    `RepaintBoundary`.
  - Lite painter (`_paintLite`, `:289-325`): one capped blur shadow + one blurred light spill +
    surface fill + two **unblurred** inset strokes (1.5 px), no grain, no `Path.combine`.
  - Full painter (`:208-248`, `:257-287`): 3 blurred outer shadows + surface + grain `ImageShader`
    + 2 blurred inner bands using `Path.combine(difference)`.
  - `RepaintBoundary` appears 8 times in `lib/`.
- Global scroll behaviour: `_LenisBehavior` with `BouncingScrollPhysics(parent:
  AlwaysScrollableScrollPhysics())` (`main.dart:91-96`, applied at `:105`).
- Implicit/explicit animations: `AnimatedListItem` (staggered entry; unwraps to plain child after
  completion, `lib/widgets/animated_list_item.dart`), `ShimmerLoading` (`shimmer_loading.dart`),
  `SuccessCheckmark`, `LiquidHighlighter` (custom spring), dock `AnimatedSlide`
  (`main.dart:433-439`), route slide/fade (`main.dart:378-404`), `AnimatedContainer` day chips,
  search overlay reveal (`liquid_search_overlay.dart`).
- 33 `AnimationController` references in 9 files: `login_screen.dart` (12), `main.dart` (6),
  `profile_screen.dart` (5), `success_checkmark.dart`, `shimmer_loading.dart`,
  `liquid_search_overlay.dart`, `animated_list_item.dart`, `coming_soon_screen.dart` (2 each).
- `app_card.dart` glass mode uses `BackdropFilter` σ20 (rare); `OfflineBanner` uses σ12 blur only
  when offline (`offline_banner.dart`).

---

## 11. Theme and design token architecture

- `lib/core/theme/design_tokens.dart` (185 lines): `AppColors` (brand/surface/text/semantic/dock),
  `AppSpacing`, `AppRadius`, `AppTypography` (`SF Pro Display`, logo `Virgo`), `AppShadows`,
  `AppDurations` (fast 150 ms / medium 300 ms / slow 500 ms).
- `lib/core/theme/app_text_styles.dart` (138 lines): named `TextStyle`s from tokens.
- `lib/core/theme/app_theme.dart` (192 lines): `AppTheme.light` only — `ThemeData(useMaterial3:
  true, fontFamily: 'SF Pro Display', ...)`, input decoration padding, button min size 88×48 (see
  README §8 for history).
- Current adherence: 582 `Colors.*` references plus 51 `Color(0x…)` literals across
  `lib/screens`, `lib/widgets`, `lib/core`; e.g. `dashboard_screen.dart:172`
  `const Color(0xFFF2F2F2)` instead of a token; `timetable_screen.dart:204,213`
  `Color(0xFF111111)`. `AppColors` itself still uses deprecated `withOpacity` (4 static fields).
- Dark-mode: scattered `Theme.of(context).brightness == Brightness.dark` checks pick
  `NeumorphicLighting.appDark`, but `AppTheme` only defines a light theme (no `darkTheme`).

---

## 12. Notification lifecycle

- `NotificationService` (`lib/services/notification_service.dart`, singleton, 106 lines):
  - no push/FCM/local notifications. "Notifications" = unread badges only.
  - `hasUnreadAnnouncements` / `hasUnreadMessages` `ValueNotifier<bool>` (`:14-15`).
  - seen-id lists persisted globally in SharedPreferences under `seen_announcements` and
    `seen_messages` (`:11-12`), not scoped per account.
  - `init()` → `refresh()` (`:19-21`); `refresh()` (`:23-58`) loads prefs then sequentially
    `AuthService.fetchAnnouncements()` and `fetchMyMessages()` (each may hit cache/network) and
    marks unread if any id is not in the seen list.
  - `markAnnouncementsAsSeen` / `markMessagesAsSeen` (`:60-84`), `clearAll` (`:99-105`, no callers
    found in `lib/`).
- Triggered from `DashboardScreen.initState` (`dashboard_screen.dart:92`) on every Dashboard
  creation (i.e. every return to the Home tab), and after opening `MessagesScreen` (`refresh()`).

---

## 13. Background tasks

- None. No `workmanager`/`background_fetch`/background isolates/Android services or WorkManager
  entries (manifest only declares INTERNET + CAMERA permissions; `queries` for url_launcher).
- No `WidgetsBindingObserver` / `didChangeAppLifecycleState` anywhere in `lib/` — app does not
  react to background/foreground transitions (no pause of timers/animations, no resume refresh).

---

## 14. Active timers and animation controllers

- `AnimationController` (33 references / 9 files; see §10). Most are screen-local and disposed in
  `dispose()`.
- `Timer.periodic` (2):
  - countdown timer in quiz (`lib/screens/quiz_screen.dart:352-...`, started around `:388`);
  - timed test countdown in `back_to_basics_screen.dart:633`.
- `Future.delayed` (8):
  - `login_screen.dart:90` (80 ms), `:153` (2,500 ms), `:167` (400 ms);
  - `dashboard_screen.dart:98` (`AppDurations.medium` = 300 ms delay before `_load`);
  - `success_checkmark.dart:84` (100 ms); `animated_list_item.dart:44` (per-index stagger delay);
  - `main.dart:372` (50 ms before pushReplacement), `main.dart:763` (450 ms snap-back fallback).
- `LiquidHighlighter` spring simulation (`main.dart:562-571`) runs only on tab change.
- `_TabSwipeAreaState` snap controller 200 ms (`main.dart:714-733`) and `GlobalLayout` dock
  `AnimatedSlide` 220/380 ms (`:433-439`).
- `ShimmerLoading` uses a repeating controller per instance while loading; `_PremiumSplash` repeats
  while splash is visible.

---

## 15. Shared singleton dependencies

| Singleton | File | Static/process-wide state |
|---|---|---|
| `AuthService` | `lib/services/auth_service.dart:21-22` | `_dio`, `_probeDio`, `_reloginInFlight`, `_lastReloginAt`, `_deviceIdCache`, static `sessionRefreshes`, static `_forceLogoutTrigger`, `_isLoggedInNotifier` |
| `ApiClient` | `lib/services/api_client.dart:94-95` | stateless wrapper over `AuthService().rawDio` + secure storage |
| `CacheService` | `lib/services/cache_service.dart:26-27` | two Hive boxes, lazily created singleton |
| `StudentService` | `lib/services/student_service.dart:21-22` | stateless |
| `AcademicService` | `lib/services/academic_service.dart:18-19` | stateless |
| `FeeService` | `lib/services/fee_service.dart:17-18` | stateless |
| `CampusService` | `lib/services/campus_service.dart:12-13` | stateless |
| `EngagementService` | `lib/services/engagement_service.dart:20-21` | stateless |
| `ConnectivityService` | `lib/services/connectivity_service.dart:7-8` | `isConnected`, `_subscription` |
| `NotificationService` | `lib/services/notification_service.dart:7-8` | two `ValueNotifier`s |
| `QuickAccessService` | `lib/services/quick_access_service.dart:6-7` | `selectedItemsNotifier` |
| `BiometricService` | `lib/services/biometric_service.dart:6-7` | none (uses secure storage) |
| Top-level | `lib/main.dart` | `navigatorKey` (`:21`), `_dockObserver` (`:63`), `GlobalLayout.isAppReady` (`:270`) |

---

## 16. Responsibility overlap & circular dependencies

- **Circular imports / ownership**: `auth_service.dart:7` imports `student_service.dart` for
  delegation wrappers; `student_service.dart:9` imports `auth_service.dart` for `fetchBearerToken`
  (`:215`). `ApiClient` imports `AuthService` for `rawDio`; `AuthService`
  uses both its own `_dio` and delegates to services that use `ApiClient`.
- **AuthService is a god-service**: credential store, encryption login, session probe, interceptor
  refresh, profile fetch/cache, JWT bearer token, QR fetch, generic `GetDEx` request and legacy
  timetable/announcements/messages wrappers all live in one 685-line class.
- **Cache key ownership split**: `StudentService`/domain services use per-user
  `u:<userId>:<name>` keys through `ApiClient.cacheKey`; `AuthService` still writes/reads global
  keys (`profile`, `bearer_token`, `student_qr`).
- **Navigation ownership split**: `GlobalLayout` owns dock navigation + `_activeIndex`; each tab
  screen independently wraps itself in `TabSwipeArea(index: …)` (`dashboard_screen.dart:169`,
  `timetable_screen.dart:270`, attendance/profile equivalents); `MenuRouter` owns title→screen
  mapping + icons + catalogue + quick-access filtering.
- **Duplicate timetable consumers**: `DashboardScreen` and `TimetableScreen` each call
  `AuthService.fetchTimetable()`/`fetchMakeupAdjustments()` on their own and parse/group rows
  independently (`dashboard_screen.dart:120-123`, `timetable_screen.dart:76-79`); there is no
  shared repository or in-flight request dedup, so returning to Home re-fetches (cached rows) and
  re-parses; `NotificationService.refresh()` adds two more uncached-from-screens calls.
- **Legacy wrappers**: `AuthService.fetchTimetable/fetchMakeupAdjustments/fetchAnnouncements/
  fetchMyMessages` duplicate the service API with no `forceRefresh` pass-through, causing the
  dashboard/timetable refresh gap.
- **Duplicate routing tables**: `_mainRoutes` in `main.dart` and the route names passed to
  `navigateTo` are only string-matched by convention.
- **Two "seen" stores**: `NotificationService` uses SharedPreferences while everything else uses
  secure storage/Hive; global keys are shared between accounts.
- **Unobserved event channels**: `sessionRefreshes` is incremented but never listened to; internal
  screens never reload after a silent re-login.
