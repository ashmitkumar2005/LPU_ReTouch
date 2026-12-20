# LPU ReTouch — Complete Project Documentation

> **Unofficial** Flutter client for Lovely Professional University (UMS). This README is the single,
> highly-detailed record of the whole project: architecture, every screen/service/model, every API
> endpoint and field, build setup for this machine, performance work, bugs found & fixed, device
> verification log, and known limitations. The deep API reference lives in
> [`docs/OFFICIAL_API_INVENTORY.md`](docs/OFFICIAL_API_INVENTORY.md) (1206 lines).

---

## Table of contents

1. [At a glance](#1-at-a-glance)
2. [Repository facts](#2-repository-facts)
3. [Tech stack & exact versions](#3-tech-stack--exact-versions)
4. [Environment setup on this machine](#4-environment-setup-on-this-machine)
5. [Build / run / test commands](#5-build--run--test-commands)
6. [Project structure (every file)](#6-project-structure-every-file)
7. [Architecture](#7-architecture)
8. [Design system](#8-design-system)
9. [Navigation (dock, routes, swipe-to-switch)](#9-navigation-dock-routes-swipe-to-switch)
10. [Authentication & session lifecycle](#10-authentication--session-lifecycle)
11. [HTTP layer (`ApiClient`)](#11-http-layer-apiclient)
12. [Cache layer](#12-cache-layer)
13. [API coverage by phase (screens ↔ endpoints ↔ fields)](#13-api-coverage-by-phase-screens--endpoints--fields)
14. [Models reference](#14-models-reference)
15. [Widgets reference](#15-widgets-reference)
16. [Performance work](#16-performance-work)
17. [Testing](#17-testing)
18. [Bugs found & fixed (troubleshooting gold)](#18-bugs-found--fixed-troubleshooting-gold)
19. [Known limitations](#19-known-limitations)
20. [Official-app reverse-engineering provenance](#20-official-app-reverse-engineering-provenance)
21. [Troubleshooting playbook](#21-troubleshooting-playbook)
22. [Device verification log](#22-device-verification-log)
23. [Quick location reference](#23-quick-location-reference)
24. [Disclaimer](#24-disclaimer)

---

## 1. At a glance

| Item | Value |
|---|---|
| App name (display) | **LPU ReTouch** (renamed from "LPU Touch"; a few legacy strings/comments may still say LPU Touch) |
| pubspec package | `lpu_touch` (`name: lpu_touch`, version `1.0.0+1`) |
| Android applicationId / namespace | `com.lputouch.lpu_touch` |
| Framework | Flutter 3.41.4 (stable, Dart 3.11.1) |
| Source size | 95 Dart files in `lib/`, ~29,090 lines (incl. `lib/test_*.dart` dev probes) |
| Screens | 48 files in `lib/screens/` |
| Services | 14 files in `lib/services/` |
| Release APK | `build/app/outputs/flutter-apk/app-release.apk` (~72.2 MB, debug-signed — see §19) |
| Backend | UMS WCF service + `mobileapi.lpu.in` (ASP.NET) — **no custom backend, no secrets in repo** |
| Official-app parity | Phases A–F built (see §13); 86 of 185 top-level inventory endpoint names referenced in `lib/` |

**The one discovery that shapes everything:** the official *LPU Touch* app (v23.53) is **not native and
not Flutter** — it is a **Capacitor (Ionic/Angular) WebView app**. All of its API logic is plain
JavaScript in `assets/public/*.js` inside the APK, so its complete endpoint surface could be extracted
statically. Everything in this repo was built from that evidence (never invented): see §20.

---

## 2. Repository facts

| Fact | Value |
|---|---|
| Remote | `https://github.com/ashmitkumar2005/LPU_ReTouch` (origin, fetch+push) |
| Branch | `main` |
| HEAD commit | `10aa314` — "Rename application from LPU Touch to LPU ReTouch" |
| Recent history | `343f519` profile/quick-access polish · `95445f9` premium UI + liquid search + badges · `2f47321` coming-soon/neumorphic/Hive · `fdff6b7` announcements API + neumorphic UI + SF Pro + dock fix · `141470f` dock visibility fix |
| Working tree | **Dirty on purpose** — Phases A–G work (78→81 tests, ~10k new lines) is uncommitted in the tree (18 tracked files modified + many untracked: `docs/`, `lib/models/`, `lib/utils/`, new screens/widgets/tests, `prototype/`, `ai-essay.md`, the `.xapk`). Nothing has been committed/pushed from these sessions. |
| Local clone path | `/mnt/data/Projects/LPU_ReTouch` (also reachable as `~/Projects/LPU_ReTouch` — `~/Projects` is a symlink to `/mnt/data/Projects`) |
| Official XAPK (reference only — do not modify) | `/mnt/data/Projects/LPU_ReTouch/LPU+Touch_23.53_APKPure.xapk` |
| Deep API inventory | `docs/OFFICIAL_API_INVENTORY.md` (1206 lines, 487 endpoint entries) |
| `docs/GOAL_PROMPT.md` | **Referenced by the goal brief but absent from this repo** — the working checklist used was the goal text + the inventory doc. |

---

## 3. Tech stack & exact versions

### Framework / toolchain (this machine)

| Tool | Version / location |
|---|---|
| Flutter | **3.41.4 stable**, revision `ff37bef603`, at `~/flutter` (exact revision in `.metadata`) |
| Dart | 3.11.1 (bundled with Flutter 3.41.4) |
| DevTools | 2.54.1 |
| JDK (build) | **OpenJDK 17** (`jdk17-openjdk`), home `/usr/lib/jvm/java-17-openjdk` — pinned via `flutter config --jdk-dir` because the machine default JDK 27 is too new for Gradle 8.11 / AGP 8.9. Default switched with `archlinux-java set java-17-openjdk` |
| Gradle wrapper | **8.11.1-all** (`android/gradle/wrapper/gradle-wrapper.properties`) |
| Android Gradle Plugin | 8.9.1 · Kotlin Android plugin 2.1.0 · Flutter plugin loader 1.0.0 (`android/settings.gradle.kts`) |
| Android SDK | `~/android-sdk` — platforms **34 / 35 / 36 / 37.0**, build-tools 34.0.0 / 35.0.0 / 36.0.0, platform-tools 37.0.1, cmdline-tools (latest), cmake 3.22.1, all licenses accepted |
| NDK | `27.0.12077973` (pinned in `android/app/build.gradle.kts` — must match sdkmanager `ndk;27.0.12077973`) |
| Java source/target | 17 (`sourceCompatibility`/`targetCompatibility`/`jvmTarget = VERSION_17`) |
| compileSdk / targetSdk | `flutter.compileSdkVersion` / `flutter.targetSdkVersion` (built APK reports **36**) |
| minSdk | `flutter.minSdkVersion` |
| System tools | `android-tools` (adb, pacman), `android-udev`, clang, cmake 4.5.1, ninja, gtk3, mesa + mesa-utils, unzip |

### pubspec dependencies (`pubspec.yaml`)

| Package | Constraint | Used for |
|---|---|---|
| `dio` | ^5.9.2 | All HTTP (UMS + mobileapi) |
| `flutter_secure_storage` | ^10.0.0 | Token, userId, password (silent re-login), deviceId, user JSON, menus, bearer token |
| `shared_preferences` | ^2.3.2 | Quick Access selection, notification read-markers, settings toggles |
| `encrypt` | ^5.0.3 | AES-256-CBC login envelope (`lib/services/lpu_crypto.dart`) |
| `provider` | ^6.1.2 | Declared (legacy) |
| `uuid` | ^4.3.3 | Stable DeviceId generation (`flutter-<uuidv4>`) |
| `device_info_plus` | ^10.1.0 | Declared (device info) |
| `go_router` | ^13.2.0 | Declared (navigation is actually `Navigator` + custom dock — see §9) |
| `url_launcher` | ^6.3.1 | Tappable links in message bodies |
| `cupertino_icons` | ^1.0.6 | iOS-style icons |
| `shimmer` | ^3.0.0 | Declared (app uses its own `ShimmerLoading`) |
| `connectivity_plus` | ^7.0.0 | Offline banner service |
| `hive` + `hive_flutter` | ^2.2.3 / ^1.1.0 | `CacheService` TTL cache |
| `cached_network_image` | ^3.4.1 | Declared |
| `flutter_riverpod` | ^3.2.1 | Declared |
| `local_auth` | ^2.3.0 | Biometric login (settings toggle) |
| dev: `flutter_test`, `flutter_lints` ^3.0.0 | | Tests + lint (`analysis_options.yaml`) |

SDK constraint: `environment.sdk: '>=3.0.0 <4.0.0'`, `publish_to: 'none'`.
Assets: `assets/logo.png`. Fonts bundled (34 MB in `assets/` incl. unused variants):
Virgo (`assets/fonts/virgo.ttf`), SF Pro Display (400/500/600/700), SF Pro Text (400/500/600/700)
under `assets/fonts/sf_pro/` — token names in `AppTypography` (`SF Pro Display`, logo font `Virgo`).

---

## 4. Environment setup on this machine

This machine runs **Omarchy (Arch-based)**. The toolchain was installed from scratch in this project:

```bash
# JDK 17 (system default was 27 — too new for Gradle 8.11)
sudo pacman -S --noconfirm --needed jdk17-openjdk
sudo archlinux-java set java-17-openjdk

# Linux desktop toolchain deps
sudo pacman -S --noconfirm --needed cmake mesa-utils   # ninja/gtk3/clang already present

# Flutter 3.41.4 (exact revision the project was created with, per .metadata)
curl -sL -o flutter_linux_3.41.4-stable.tar.xz \
  https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.41.4-stable.tar.xz
tar xf flutter_linux_3.41.4-stable.tar.xz -C ~          # -> ~/flutter
git config --global --add safe.directory /home/riveror/flutter

# Android SDK side-loaded components into the pre-existing ~/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk
sdkmanager "platforms;android-36" "ndk;27.0.12077973" "cmake;3.22.1"
yes | sdkmanager --licenses

# Tell Flutter where things are (persisted in ~/.config/flutter/settings)
flutter config --android-sdk "$HOME/android-sdk" --jdk-dir "$JAVA_HOME"
```

**Gotcha hit during setup:** a stale pip wrapper `~/.local/bin/cmake` (shebang → deleted
`~/.local/share/mise/installs/python/3.12/bin/python3`) shadowed `/usr/bin/cmake` and broke the
Linux toolchain check. Fixed by renaming `cmake/ccmake/cpack/ctest` → `*.pip-broken.bak` in
`~/.local/bin`. If `cmake` ever reports that interpreter error again, check `which cmake` first.

**Shell exports appended to `~/.bashrc`** (new shells just work; backup at `/tmp/opencode/bashrc.bak`):

```bash
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk
export ANDROID_HOME="$HOME/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export FLUTTER_ROOT="$HOME/flutter"
export CHROME_EXECUTABLE=/usr/bin/chromium
export PATH="$FLUTTER_ROOT/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
export PUB_CACHE="$HOME/.pub-cache"
```

For one-off commands without a login shell, prefix:
`export JAVA_HOME=/usr/lib/jvm/java-17-openjdk ANDROID_HOME=$HOME/android-sdk ANDROID_SDK_ROOT=$HOME/android-sdk PATH=$HOME/flutter/bin:$HOME/android-sdk/platform-tools:$PATH`
Result then: `flutter doctor` → **No issues found!** (Flutter, Android, Chrome, Linux, devices, network all ✓).

---

## 5. Build / run / test commands

```bash
cd /mnt/data/Projects/LPU_ReTouch

flutter pub get                                   # deps (90 pkgs have newer versions — constraints pinned, fine)
flutter analyze                                   # expect: 0 errors (269 info/warning lints are pre-existing style)
flutter test                                      # expect: 81/81 passed (12 test files)
flutter test --update-goldens test/class_card_preview_test.dart test/quick_access_preview_test.dart
                                                # only when painter/visuals intentionally change

flutter build apk --release                       # ~70-170s cold, ~70s warm → build/app/outputs/flutter-apk/app-release.apk (~72 MB)
flutter build apk --profile                       # for perf profiling (not yet needed; see §16)
flutter run -d <device>                           # dev loop (hot reload: r, hot restart: R, quit: q)

# Install + launch (USB or wireless — see §21 for wireless pairing)
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am force-stop com.lputouch.lpu_touch
adb shell am start -n com.lputouch.lpu_touch/.MainActivity
adb exec-out screencap -p > shot.png               # device must be awake/unlocked, app foreground
adb logcat -d | grep -E "FATAL EXCEPTION|E flutter" # 0 FATAL expected (Impeller CanAcceptOpacity warnings are benign)
adb shell "TERM=dumb top -b -n 2 -d 1" | grep lpu_touch   # CPU sampling (gfxinfo is 0 on Impeller — see §21)
```

Notes:
- `android/local.properties` is generated (`sdk.dir`, `flutter.sdk`, build mode) — gitignored, regenerated by Flutter.
- Release signing still uses **`debug` keys** (TODO in `android/app/build.gradle.kts`: *"Add your own signing config"*). A real store release needs a keystore.
- Cold first build downloads Gradle 8.11.1 + AGP/Kotlin deps into `~/.gradle/caches` (~4.8 GB) — subsequent builds reuse it.
- `flutter doctor` must stay green; if the Linux toolchain regresses, check the pip-cmake shadowing (§4) first.

---

## 6. Project structure (every file)

```
LPU_ReTouch/
├── README.md                     ← this file
├── docs/
│   └── OFFICIAL_API_INVENTORY.md 1206-line verified endpoint/field reference (phases A–G contracts)
├── pubspec.yaml / pubspec.lock
├── analysis_options.yaml
├── .metadata                     Flutter 3.41.4 (rev ff37bef603) — do not hand-edit
├── LPU+Touch_23.53_APKPure.xapk  Official app bundle (reference only; analyze in /tmp, never modify)
├── ai-essay.md, prototype/       Unrelated local artefacts (not app code)
├── android/ ios/ linux/ macos/ web/ windows/   Platform runners (Android is the target)
│   └── android/app/build.gradle.kts  namespace/applicationId com.lputouch.lpu_touch, NDK 27.0.12077973,
│                                       Java/Kotlin 17, release signing = debug (TODO)
├── assets/
│   ├── logo.png                  App logo (splash + login)
│   └── fonts/                    virgo.ttf + sf_pro/ (Display/Text/Rounded OTFs; some variants unused)
├── test/                         12 files, 81 tests (see §17)
└── lib/
    ├── main.dart                 App entry: splash router, dock (Home/Timetable/Attendance/Profile),
    │                             LiquidHighlighter, TabSwipeArea, GlobalLayout, force-logout handling (784 lines)
    ├── run_headless.dart         Dev probe entrypoint
    ├── test_dex.dart / test_inf.dart / test_io.dart / test_ums.dart   Scratch API probes (not shipped UI)
    ├── core/theme/
    │   ├── design_tokens.dart    AppColors / AppSpacing / AppRadius / AppTypography / AppShadows / AppDurations
    │   ├── app_text_styles.dart  SF Pro text styles (largeTitle…caption, logoLpu/logoTouch, navBarTitle…)
    │   └── app_theme.dart        Material3 ThemeData (see §8 for the two historic bugs in here)
    ├── services/                 (14 files — §7/§11–13)
    │   ├── api_client.dart       ApiConfig + ParamOrder + ApiClient (timeouts/retry/QuitApp/non-JSON)
    │   ├── auth_service.dart     Dio singleton, session interceptor, PVR login, silent re-login, validateSession
    │   ├── student_service.dart  Phase A: attendance/detail/rectification/timetable/makeup/announcements/messages
    │   ├── academic_service.dart Phase B: results/marks/report-card/seating/admit/exam-att/quiz/events + quiz submit
    │   ├── fee_service.dart      Phase C: statement/head-wise/receipts/balance/consent/undertaking/FeeExt/DEApp
    │   ├── campus_service.dart   Phase D: library/hostel-leave/placement/transport/doctor/visitor/no-dues/inventory/certificates/mess-laundry
    │   ├── engagement_service.dart Phase E/F/G: RMS/teacher-leave/minor-polling/EduRev/gamification/thrive/feedback/BackToBasics/holidays
    │   ├── attendance_service.dart  Facade over StudentService (keeps old constructor shape)
    │   ├── cache_service.dart    Hive TTL cache (boxes lpu_cache_data / lpu_cache_meta)
    │   ├── lpu_crypto.dart       AES-256-CBC envelope for PVR login
    │   ├── biometric_service.dart  local_auth wrapper (enable/check/authenticate)
    │   ├── connectivity_service.dart  connectivity_plus → OfflineBanner
    │   ├── notification_service.dart  Unread badges (announcements/messages seen-lists)
    │   └── quick_access_service.dart  Pinned Quick Access titles (SharedPreferences)
    ├── models/                   (9 files — §14)
    │   ├── model_utils.dart      asString/asDouble/asInt/asBool/asMap/asMapList/isErrorRow/cleanRows/friendlyDate
    │   ├── attendance_models.dart, announcement_models.dart, message_models.dart, timetable_models.dart
    │   ├── academic_models.dart, fee_models.dart, campus_models.dart, engagement_models.dart
    ├── utils/
    │   ├── menu_router.dart      MenuText → screen mapping, icons, builtInMenus, catalog(), filterQuickAccess()
    │   └── timetable_parser.dart resolveWeekdayName / parseMakeupDate / makeupEntryForDay / isSameDay
    ├── widgets/                  (13 files — §15)
    └── screens/                  (48 files — §13)
```

Line counts (key files): `main.dart` 784 · `engagement_service.dart` 748 · `auth_service.dart` 685 ·
`campus_models.dart` 597 · `academic_models.dart` 540 · `campus_service.dart` 540 ·
`fee_models.dart` 482 · `academic_service.dart` 466 · `menu_router.dart` 371 · `api_client.dart` 321 ·
`fee_service.dart` 311 · `student_service.dart` 267 · others smaller. `lib/` total ≈ 29,090 lines (95 Dart files).

---

## 7. Architecture

```
Screens (lib/screens/*)                Widgets (neumorphic, record lists, dynamic fields…)
        │  call
        ▼
Domain services                        lib/services/{student,academic,fee,campus,engagement}_service.dart
  - tolerant models (lib/models/*)     - per-user Hive cache (raw JSON cached, parsed on read)
  - every screen: skeleton + retry + empty + pull-to-refresh
        │  all HTTP goes through
        ▼
ApiClient (lib/services/api_client.dart)
  ApiConfig bases · ParamOrder URL building · timeouts · retry(2) · BOM/non-JSON handling
  QuitApp=="Yes" → forceLogout · conditional browser UA (mobileapi only)
        │  uses
        ▼
AuthService.rawDio (session interceptor Dio)
  - onResponse: session-expired phrases → silent re-login (cooldown 15s) or forceLogout
  - onError 401 → silent re-login or forceLogout
  - onRequest: browser UA **only** when host contains 'mobileapi'
        │
        ├── UMS:  https://ums.lpu.in/umswebservice/umswebservice.svc   (token in URL path)
        └── mobileapi: https://mobileapi.lpu.in  (Authorization: Bearer <JWT from createToken>)
```

Key design decisions:
- **One HTTP choke point.** Older per-method Dio calls in `AuthService` now delegate to
  `StudentService`/`ApiClient` (`fetchTimetable`, `fetchMakeupAdjustments`, `fetchAnnouncements`,
  `fetchMyMessages`, `fetchAnnouncementDetails` are thin wrappers). `AttendanceService` is a facade.
- **Models are tolerant by construction** (`model_utils.dart`): UMS mixes strings/numbers, sends
  `Error:""` on success, wraps lists as `{item1:[...]}` or `{<firstKey>:[...]}`, and double-encodes
  JSON. Every model keeps `raw` so unknown fields can still be rendered by `DynamicFields`.
- **Cache raw JSON, parse on read.** Services cache `List<Map>` (per-user key `u:<userId>:<name>`)
  and map through models on both fresh and cached reads — caching model objects caused a cast bug
  during development (Hive returns decoded JSON), fixed by this pattern.
- **No state-management framework in practice** — screens are `StatefulWidget` + `setState`;
  `provider`/`riverpod`/`go_router` are declared in pubspec but navigation is `Navigator` +
  the custom dock (below). This matches the official app's simpler model and keeps the bundle lean.
- **Never invent payloads.** Unknown shapes render via `DynamicFields` (recursive key:value);
  write flows were only wired where the official bundle shows the exact body (see §13/§18).

---

## 8. Design system

Files: `lib/core/theme/design_tokens.dart`, `app_text_styles.dart`, `app_theme.dart`. **Keep using
these tokens for all new UI** (user tunes visuals later; structure stays).

**Colors (`AppColors`)** — brand `primaryBlue #2050E4`, `primaryBlueLt #3B82F6`, `brandOrange #F26522`,
`brandOrangeGlow #FF8C00`; surfaces `bgDashboard #F9F9F9`, `bgWhite`, `bgLogin #D6DBE6`,
`splashDark #0D1B2A / splashDarkMid #1A2F4A`; text `textPrimary #0F172A`, `textSecondary #1E293B`,
`textTertiary #6B7280`, `textHint #9CA3AF`; semantic `error #B91C1C`, `success #10B981`, `warning #FF9500`;
glass `cardGlass` white 70%; profile gradients, dock colors (`dockBg` black, `dockCenterBg` primaryBlue)…

**Spacing (`AppSpacing`)** — `xs4 sm8 md12 lg16 xl20 xxl24 xxxl32 huge40 massive48`,
`screenH = xxl (24)` standard screen padding, `dockBuffer = 120` bottom padding above the dock.
**Radius (`AppRadius`)** — sm8 md12 lg16 xl20 xxl24 pill100 + `rSm…rPill` helpers.
**Type (`AppTypography`)** — SF Pro Display; sizes caption11 footnote13 subhead15 body17 title3 20 / title2 22 /
title1 28 / largeTitle 34; logo font `Virgo`. `AppTextStyles` mirrors these (headline, body, subhead,
footnote, caption, buttonLabel, navBarTitle, logoLpu/logoTouch…).
**Shadows (`AppShadows`)** — `cardSoft`, `cardElevated`, `modal`. **Durations** — fast 150ms, medium 300ms, slow 500ms.

**Two historic theme bugs (now fixed — don't reintroduce):**
1. `inputDecorationTheme.contentPadding` was `EdgeInsets.zero` → every bare `TextField` collapsed to
   invisible lines. Now `symmetric(horizontal: 12, vertical: 12)`.
2. `elevatedButtonTheme.minimumSize` was `Size(double.infinity, 52)` → inside a `Row`, the button's
   infinite min-width starved sibling `Expanded` fields to zero width (all search bars were blank).
   Now `Size(88, 48)`. Full-width buttons still work via their `SizedBox(width: double.infinity)` wrappers.

**Neumorphic surface** (`lib/widgets/neumorphic_surface.dart`): `NeumorphicLighting` has 5 independent
layers (ambient/cast/outer-light blurred shadows, inner light/dark bands, grain) + `appLight`/`appDark`
presets + `copyWith`. **Default is now `lite: true`** — 1 capped-blur shadow + light spill + 2 unblurred
inset strokes, no grain shader, wrapped in `RepaintBoundary` (see §16). Pass `lite: false` only for hero
surfaces when the full painter is explicitly wanted.

---

## 9. Navigation (dock, routes, swipe-to-switch)

- **Named routes:** only `/login` and `/dashboard` are registered in `MaterialApp.routes`;
  `/timetable`, `/attendance`, `/profile` exist as *route names* on pushed `PageRouteBuilder`s.
  `_mainRoutes = {'/', '/dashboard', '/timetable', '/profile', '/login'}` drives `_DockObserver`
  (dock hides on any other/pushed route — `modalDepth` slides it away).
- **Dock (4 tabs):** Home(0) → `DashboardScreen`, Timetable(1) → `TimetableScreen`,
  Attendance(2) → `AttendanceScreen`, Profile(3) → `ProfileScreen(user:)` (user fetched async).
  `LiquidHighlighter` pill animates with a spring (`SpringDescription mass 1 stiffness 500 damping 48`),
  inside a `RepaintBoundary`. Dock height 72, pill 52×48. (The live `BackdropFilter` blur was removed — §16.)
- **`navigateTo()`** debounces taps <300ms apart and ignores same-tab taps; routes use `pushReplacement`
  with `AppDurations.medium` (300ms).
- **Swipe-to-switch (`TabSwipeArea`, in `main.dart`):** wraps the four tab Scaffolds. The page
  **follows your finger** (clamped ±180px `Transform.translate`); on release a fling (>|300| px/s)
  navigates: left = next tab, right = previous (clamped 0–3); short drags snap back over 200ms.
  If navigation is debounced, it snaps back after 450ms. Horizontal scrollables (day selector,
  TabBars) still win the gesture arena inside their bounds.
- **Directional slide transition:** `_createRoute` now slides the incoming page in from the correct
  side (forward: from right `Offset(1,0)`; back: from left `Offset(-1,0)`) + fade 0.4→1, easeOutCubic,
  300ms — replacing the old fade+scale(0.97) transition. Verified mid-transition on device.
- **`GlobalLayout`** (app `builder:`) layers: child page → `OfflineBanner` → dock (when
  `isAppReady` && logged in, hidden by `modalDepth`). It listens to `AuthService.onForceLogout`
  (clears stack → `/login` + red snackbar) and login-state changes (reset to Home on logout).
- **`MenuRouter`** (`lib/utils/menu_router.dart`): normalised-title → screen mapping for every
  `MenuText` (Announcements, Messages, Attendance, Rectification, Time table/Makeup, Result/View Marks,
  Report Card, Seating Plan, Admit Card, Exam Attendance, Quick Quiz, Events, Fees/Fee Statement/Fee Receipt,
  Fee Extension, Fee Undertaking, Library, Hostel & Leave, Placement, Transport, Doctor Appointment,
  Visitor Gate Pass, No Dues, Inventory, Certificates, Mess & Laundry, RMS/log/status, Teacher on Leave,
  Minor Polling, EduRev, Gamification, TenToThrive, Feedback, Sample Papers, Continue Fee, BackToBasics,
  Exam Tasks, Phone Directory, Holidays, Appointments). Unknown titles open `ComingSoonScreen(featureName, icon)`.
  - `builtInMenus` guarantees Phase B–G screens are listed even if UMS `MenuList` omits them (deduped).
  - `catalog(umsMenus)` merges UMS list + built-ins (deduped by normalised title, drops
    `OutAppBrowser`/empty) — feeds dashboard, search overlay and Quick Access settings.
  - `filterQuickAccess(menus, selected)` — pinned-title selection **without** `firstWhere(orElse: null)`
    (that threw at runtime on the typed catalogue list — the red-screen crash, now regression-tested).
  - `featureIcons` map doubles as documentation of every menu entry + icon.
- **Quick Access:** defaults `['Attendance','Time table','View Marks','Fee Statement','Result','Assignment (CA)']`,
  max **8** pinned, persisted under SharedPreferences key `custom_quick_access_v1`
  (`QuickAccessService.selectedItemsNotifier`). Settings screen edits with search + pinned-first sort + Reset.

---

## 10. Authentication & session lifecycle

**Login (`AuthService.login`, `lib/services/auth_service.dart`)**
1. DeviceId = persisted `flutter-<uuidv4>` (generated once per install in secure storage key
   `lpu_deviceId` — *never* regenerate per login; UMS binds the session to it. The two old defects —
   timestamp-based IDs and the shared literal `'flutter-123'` fallback — are documented in-code and fixed.)
2. Payload `{UserId, password, Identity: 'aphone', DeviceId, PlayerId: 'null'}` is AES-256-CBC encrypted
   via `LpuCrypto.encryptPayload(data:, url: 'milkyway', action: 'post')` → envelope `{v: ivBase64, d: cipherBase64}`
   (key lives in `lib/services/lpu_crypto.dart`; payload adds `guest: 'ums.lovely.university'`, `guestcount: '20.87'`).
3. `POST …/umswebservice.svc/PVR` → `PVRResult` (JSON string) parsed; first item with non-empty
   `AccessToken` wins. Stored in secure storage: `lpu_token`, `lpu_userId`, `lpu_password`,
   `lpu_deviceId`, `lpu_user` (merged profile JSON incl. `RegNo`, `ExtractedName`), `lpu_menus` (raw PVRResult).
   Legacy key `lpu_userType` was read by old code; current services derive type from the user map.

**Session keeping-alive**
- The Dio interceptor (`_setupInterceptors`) watches responses: precise session-expired phrases
  (`session expired`, `token expired`, `logged in from another device`, …) in `Error`/`Message`/`msg`
  fields trigger **silent re-login** (one in-flight max, 15s cooldown, bumps `sessionRefreshes`
  so screens reload) or `forceLogout()` → `logout()` clears **all** secure storage + **all** Hive cache.
  A bare "unauthorized" substring deliberately does *not* count (it wiped sessions spuriously before).
- HTTP 401 → same silent-relogin path.
- `validateSession()` (splash gate) probes `StudentBasicInfoForService/{userId}/{token}/{deviceId}/null/null`
  with the interceptor-free `_probeDio` so rejection doesn't wipe storage first; on rejection it tries
  silent re-login (UMS keeps ~one live session per student — signing in elsewhere evicts this device).
- **Single-session reality:** logging in from a second tool (e.g. a host-side probe script) evicts the
  app's token; silent re-login normally recovers it — unless PVR answers 403 (see UA note below), in
  which case the login screen appears with "LPU server is temporarily down."
- `QuitApp == "Yes"` on any list/object response = revoked session → `ApiClient` calls `forceLogout()`.
- `logout()` clears Hive + secure storage and flips `isLoggedInNotifier`; `GlobalLayout` resets to Home.

**Bearer token (mobileapi JWT)**
- `fetchBearerToken()`: Hive cache `bearer_token` (55 min TTL) → secure storage `lpu_bearer_token`
  → `POST https://mobileapi.lpu.in/security/createToken` `{userName, password}` → `token` → stored as `'Bearer <jwt>'`.
  **UA rule (critical):** mobileapi returns **403** to Dio's default User-Agent, so requests to
  `mobileapi.lpu.in` get a browser UA; `ums.lpu.in` (PVR/.svc) returns **403 to the browser UA**, so
  UMS requests must *not* carry it. Implemented conditionally in both `ApiClient` (per-URL) and the
  `AuthService` interceptor (per-host). Verified live both ways (host probe: createToken 200 with browser UA;
  app: PVR 200 without it, createToken 200 with it).
- QR (`fetchStudentQR`): `GET …/api/Student/GetProfile` with Bearer → `item1[0].data`, cached 10 min.
  Note: one legacy path double-prefixes `Bearer ` — verify before relying on QR refresh.

**Profile fetch** (`fetchProfile`): cache-first (1h) → stale-while-revalidate → network
`StudentBasicInfoForService/.../null/null`; merges into `lpu_user`, derives `ExtractedName`
(StudentName → Name → FullName → FirstName → RegNo). Errors in the payload (`Error` field) are ignored.

---

## 11. HTTP layer (`ApiClient`)

`lib/services/api_client.dart` (321 lines):

- **`ApiConfig`** — bases: UMS `https://ums.lpu.in/umswebservice/umswebservice.svc`,
  mobile `https://mobileapi.lpu.in`; `pvrUrl`, `dexUrl`, `createTokenUrl`; timeouts
  connect 20s / receive 30s / send 20s; retry budget 2 (backoff 400ms × attempt) for
  transient failures only (timeouts/connection/no-status); `jsonHeaders`;
  `browserUserAgent` + `isMobileApiHost(url)` (conditional-UA rule above).
- **`ParamOrder`** — the token position varies per endpoint (**always verify in the inventory doc**):
  | Value | Path shape | Examples |
  |---|---|---|
  | `userIdTokenDeviceId` | `/{userId}/{token}/{deviceId}` | timetable, attendance list, announcements, messages, fee statement/head-wise |
  | `tokenDeviceIdUserId` | `/{token}/{deviceId}/{userId}` | makeup, Profile, rectification trio, library *, ODL marks, assignment marks, admit card, quiz counts, exam tasks, appointments, phone directory |
  | `userIdTokenDeviceIdCourseCode` | `/{userId}/{token}/{deviceId}/{courseCode}` | `StudentAttendanceDetailForService` only |
  | `none` | no credentials appended | login/PVR, security, public/mobileapi Bearer calls |
  
  \* Library UMS endpoints 404 server-side in both orders (probed live) — see §19.
- **`ApiClient`** (singleton): reads creds from secure storage (`readToken/readUserId/readDeviceId`,
  async getters `token/userId/deviceId`), `cacheKey(name)` → `u:<userId>:<name>`,
  `buildUrl(endpoint, order:, courseCode:, suffix:)` (absolute URLs pass through),
  `get(...)` / `post(...)` with query params + extra headers, shared `_execute`:
  retry transient errors → status check → `_decodeBody` (Map/List passthrough; String → BOM-strip →
  `jsonDecode`, else `ApiException('Unexpected non-JSON response…')` with body preview) →
  `_checkQuitApp` (first row `QuitApp: Yes` → forceLogout + session-expired exception).
  `ApiException` carries `message`, `statusCode`, `isNetwork`, `isSessionExpired`, `body`.
  Uses `AuthService().rawDio` so the session interceptor (silent re-login) applies everywhere.

---

## 12. Cache layer

`CacheService` (`lib/services/cache_service.dart`, Hive boxes `lpu_cache_data` + `lpu_cache_meta`):
`set(key, value, ttl:)`, `get(key)` (null if stale, evicts), `getStale(key)` (SWR), `isExpired`,
`invalidate`, `invalidateAll`. Must `init()` before `runApp` (done in `main()`).

| TTL constant | Value | Used by |
|---|---|---|
| `profileTTL` | 1 h | profile |
| `bearerTokenTTL` | 55 min | JWT (60 min expiry) |
| `announcementsTTL` | 30 min | announcements |
| `timetableTTL` | 6 h | timetable + makeups |
| `qrDataTTL` | 10 min | student QR |
| `menusTTL` | 6 h | menus (legacy key) |
| `attendanceTTL` | 15 min | attendance list/detail |
| `messagesTTL` | 30 min | messages |
| `resultsTTL` | 30 min | results/marks/report-card/seating/admit/exam-att/quiz |
| `feesTTL` | 30 min | fee statement/head-wise/balance/receipts/DEApp |
| `libraryTTL` | 30 min | library issued/data/location |
| `placementTTL` | 30 min | drives/summaries |
| `generalTTL` | 15 min | events, RMS, doctors, visitor, no-dues, inventory, certificates, EduRev, gamification, thrive, feedback, holidays, phone directory, exam tasks… |

Legacy keys still in use by `AuthService` paths: `profile`, `bearer_token`, `student_qr`, `my_messages`.
Domain services cache under `u:<userId>:<name>` (e.g. `u:12505327:attendance_courses`) — per-user isolation.
`logout()` nukes everything. Settings → Clear Cache now actually calls `invalidateAll()`.

---

## 13. API coverage by phase (screens ↔ endpoints ↔ fields)

Base UMS = `https://ums.lpu.in/umswebservice/umswebservice.svc`; CIO/A = `userId/token/deviceId`;
CIO/A-rev = `token/deviceId/userId`; **M** = mobileapi Bearer (`Authorization` header). Every screen below
has skeleton + retry + empty + pull-to-refresh unless noted. Deep field contracts: `docs/OFFICIAL_API_INVENTORY.md`.

### Phase A — attendance / timetable / makeup / announcements / messages (`student_service.dart`)
| Screen | Endpoints | Fields rendered |
|---|---|---|
| Attendance (`attendance_screen.dart`) | `GET StudentAttendanceForServiceNew` (CIO/A) | CourseCode, CourseName, CourseType, Faculty, Group, Section, Room, RollNumber, Last_Date, DutyLeave, BatchYear, Name, Total/Total_Attd/Total_Delv/Total_Perc |
| Attendance detail (`attendance_detail_screen.dart`) | `GET StudentAttendanceDetailForService/{userId}/{token}/{deviceId}/{courseCode}` | AttendanceCode (P/A), AttendanceDate, AttendanceType, AttendanceTime, BlockReason (≠OK), Name, LoginName + extras |
| Rectification (`attendance_rectification_screen.dart`) | `CheckLeaveAuthorityExists` (rev), `GetAttendanceRectificationReasons` (rev), `GetMyAttendanceRectificationRequest` (rev), `GetCurrentDateTime`, `POST SaveAttendanceRectification` body `{AccessToken, deviceId, EmpCode, Type:"S", RectificationDate, ReasonId, Remarks, TimeIn, TimeOut}` → `SaveAttendanceRectificationResult.ReturnValue` (≥2 ok) | reasons `{Id, Description}`; requests `{RectificationId, Emp_name, EmpCode, RectificationDate, InTime, OutTime, Description, Status}`; reason 9=in-punch, 10=out-punch |
| Timetable (`timetable_screen.dart`) | `StudentTimeTableForService` (CIO/A) + makeup merge | AttendanceDay (fallback WeekDay/Day 1–7; placeholder `Day==0`/`NA` dropped), AttendanceTime, Description `C:/G:/R:` parsing |
| Makeup (merged in timetable + dashboard) | `GET GetMakeupandAdjustmentforStudents` (**rev order**) | CourseCode, GroupNo, AttendanceType, Category, LectureTime, RoomNo, SectionNo, MakeupAdjustmentBy, MakeupAdjustmentDate (tolerant multi-format parse, no weekday field) |
| Announcements (`announcements_screen.dart`) | `GetAnnouncementsForServiceNew/{userId}/{token}/{deviceId}/S` | AnnouncementId, Subject, Description, Category, EntryDate, UploadDate/UpdateDate, UploadedBy, DisplayByOrder, IsNew, IsOdl, RoleType, Tab; details via mobileapi `Announcement/GetAnnouncementDetails?AId=&tbl=` |
| Messages (`messages_screen.dart`, `message_history_screen.dart`) | `StudentMyMessagesForService` (CIO/A); `POST GetMyMessagesHistory {AccessToken, deviceId, LoginName, Subject, Description}` → `{GetMyMessagesHistoryResult:[…]}` | Subject, Detail, Announcement, Name, RouteName, SrNo, TotalMessages; history rows Subject/Announcement/Detail/RouteName |

### Phase B — results / report card / seating / admit / exam-att / quiz / events (`academic_service.dart`)
| Screen | Endpoints | Fields |
|---|---|---|
| Results (`results_screen.dart`, 5 tabs) | `StudentResultForService`, `StudentResultMarksForService`, `StudentReappearResultForService` (CIO/A); `GetODLStudentAllMarks`, `GetStudentAcademicTaskMarks` (rev); M: `Student/GetStudentMarks`, `Student/GetStudentResult` | RomanTerm/CourseCode/Course/TermPercentOrTGPA(+CGPA fallback)/GradeOrMarks; Termid/CourseCode/Coursename/ExamType/MarksObtd/MarksMax/WMarksObtd/WeightMarksMax; reappear DetailTerm; ODL MarksType/MaximumMarks/Wt*; tasks Title/Category/MarksObtained/MaxMarks/Reason/MarksOBT/MarksPercentage/FileUrl |
| Report Card (`report_card_screen.dart`) | M: 13× `StudentReportCard/<method>?Reg={userId}` | Each section rendered recursively (see inventory for bindings: SName, School, Attended, FeeBalance, Fathername, Snap, Semester, TGPA, MarksObt/Max, CourseCode/Name, ExamDate, UmcReason/Decision, mentor/calling/contacts…) |
| Seating Plan (`seating_plan_screen.dart`) | M: `Student/SeatingPlan` | date, time, roomNo, courseCode, courseName, reportingTime, defaulterDetail (+examType/instructions extras) |
| Admit Card (`admit_card_screen.dart`) | `GetStudentAdmitCard` (rev) | CenterCode/LCCode, Centername, CenterAddress; Name/RegdNo/PName/ECode; Courses[{CourseCode, Term, EDate, ExamType, ReportingTime, ExamTimings}] |
| Exam Attendance (`exam_attendance_screen.dart`) | M: `Student/DisplayExamAttendance` `{item1:[…]}` | courseCode, courseName, termId, examType, examDate, examTiming, seat, status |
| Sample Papers (`sample_papers_screen.dart`) | M: `Student/GetSamplePaper` `{item1:[…]}` | semester grouped; courseCode, courseTitle, fileUrl (copy-link action) |
| Quiz (`quiz_screen.dart`) | `GetQuizCount`, `GetLectureQuizCount/{subject}`, `GetQuickQuizCompletedQuizs/{subject}`, `GetQuickQuizQuestions/{quizId}/{lectureType}` (all rev); **submit:** `POST SaveQuickQuizResponse`, `POST InsertQuickQuizResponse` (XMLData bodies — §18) | Subjects CourseCode/Name; items QuizId/LectureType/LectureDate/LectureFromTime/NoOfQuestions/RightAnswers/LectureNumber/FacultyLogin/AlongWithFeedback; questions QuestionText + options[{Id, OptionText}]; per-question `TimeAllowedInSeconds` countdown |
| Events (`events_screen.dart`) | `GetEventsListingForService/{userId}/F/{token}/{deviceId}` | Title, Venue, EventDate, EventTime, Description/Content |

### Phase C — fees (`fee_service.dart`)
| Screen | Endpoints | Fields |
|---|---|---|
| Fees hub (`fees_screen.dart`, 4 tabs) | `GetFinYearReceipt` (rev), `StudentAccountStatmentForServiceNew/{year}` (CIO/A), `StudentAccountStatmentHeadWise` (CIO/A), `GetFeeReceipt/{token}/{deviceId}/{userId}/{AccountCode}/{FinYear}/{ReceiptNo}` (rev+suffix), M: `Student/GetFeeBalance` | Statement: YearName/Narration/Balance/Date/Amount/Type (+FinYear); HeadWise: Term/FeeHead/DueAmount/PaidAmount/Scholarship/BalanceAmount grouped per term (Paid iff balance==0); Balance: balance/lastDate/term |
| Receipt (`fee_receipt_screen.dart`) | above | ReceiptNumber/Date, RegisterationNumber, Paymentmode, TotalReceiptAmount, WordAmount, ProgramName, OfficialCode, Name, FatherName, Feeaccountcode, Term, Year, Dddate, Drawnon, PayableAt |
| Fee Extension (`fee_extension_screen.dart`) | M: `FeeExt/GetFeeExtensionCategory`, `GetFeeBalance/{regNo}`, `GetFeeSchedule/{regNo}`, `GetFeeDateExtensionRecord/{regNo}`, `GetFeeExtensionStudentDetails/{regNo}`, `GetFeeDateExtensionPopup`, `POST SaveStudentFeeExtension`, `POST UpdateStudentFeeExtensionConsent` | categories `{id,name}`; balance feeHead/term/feeAccountCode/debit/credit/creditPer/balance/net; schedule start/last/lateFeeCharges/termType; records requestID/feeExtensionDate/category/approvalStatus/approved* |
| Undertaking (`fee_undertaking_screen.dart`) | M: `POST Student/FeeUndertaking {FeeBalance, Remarks}`, `POST Student/SaveFeeConsent {feePayDate, feeBalance}` | Official reason values: `paid_but_not_updated`, `scholarship_not_updated`, `sports_cultural`, `term-off`, `scholarship_cancelled`, `pep_fee_pending`, `other` (free text) |
| Continue Fee / DEApp (`continue_fee_screen.dart`) | `POST apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee {regno}`; `GET …/GetDEPaymentLink?RegistrationNumber=&StudentName=&Email=&Mobile=&caTotalFee=&frmcontinuefee_Session=` | `feeDetails.{message, lst{programFee, examFee, latefee, registrationNumber, studentName, admissionSession, …}}`, `userPaids[]`; total = program+exam+late |

### Phase D — campus (`campus_service.dart`)
| Screen | Endpoints | Fields |
|---|---|---|
| Library (`library_screen.dart`) | `GetLibraryLocation` (rev)*, `GetLibraryBookSearch/{…}/{lib}/{title}/{author}` (rev)*, `GetLibraryBookDetail/{titleId}/{library}` (rev)*, `GetUserLibraryBook` (rev)*, M: `Student/GetLibraryData` | Search: Title/AuthorName/PublicationYear; Issued: Title/Author/Library_Location/AccNo/DaysLeft/Due_Date; LibraryData: bookTitle/accession/author/location/daysleft/issueDate/returnDate. \*UMS library endpoints **404 server-side** (probed both orders); mobileapi path works. |
| Hostel & Leave (`hostel_screen.dart`, 5 tabs) | M: `HL/GetLeaveBalance/{1\|3}`, `GetLeaveRecord`, `GetLeaveType`, `GetReasonType/{id}`, `GetLeaveTypeDates/{id}`, `GetLeaveGateStatus?leavetypeid=`, `GetStudentInfo`, `GenerateLeaveOTP`, `ValidateLeaveOTP/{otp}`, `POST InsertLeaveApplication`, `Student/GetHostelAtt` | Balance total/availed/balance; records name/leaveType/status/checkIn/checkOut/dateOfLeaving/dateOfReturn/reasonType; hostel attendance roomNumber/studentName/vid/attendanceCode/roomNo/verificationId; **Apply tab payload** `{fromDate, leaveType, relativeNo, resonOfLeaving, toDate, visitPlace, address, OTP}` (dates `yyyy-MM-dd HH:mm`) |
| Placement (`placement_screen.dart`, 5 tabs) | `GetPlacementDetails`, `GetRecentDrives`, `GetDriveResult` (CIO/A), `GetDrivesandRounds` (rev) + `GetPreviousRounds/{driveId}/{roundId}` (rev), `GetPlacementSelectionStatus` (rev), M: `Student/GetDriveSummaryAll/Total` | CompanyName/DriveCode/Venue/StreamName/SalaryPackage/Stream/DriveDate/Selected; rounds RoundName; summary driveType/eligible/registred/participated/resultDeclared/selected/companyName/salaryPackage |
| Transport (`transport_screen.dart`) | M: `Student/GetBusRoutes`, `GetPickUpPoint/{routeId}`, `GetTransportSession` (`{item1:[…]}`) | routes routeId/routeName/annualFee/sessionName; pickup stationId/stationName/charges; session transportSessionID/trasportSession/cityFullName/stationName/feecharges |
| Doctor (`doctor_screen.dart`) | `GetDoctors` (rev), `GetDoctorData/{doctorId}/{M-D-YYYY}` (rev), `POST SaveAppointment {AccessToken, deviceId, LoginName, Name, DoctorName, SelectedDate, DoctorId, SelectedSlot, Description}` → `SaveAppointmentResult.ReturnValue` | Specialization(+Id)/DoctorName/Name/UmsId; slots Day/FromTime/ToTime/Name; date format `month-day-year` unpadded |
| Visitor Pass (`visitor_pass_screen.dart`) | `GetVisitorPassListing` (CIO/A), `GetVisitorPassCategory/{loginType}` (rev), `GetVisitorPassSubCategory/{categoryId}` (rev), `POST SaveVisitorGatePassRequest`, `POST UpdateVisitorPass {AccessToken, deviceId, LoginName, VisitorID, Action:"C"}` → `UpdateVisitorPassResult.ReturnValue` | GatePassNo/ScheduledDate/Name/NumberOfPersons/Address/Phone/EarlierVisit/VehicleType/VehicleNo/PurposeOfVisit/ScheduledTime/DatetimeOut/IsCancelled/CategoryName; create body = 24-field `gatepassdata` (incl. VehicleType `2 Wheelers`/`4 Wheelers`/`No Vehicle`) |
| No Dues (`no_dues_screen.dart`) | `GetStudentNoDues` (CIO/A) → `{NoDueId:[…]}` (scalar or object ids normalised); `GetStudentNoDueDetails/{noDueId}` (rev) | Clearance, ResponsilbeDepartment, AuthorityName, AuthorityRemarks, RemarksBy, RemarksTimestamp, Status, ResponsiblePerson, Name, ContactNo, NoDueSheet, Additional |
| Inventory (`inventory_screen.dart`) | `GetInventoryReport` (rev) | Sno, Code, ItemDescription, ItemType, Qty, UOM |
| Certificates (`certificate_screen.dart`) | `GetCertificateRequest` (rev) | `user{Name,FatherName,MotherName,DegreeName,ProgramName}`, Grades[], GradeCount, Defaulters[{Grade, DefaulterReason, MarkedDate}] |
| Mess & Laundry (`mess_laundry_screen.dart`) | M: `Mess/GetMeals`, `Mess/Log`, `POST Mess/MessResponseQR {MealName, MessName, DeviceId}`; `Vendor/GetLaundryItem`, `Vendor/StudentLaundryList`, `POST Vendor/SaveLaundry {deviceId, items:[{itemId, itemCount}]}` → `{item1:[{qrCodeString, message}]}`, `POST Vendor/CancelLaundry {Id, Remarks}` | Laundry: name/hostel/totalItems/laundryDate/tokenNo/status; mess scan form (meal chips BreakFast/Lunch/Dinner/Tea) |

### Phase E — engagement (`engagement_service.dart`)
| Screen | Endpoints | Fields |
|---|---|---|
| RMS (`rms_screen.dart`) | `GetRMSViewResponseForService` (CIO/A: call `(userid, deviceid, token)` → template `${l}/${p}/${c}`), M: `RMS/GetRMSByUserId`, `RMS/GetRMSHistory?messageId=`, `RMSTouch/{GetRMSCategories, RMSMasterCategory?categorytype=S, RMSSubCategoryAll?categoryid=, RMSGetCatSubCat, RMSGetRMSSubBlock/{id}, RMSGetRooms, RMSHostel, RMSLpuTouchDisplayBlockName, LowRatingReasons, GetMtsParentSupportRMS}`, `POST RMSTouch/RMSMtsInsertMessage`, `POST RMSTouch/SaveRating` | Requests: Id/Subject/Description/Remarks/OrginDate; create = 28-field `maintenance` object (required: messagetype, contactno, subject, description, categoryid, catsubcatId); rating `{messageId, rating, lowReason, remarks}` (low reason required ≤2★) |
| Teacher on Leave (`teacher_on_leave_screen.dart`) | M: `Student/OnLeaveFaculty` | courseCode, teacherName, section |
| Minor Polling (`minor_polling_screen.dart`, EM/OM toggle) | M: `OpenMinorEngineeringMinor/{EMTimings\|OMTimings, GetEmAreaCount/EM\|OM, GetEngineeringMinorsPreferenceSelection/EM\|OM, GetSelectedEngineeringMinorCourse/EM\|OM, GetEngineeringMinorsDetailInfoOfSeats/EM\|OM, GetEngineeringMinorsAreaName/{id}, LandingPage/EM\|OM, POST InsertEngineeringMinorsSeatsPreference}` | areaName, areaCount, isUpcoming, totalSeats, pref1Seats, selectionCriteria, percent, cgpA0to3pt99/4to5pt99/6to7pt99/gteq8 |
| EduRev (`edurev_screen.dart`, 6 tabs) | M: `EduRev/Categories`, `CategoryNotes?CategoryId=`, `EduRevCoreCourses`, `EduRevNonCoreCourses`, `EduRevExtraOptions`, `GetAppliedData`, `SavedData`, `CartData`, `AchievementTypes`, `Search/{q}`, `POST FinalSave`, `POST SaveCourseSelection`, `SaveReferralPolicyInfo?isChecked=`, `UploadFile` | Categories incl. uid/name/categoryTitle/program bindings; lists rendered dynamically |
| Gamification (`gamification_screen.dart`) | M: `Gamification/GetSchoolList`, `GetGamificationParameterList`, `GamificationGetMonthYear`, `GetGamificationLeaderBoard?MonthYear=`, `GetGamificationSchoolCurrentStatus?SchoolId=`, `GetGamificationSchoolPointsParameterWise?SchoolId=`, `GetSchoolPointsDetailsParameterWise?SchoolId=`, `POST InsertGamificationSchoolParameterPoints` | monthText, schoolRank, schoolName, schoolPoints |
| TenToThrive (`thrive_screen.dart`) | M: `TenToThrive/{GetTodaysDialogueForStudent, GetDialogueForStudent, GetPreviousDialoguesForStudent, GetTenToThriveDialogue, GetStudentListAgainstDialogue?DeliveryId=}` | lectureDate/lectureTime/courseCode/section/dialogueType/studentYear/dialogue/objective (top-level or nested `result`) |
| Feedback (`feedback_screen.dart`) | UMS: `GetStudentFeedbackData` (CIO/A) → `{Questions:[{Id,Question,Type}], Schedule:[{Id,ClassDate,AttendanceType,CourseCode,FacultyLogin,date}]}`; `POST SaveStudentFeedback` (JSON-string body `{ScheduleId,QId1..3,Rating1..3,Remarks,RegNo,AccessToken,DeviceId}` → `{ReturnValue}`); M: `Student/SelectfeedbackCategory`, `SelectFeedbackQuestions/{id}`, `AddOdlFeedbackResponse {odlFeedbackResponsesDetail:[{questionId,response,remarks,deviceType}]}`; SDC: `GetSDCCourses`, `GetQuestion`, `POST SaveSDCFeedBack {CourseCode,ClassDate,XmlData:[{QId,Response}]}`; GL: `GetGLFeedbackQues`, `POST SaveGLFeedbackResponse {masterId, glFeedbackResponses:[{qId,response}]}`; **Feedback by Ref (DSR)**: `GetStudentRefDsr`, `GetStudentrefDetailsDsr?RefNo=`, `POST UpdateFileRefdetailsDsr {rating, help, studentRemarks, refNo}`; TD: `GetQuestionCluesByReg`, `POST SaveTdresult {clueID, answer}`; LT list only (submit payload unverifiable — §19) | Student feedback ratings 1–5 ×3 questions; GL controlTypes RadioButton/R % (official option lists)/TextBox; SDC special pids `1305` (outcome) & `100000` (free text); TD rows clue/courseCode/section/coins (+studentcoursecode/studentsection/Totalcoins fallbacks) |

### Phase F/G — profile, settings, quick access, search + remaining student endpoints
| Screen | Endpoints / behaviour | Notes |
|---|---|---|
| Profile (`profile_screen.dart`) | Stored user + `fetchProfile()` refresh (pull-to-refresh); Digital ID QR modal (`fetchStudentQR`) | Shows every profile field group + "All Profile Fields" sheet with **all raw keys** |
| Settings (`settings_screen.dart`) | Biometric toggle (`local_auth`), notifications toggle (persisted `lpu_notifications_enabled`), Clear Cache (**real** `invalidateAll()`), Quick Access shortcut, Feedback shortcut, Shortcuts section, Logout | About now reads "LPU ReTouch v2.0" |
| Quick Access settings (`quick_access_settings_screen.dart`) | `MenuRouter.catalog()` list, search, pinned-first sort, max 8, Reset to defaults, pinned count | Icons via `MenuRouter.iconFor` |
| Search (`liquid_search_overlay.dart`) | Full catalogue suggestions when query empty; category labels (Academic/Accounts/Career/Campus/Services); `PopScope` (replaced deprecated `WillPopScope`) | Opens via dashboard search button → `MenuRouter.open` |
| BackToBasics (`back_to_basics_screen.dart`) | Topics (active/archived, mark-read, topic questions + summary + submit), Tests (details, key validate, timed run with countdown/auto-submit) | Bodies in Phase E table of the inventory doc; test submit uses official misspelling `TimeRemaiing` |
| Exam Tasks (`exam_tasks_screen.dart`) | `GetExminationTasks` (rev), `GetExminationData/{duty}` (rev) | Title/Value/Total/Option; detail `{Title, Value}` (Title fallback tried when Value yields empty) |
| Phone Directory (`directory_screen.dart`) | `GetPhoneDirectory` (rev) | Name + PhoneNumbers (+ live text filter) |
| Holidays (`holidays_screen.dart`) | M: `Student/Holidays` `{item1:[{holiday, holidayDate}]}` | Numbered list |
| Appointments (`appointments_screen.dart`) | `GetScheduleAppointment/{search}` (rev) | PersonName/DateOfAppointment/AppointmentWith/Purpose/EntryDate/TimeRequested/Status |

> `SavePlacementAttendance` / `SaveManualPlacementAttendance` / `SavePlacementResult` were checked in the
> bundle and are **staff-side** attendance marking — intentionally not wired. Remaining unreferenced
> inventory names (~99) are almost all staff/parent/ODL/candidate-only (see §19).

---

## 14. Models reference

All models: tolerant `fromJson(Map)`, `raw` retained, numbers-as-strings handled via `model_utils`.

| File | Types |
|---|---|
| `model_utils.dart` | `asString/asDouble/asInt/asBool/asMap/asMapList/isErrorRow/cleanRows/friendlyDate` — note `cleanRows` drops only rows with non-empty `Error` (attendance legitimately returns `Error:""`) |
| `attendance_models.dart` | `AttendanceCourse` (faculty no longer falls back to student `Name`), `AttendanceDetailEntry` (P/A, BlockReason≠OK), `RectificationReason {Id, Description}`, `RectificationRequest` |
| `announcement_models.dart` | `Announcement`, `AnnouncementDetails` |
| `message_models.dart` | `MessageItem`, `MessageHistoryItem` |
| `timetable_models.dart` | `TimetableEntry.tryFromJson` (null for placeholder rows), `MakeupClass` (+`toDisplayMap()`, tolerant date) |
| `academic_models.dart` | `SemesterResultRow` (splits `Grade: X`, reads TGPA **and** CGPA keys), `MarksDetailRow`, `ReappearResultRow`, `OdlMarksRow`, `AssignmentMarksRow`, `SubjectMarksRow`, `SeatingPlanRow`, `AdmitCard(+Course)`, `ExamAttendanceRow`, `SamplePaperRow`, `EventItem`, `QuizSubject/QuizItem/QuizQuestionData` |
| `fee_models.dart` | `FeeStatementRow`, `FeeYearData`+`FeeReceiptNumber`, `FeeHeadWiseRow`+`FeeTermSummary.group()`, `FeeReceipt`, `FeeBalanceInfo`, `FeeExtensionCategory`, `FeeExtBalanceRow/ScheduleRow/RecordRow/StudentDetails`, `ContinueFeeData` (computed total) |
| `campus_models.dart` (597 lines) | `LibraryBook`, `IssuedBook`, `LibraryDataBook`, `LeaveBalanceInfo`, `LeaveRecord`, `HostelAttendanceRow`, `PlacementDrive`, `DriveSummaryRow`, `BusRoute`, `PickupPoint`, `TransportSessionInfo`, `Doctor`, `DoctorSlot`, `VisitorPassRow`, `NoDueDetail`, `InventoryItem`, `CertificateDefaulter`, `LaundryRecord` |
| `engagement_models.dart` | `RmsRequest`, `TeacherOnLeave`, `MinorPollingArea`, `GamificationSchool`, `ThriveDialogue` (flat or nested `result`), `StudentFeedbackData` |

---

## 15. Widgets reference

| Widget | File | Role / notes |
|---|---|---|
| `NeumorphicSurface` | `neumorphic_surface.dart` | Custom-painted cards. **Lite by default** (§8/§16); `lite:false` = full 5-layer painter. Wrapped in `RepaintBoundary`. |
| `TimetableClassCard` | `timetable_class_card.dart` | Course tile: code+room, compact time (`09:00–10:00 AM`), attendance pill **or** makeup pill (`Makeup · <date>`) |
| `RecordListView` / `RecordCard` / `RecordSectionTitle` / `InfoChip` | `record_list.dart`, `sub_page_scaffold.dart` | Shared skeleton/error/empty/pull-refresh list + card/chip primitives for Phase B–G screens |
| `DynamicFields` | `dynamic_fields.dart` | Recursive key:value renderer — every unmodelled field gets shown; HTML tags stripped (`<br>`→newline). This is the safety net for unknown shapes |
| `SubPageScaffold` | `sub_page_scaffold.dart` | Standard sub-page header (back + title/subtitle + trailing) |
| `AnimatedListItem` | `animated_list_item.dart` | Staggered fade-in; **unwraps to plain child after completion** (§16) |
| `ShimmerLoading` | `shimmer_loading.dart` | Repeating skeleton shimmer (own controller per instance — transient, loading-only) |
| `ErrorRetryWidget` | `error_retry_widget.dart` | Friendly error text (`friendlyMessage` for socket/DNS) + retry |
| `MessageBody` | `message_body.dart` (+ tests) | HTML message rendering: linkifies URLs/dates/times/rooms, phone→`tel:`, strips scripts/styles, decodes entities |
| `AppCard` | `app_card.dart` | White/glass card; glass mode uses `BackdropFilter` σ20 (rarely used) |
| `LiquidSearchOverlay` | `liquid_search_overlay.dart` | Circular-reveal search over the catalogue (see §9) |
| `OfflineBanner` | `offline_banner.dart` | Connectivity banner (σ12 backdrop blur, only when offline) |
| `SuccessCheckmark` | `success_checkmark.dart` | Animated success tick |

---

## 16. Performance work

**Symptoms reported:** "lagging a lot, frames dropping, latency very high" on a mid-range Redmi.

**Root causes (code-verified):**
1. `NeumorphicSurface` full painter: **3 blurred outer shadows + 2 blurred inner shadows
   (`Path.combine(difference)` + blur) + grain `ImageShader`** per card, repainted on scroll —
   ~10+ such surfaces visible on Home. *Fix:* lite painter (1 capped blur σ≤4 + light spill +
   2 unblurred inset strokes, no grain, no path-combine) + `RepaintBoundary` per surface.
   Golden tests updated deliberately (visual diff = softer shadows only; cards verified clean on device).
2. **Dock `BackdropFilter` σ12** behind scrolling content → offscreen re-render every frame.
   *Fix:* removed; fill alpha 0.4→0.62 (reads the same).
3. **`AnimatedListItem` permanent `FadeTransition`+`ScaleTransition` layers.** *Fix:* scale removed;
   widget unwraps to plain child once the entry animation completes.
4. **BoxShadow blurs 20–30px** across dashboard → reduced to 10–12.
5. **Sequential network/storage loads** on dashboard & timetable → `Future.wait` parallel fetch
   (user/menus/timetable/makeups concurrently). Splash validation unchanged (correctness first).

**Measured:** idle CPU 0.0% (`top`, settled); `dumpsys gfxinfo` reports 0 frames on this device
(Impeller/SurfaceView bypasses HWUI stats — use `--profile` + timeline if exact percentiles are needed).
Remaining known cost: dashboard still nests `shrinkWrap` grids inside `SingleChildScrollView`
(eager layout) — the next optimisation if still needed is a sliver conversion. User must judge feel on-device.

---

## 17. Testing

`flutter test` → **81/81 passed** (12 files):

| File | Tests | Covers |
|---|---|---|
| `models_test.dart` | 13 | Phase A models + utils |
| `timetable_parser_test.dart` | 13 | weekday resolution, placeholder filtering, all makeup date formats |
| `academic_models_test.dart` | 11 | results/marks/exam/quiz models |
| `fee_models_test.dart` | 8 | fees/receipts/FeeExt/DEApp models |
| `campus_models_test.dart` | 8 | Phase D models + `rowsOf` normalisation |
| `engagement_models_test.dart` | 6 | RMS/teacher/minor/gamification/thrive/feedback models |
| `menu_router_test.dart` | 5 | `screenFor` mapping, icons |
| `menu_router_phase_g_test.dart` | 3 | catalogue merge/dedupe, `filterQuickAccess` regression (typed-list crash), new routes |
| `message_body_test.dart` | 11 | linkify/dates/phones/entities/script-stripping |
| `class_card_preview_test.dart` | 1 golden | `TimetableClassCard` at phone width |
| `quick_access_preview_test.dart` | 1 golden | Quick Access card |
| `widget_test.dart` | 1 | app smoke test |

Goldens live in `test/goldens/`, failures in `test/failures/` (regenerate with `--update-goldens` only
when a visual change is **intended** — the lite-painter change updated both).

---

## 18. Bugs found & fixed (troubleshooting gold)

| # | Bug | Symptom | Fix |
|---|---|---|---|
| 1 | `firstWhere(orElse: () => null)` on typed `List<Map<String,dynamic>>` | Red error box in Quick Access: *type '() => Null' is not a subtype…* | Loop-based `MenuRouter.filterQuickAccess`; same pattern hardened in `auth_service.dart` login parse; regression test |
| 2 | `NeumorphicSurface` full painter on every card | Severe scroll lag / frame drops | Lite painter default + `RepaintBoundary` (§16) |
| 3 | Dock `BackdropFilter` σ12 | Per-frame offscreen blur while scrolling | Removed; alpha 0.62 fill |
| 4 | `AnimatedListItem` permanent Fade+Scale layers | Constant compositing cost | Unwrap after completion; scale dropped |
| 5 | Sequential dashboard/timetable loads | Slow first paint | `Future.wait` parallel fetches |
| 6 | mobileapi **403** for Bearer token | All Bearer screens failing ("Could not obtain mobile API token") | Browser UA **only** for `mobileapi.lpu.in` (UMS/PVR rejects browser UA with 403 — conditional in `ApiClient` + interceptor; verified live both ways) |
| 7 | Theme `contentPadding: EdgeInsets.zero` | Every bare `TextField` collapsed to invisible lines (Library search blank) | `symmetric(horizontal: 12, vertical: 12)` |
| 8 | Theme button `minimumSize: infinity` | Search `Row`s: flex fields starved to zero width | `Size(88, 48)` |
| 9 | Attendance faculty showed **student's own name** | Wrong attribution | Removed `Name` fallback in `AttendanceCourse.faculty` (server sends no Faculty for these rows → "Unknown Faculty"; student name still shown as its own meta field) |
| 10 | Result chip "TGPA TGPA: 8.68" | Duplicated prefix | Dedupe prefix in chip; model also reads `TermPercentOrCGPA` |
| 11 | Raw `<br/>` in extra fields | Markup visible in seating/report-card extras | `DynamicFields` strips HTML (`<br>`→newline) |
| 12 | Cached model cast crash (latent) | Hive-scoped `List<Model>` cast would throw on cache hit | Services cache **raw JSON**, parse on every read |
| 13 | Stale pip `cmake` wrapper shadowing `/usr/bin/cmake` | Linux toolchain "cmake missing" + bad-interpreter errors | Renamed `~/.local/bin/{cmake,ccmake,cpack,ctest}` → `*.pip-broken.bak` |
| 14 | HyperOS `INSTALL_FAILED_VERIFICATION_FAILURE` | `adb install` rejected | `settings put global verifier_verify_adb_installs 0` (+ `package_verifier_enable 0`), then install succeeds |
| 15 | Session evicted by host-side probe logins | App suddenly on login screen | Expected UMS single-session behaviour; silent re-login recovers (unless PVR 403s — see #6); avoid probing with fresh PVR logins while testing on device |

---

## 19. Known limitations

- **Device verification:** the *current* APK (72.2 MB, perf+swipe fixes) was installed/launched over
  wireless ADB and exercised (login, dashboard, attendance, results, fees, timetable, profile,
  search→Library/Seating, announcements, messages). `gfxinfo` percentiles are unavailable on this
  device/stack (Impeller) — frame-time proof would need a `--profile` timeline. Earlier USB sessions
  dropped every few seconds (`Cannot enable. Maybe the USB cable is bad?` in kernel log); wireless ADB is reliable.
- **Server-side 404s (official endpoints retired/changed):** UMS `GetLibraryBookSearch`,
  `GetUserLibraryBook`, `GetLibraryLocation`, `StudentAccountStatmentHeadWise` return WCF 404 XML in
  **both** parameter orders (probed live). UI handles gracefully (empty/error states); mobileapi
  `Student/GetLibraryData` works. The official app hits the same server behaviour.
- **Demo flags ON:** `kShowDemoClasses` (`timetable_screen.dart:41`) and `kShowDemoClassCards`
  (`dashboard_screen.dart:502`) show sample cards (CSE202/205/276/301) when a day is empty.
  Flip to `false` for real-data-only behaviour.
- **Unwired on purpose:** `LTFeedback/ListQuestions` + `SaveFeedback` (no consumer chunk in v23.53 bundle —
  payload cannot be verified without inventing it); quiz `TimeRemaining` for *ratings* is sent as `0`
  (only answers carry the countdown); ~99 inventory endpoint names remain unreferenced — almost all
  staff/parent/ODL/candidate-only (`Employee*`, `Staff*`, DPR/PDL/OMS, HRDC, `HostelFrisk`, `Parent/*`,
  `Admission/*`, `LMSAttendance`, `RmsZone`, `IQAC`, `OPVR` biometric exchange, `StudentAccountStatment*`
  variants beyond those wired, etc.). Tile customs (`GetTiles/SaveTiles`) are superseded by local Quick Access.
- **Signing:** release build uses debug keys (TODO placeholder in `build.gradle.kts`) — not store-ready.
- **Docs gap:** `docs/GOAL_PROMPT.md` (the §5 checklist) is absent from the repo; §13 of this README is the
  de-facto checklist. The working tree is uncommitted (§2) — commit before sharing.

---

## 20. Official-app reverse-engineering provenance

- **Artifact:** `LPU+Touch_23.53_APKPure.xapk` → inner `ums.lovely.university.apk`
  (SHA-256 `002cbce322359d08c60cdc3a431d7e051c532254b58ebfa5676d0028fd8a4975`), package
  `ums.lovely.university`, 23.8 MB, single `classes.dex` 3.5 MB (Capacitor bridge only).
- **Stack:** Capacitor (`assets/capacitor.config.json`: appId `ums.lovely.university`, appName `LPUTouch`,
  webDir `www`) + Angular/Ionic web app in `assets/public/` (2118 files, 366 JS chunks, ~32 MB).
  Plugins: FCM, app, camera, device, filesystem, geolocation, haptics, keyboard, preferences,
  push-notifications, splash-screen, status-bar, native-biometric. **Not Flutter, not native.**
  Because the logic is bundled JS, every endpoint is a literal string — extraction is complete for the bundle.
- **Method:** REA `analyze_javascript_application` on `assets/public` (parent evidence
  `ev_ede9da0c…5402af`, 632 sources) + direct extraction from `main.2d4c13c5b41943fc.js`
  (667 KB; environment module 2340). REA's Android/JADX family was **not** used: it needs a caller-supplied
  `jadx-headless-mcp 0.7.1` JAR (`REA_JADX_MCP_JAR`, doctor: *missing_analysis_engine*) and there's no app
  Java to decompile anyway. Full-tree semantic pass hit REA's result budget on the largest chunks, so the
  endpoint list comes from literal extraction (259→461 paths verified: 0 missing in a re-audit of all
  366 bundles — 0 concatenated URLs, 0 quoted-call misses, 0 PascalCase literals unaccounted).
- **Environment config (module 2340):**
  ```js
  { production: true,
    API:          "https://ums.lpu.in/umswebservice/umswebservice.svc",
    PVR:          "https://ums.lpu.in/umswebservice/umswebservice.svc/PVR",
    ACCESSDENIED: "https://mobileapi.lpu.in/api" }
  ```
  Version constants in code: `AndroidVersion = "23.53"`, `iPhoneVersion = "21.50"`.
- **Protocol:** Angular `HttpClient`, `Content-Type: application/json`; auth = token in URL path
  (WCF style, order varies per endpoint — §11) and/or `Authorization: Bearer <JWT>` on mobileapi;
  login = AES-256-CBC envelope to `PVR` (official wrapper `encpritedvalue` → `POST {API}/OPVR`-style
  actions; ReTouch login uses `url:'milkyway', action:'post'`). Helpers: `getData`, `getDataWithToken`,
  `getDataWithTokenText`, `postData`, `postDataWithToken`.
- **Other hosts:** `mobileapi.lpu.in/security/{createToken,createappToken,createodlToken,Validate,FP}`,
  `mobileapi.lpu.in/api/Menu/UPS`, `ums.lpu.in/obpapi/api/*` (staff OBP), `happenings.lpu.in/wp-json/wp/v2/*`,
  `apps.lpuonline.com/webapi/api/DEApp/*`, `projectsapi.lpu.in/api/FaceRecognition/*`, `feepayment.lpu.in`,
  plus a leftover internal dev host `172.17.18.153:4431` and WebView pages under `ums.lpu.in/lpuums/`, `…/mobile/`.
- **Live probes used sparingly** (host-side PVR login → `createToken` → endpoint checks) to settle
  param order/date formats — e.g. makeup order proven by control test (correct order → `[]` 200,
  wrong order → non-JSON error), HeadWise/library 404s confirmed. Note §18 #15: probe logins evict the device session.

---

## 21. Troubleshooting playbook

| Symptom | Cause / fix |
|---|---|
| `createToken` 403, all Bearer screens fail | Dio default UA blocked by mobileapi. UA must be present **only** for `mobileapi.lpu.in` hosts (§10/§18 #6). PVR 403s *with* browser UA — never add it globally. |
| PVR login 403 / "server temporarily down" | Browser UA leaked onto UMS request, or rate-limiting after repeated probe logins. Retry after a pause; check `AUTH_SERVICE` logcat lines. |
| App suddenly on login screen | Single-session eviction (logged in elsewhere / probe script). Silent re-login should recover automatically; manual login otherwise. |
| `INSTALL_FAILED_VERIFICATION_FAILURE` (HyperOS) | `adb shell settings put global verifier_verify_adb_installs 0` + `package_verifier_enable 0`, retry install. |
| USB device flaps every few seconds | Kernel: `Cannot enable. Maybe the USB cable is bad?` — try another cable/port, no hub; or use wireless debugging (below). |
| Wireless ADB setup | Phone: Developer options → **Wireless debugging** ON → "Pair device with pairing code" → `adb pair <ip>:<pairPort> <code>` → on the main wireless screen note `IP:port` → `adb connect <ip>:<port>`. Port changes each time; `adb devices` shows the current `ip:port`. |
| UIAutomator dump "could not get idle state" | Expected on Flutter (continuous animations). Drive the UI by screenshot coordinates instead. |
| `dumpsys gfxinfo` shows 0 frames | Impeller renders to SurfaceView; HWUI stats stay empty. Use `top` CPU sampling or a `--profile` timeline instead. |
| Search/form fields invisible or collapsed | Theme regressions: zero `contentPadding` or infinite button `minimumSize` (§8/§18 #7–8). |
| Quick Access red error box | Typed-list `firstWhere(orElse: null)` (§18 #1) — use `MenuRouter.filterQuickAccess`. |
| `cmake: bad interpreter …/mise/.../python3` | Stale pip wrapper shadowing `/usr/bin/cmake` (§4). |
| Goldens suddenly failing | Only update with `--update-goldens` when the visual change is intentional (check `test/failures/*testImage.png` vs master first). |

---

## 22. Device verification log

Devices used: **POCO M4 Pro** (`fleur`, Android 17 / SDK 37, arm64-v8a, USB — flaky cable) and
**Redmi `tapas`** (wireless `192.168.1.5:<dynamic port>`). All installs `adb install -r … Success`.

| When | Build | Verified |
|---|---|---|
| Phase B build | 69.5 MB | Install (after HyperOS verifier fix), `MainActivity` resumed, 0 FATAL; screenshot black (screen off) |
| Phase F build (first) | 71.5 MB | User-reported red-screen crash in Quick Access (screenshot) → root-caused to §18 #1 |
| Perf fix build | 72.2 MB | Install OK; idle CPU 0.0% (`top`/`cpuinfo`); login screen re-render verified |
| UA/theme fixes build | 72.2 MB | Manual login on device (PVR 200, token stored); silent re-login after reinstall; **Library: Issued tab OK, Search fields visible after theme fix, book search surfaces server 404 gracefully** |
| Swipe build | 72.2 MB | Swipe L: Dashboard→Timetable; swipe L: →Attendance; swipe R: →Timetable; mid-transition capture shows Timetable sliding in over fading Dashboard; 0 FATAL |
| Full sweep (this README's build) | 72.2 MB | Attendance (75%, faculty fix verified), Results (Term I), Fees statement (2026-2027), Timetable, Profile, Search→Library/Seating (real exam rooms/dates), Announcements, Messages — all with real account data, 0 FATAL, no flutter exceptions (Impeller opacity warnings aside) |

Not yet device-verified: every single Phase C–G sub-screen (structures are uniform — same
skeleton/retry/empty/refresh pattern and `ApiClient` paths — but only the listed ones above were tapped through).

---

## 23. Quick location reference

| What | Path |
|---|---|
| **This README** | **`/mnt/data/Projects/LPU_ReTouch/README.md`** |
| Deep API inventory (487 entries, field contracts) | `/mnt/data/Projects/LPU_ReTouch/docs/OFFICIAL_API_INVENTORY.md` |
| Release APK | `/mnt/data/Projects/LPU_ReTouch/build/app/outputs/flutter-apk/app-release.apk` |
| App code | `/mnt/data/Projects/LPU_ReTouch/lib/` (entry: `lib/main.dart`) |
| Official bundle (analysis source) | `/mnt/data/Projects/LPU_ReTouch/LPU+Touch_23.53_APKPure.xapk` → extract to `/tmp/opencode/lpu_official/` |
| Flutter SDK | `~/flutter` · Android SDK `~/android-sdk` · JDK17 `/usr/lib/jvm/java-17-openjdk` |
| Env exports | `~/.bashrc` (Flutter/Android block at end; backup `/tmp/opencode/bashrc.bak`) |
| Test goldens / failures | `test/goldens/`, `test/failures/` |
| Screenshots from verification | `/tmp/opencode/t_*.png`, `/tmp/opencode/swipe*.png`, `/tmp/opencode/lpu_*.png` |

---

## 24. Disclaimer

This is an independent, unofficial application and is not affiliated with, endorsed by, or sponsored by
Lovely Professional University. It interfaces with publicly accessible or authenticated endpoints provided
by the University Management System. Users are responsible for their own credentials and data security.
No credentials, tokens, or secrets are stored in this repository (session data lives only in the device's
secure storage); the AES envelope key is in `lib/services/lpu_crypto.dart` as shipped in the original repo.
