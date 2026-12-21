# 00 — Project Baseline (Phase 01)

Recorded: 2026-12-21 (machine local date). Phase: **01 — Engineering baseline**.
No application source, dependencies, assets, tests, signing or navigation were changed in this
phase. Only files under `docs/engineering/` were created.

---

## 1. Version control baseline

| Item | Value |
|---|---|
| Repository | `https://github.com/ashmitkumar2005/LPU_ReTouch` |
| Local path | `/mnt/data/Projects/LPU_ReTouch` |
| Branch | `main` |
| HEAD commit | `b79d7ccc8a175350f072e451f02569f6c0c88d88` ("feat: complete Phases A-G — full student parity, perf fixes, swipe navigation") |
| Tracked changes (`git status --porcelain`, excluding untracked) | **None** — no modified, deleted, renamed or staged tracked files |
| Untracked files (11) | `LPU+Touch_23.53_APKPure.xapk`, `ai-essay.md`, `prototype/class-card.html`, 8 golden-failure PNGs under `test/failures/` |
| Relevant ignored paths | `build/` (APKs, R8 mapping), `.dart_tool/`, `.flutter-plugins-dependencies`, `.mlai/`, `android/local.properties`, `android/.gradle/`, `android/app/src/main/java/` (generated), `android/gradlew*`, `android/gradle/wrapper/gradle-wrapper.jar`, iOS/macOS/Linux/Windows ephemeral dirs |
| Worktree vs reviewed commit | **Identical for all tracked files** — `git diff` against `b79d7cc…` is empty; latest local source is the reviewed commit itself |
| Safe rollback checkpoint | HEAD `b79d7cc…` is the checkpoint. No stash or backup branch needed because there are no local tracked changes. Create a worktree/branch from HEAD if Phase 02 needs isolation. |
| Private backup of source changes | Not required (tree clean for tracked source). A baseline manifest (HEAD + untracked list) was saved outside the repo at `/tmp/opencode/phase01_baseline.txt`. |

Notes:
- `test/failures/*.png` are untracked artifacts from a previous golden mismatch (Dec 20 23:33);
  the masters in `test/goldens/` were refreshed at 23:34 and `flutter test` now passes. They are
  baseline evidence, not source; do not delete without owner approval.
- `LPU+Touch_23.53_APKPure.xapk` (24.9 MB) is the official reference app (see README §20); it is
  untracked and must not be committed or modified.
- `ai-essay.md`, `prototype/class-card.html` are unrelated local artefacts.
- No destructive Git commands were run and nothing was staged, committed or pushed.

---

## 2. Development environment (as installed on this machine)

| Tool | Version / detail |
|---|---|
| Flutter | **3.41.4 stable** (`ff37bef603`, 2026-03-03), at `/home/riveror/flutter` |
| Dart | **3.11.1** |
| DevTools | 2.54.1 |
| `flutter doctor -v` | **No issues found** (Flutter, Android toolchain, Chrome, Linux toolchain, network, 3 devices) |
| Java | OpenJDK **17.0.21.1** (`/usr/lib/jvm/java-17-openjdk`, configured via `flutter config --jdk-dir`) |
| Gradle wrapper | **8.11.1-all** (`android/gradle/wrapper/gradle-wrapper.properties`) |
| Android Gradle Plugin | **8.9.1** (`android/settings.gradle.kts`) |
| Kotlin Android plugin | **2.1.0** |
| Flutter plugin loader | 1.0.0 |
| Android SDK | `/home/riveror/android-sdk`, SDK version reported by doctor **36.0.0**; platforms installed **34 / 35 / 36 / 37.0**; build-tools **34.0.0 / 35.0.0 / 36.0.0**; NDK **27.0.12077973** (pinned in `android/app/build.gradle.kts`) |
| compileSdk / targetSdk | `flutter.compileSdkVersion` / `flutter.targetSdkVersion` — installed release APK metadata reports **targetSdk 36**, minSdk **24** |
| Java/Kotlin source/target | 17 |
| Application ID / namespace | `com.lputouch.lpu_touch` |
| Android manifest label | `lpu_touch` (`android/app/src/main/AndroidManifest.xml:7`) |

### Available devices (`flutter devices`)

| Device | Detail | Use |
|---|---|---|
| Xiaomi **23027RAD4I** | Wireless ADB `192.168.1.5:37209`, Android **15 / API 35**, arm64-v8a, 1080×2400 @ 440 dpi (override 421), display mode 120 Hz (supports 60/90/120), 5.77 GB total RAM (`/proc/meminfo` 5,774,524 kB) | **Used for Phase 01 runtime measurements** (unlocked, awake, driven via adb; see `03_PERFORMANCE_BASELINE.md`) |
| Linux desktop | `linux-x64`, Omarchy 7.3.6-11 | available, not representative |
| Chrome | web-javascript, Chromium 158 | available, not representative |

Installed app on device: `com.lputouch.lpu_touch`, versionName `1.0.0`, versionCode 1, minSdk 24,
targetSdk 36, installed 2026-12-21 00:02 (release APK built in this repo).

---

## 3. Repository / source statistics (current tree)

| Area | Dart files | Lines |
|---|---|---|
| `lib/screens/` | 48 | 18,455 |
| `lib/services/` | 14 | 3,814 |
| `lib/models/` | 9 | 2,388 |
| `lib/widgets/` | 13 | 2,457 |
| `lib/utils/` | 2 | 547 |
| `lib/core/theme/` | 3 | 515 |
| `lib/main.dart` | 1 | 784 |
| `lib/run_headless.dart` + `lib/test_{dex,inf,io,ums}.dart` (dev probes) | 5 | 130 |
| **`lib/` total** | **95** | **29,090** |
| `test/` | 12 | 1,476 |

Largest source files: `feedback_screen.dart` 1,123; `dashboard_screen.dart` 1,026;
`profile_screen.dart` 818; `main.dart` 784; `login_screen.dart` 781; `back_to_basics_screen.dart`
778; `engagement_service.dart` 748; `quiz_screen.dart` 704; `auth_service.dart` 685.

Tracking: **259 tracked files** at HEAD; 11 untracked entries (above).

---

## 4. Dependency baseline (`pubspec.yaml` / `pubspec.lock`)

`name: lpu_touch`, `version: 1.0.0+1`, SDK constraint `>=3.0.0 <4.0.0`, `publish_to: none`.

| Package | Constraint | Locked | Imported in `lib/`? |
|---|---|---|---|
| `dio` | ^5.9.2 | 5.9.2 | yes (8 files) |
| `flutter_secure_storage` | ^10.0.0 | 10.0.0 | yes (4) |
| `shared_preferences` | ^2.3.2 | 2.5.4 | yes (3) |
| `encrypt` | ^5.0.3 | 5.0.3 | yes (2) |
| `uuid` | ^4.3.3 | 4.5.3 | yes (1) |
| `connectivity_plus` | ^7.0.0 | 7.0.0 | yes (1) |
| `local_auth` | ^2.3.0 | 2.3.0 | yes (1) |
| `url_launcher` | ^6.3.1 | 6.3.3 | yes (1) |
| `hive` + `hive_flutter` | ^2.2.3 / ^1.1.0 | 2.2.3 / 1.1.0 | indirectly via `hive_flutter` import in `cache_service.dart` (`hive` direct not imported) |
| `provider` | ^6.1.2 | 6.1.5+1 | **no** |
| `go_router` | ^13.2.0 | 13.2.5 | **no** |
| `shimmer` | ^3.0.0 | 3.0.0 | **no** (own `ShimmerLoading`) |
| `cached_network_image` | ^3.4.1 | 3.4.1 | **no** |
| `flutter_riverpod` | ^3.2.1 | 3.2.1 | **no** |
| `device_info_plus` | ^10.1.0 | 10.1.2 | **no** |
| `cupertino_icons` | ^1.0.6 | 1.0.8 | **no** (font still bundled: 257 KB) |
| dev: `flutter_test`, `flutter_lints` | ^3.0.0 | 3.0.2 | tests / analysis |

No dependencies were upgraded or removed in Phase 01.

---

## 5. Static analysis summary (full detail in `02_ISSUE_REGISTER.md`)

Command: `flutter analyze` (exit 1 because warnings exist). **No errors.**

| Severity | Count |
|---|---|
| Errors | **0** |
| Warnings | **25** |
| Info (lints/deprecations) | **324** |
| **Total** | **349** |

Rule breakdown (all levels): `prefer_const_constructors` 127, `avoid_print` 87,
`deprecated_member_use` 75 (chiefly `Color.withOpacity`, one `Switch.activeColor`), `unused_import`
20, `unnecessary_import` 9, `prefer_const_literals_to_create_immutables` 8,
`prefer_interpolation_to_compose_strings` 6, `prefer_const_declarations` 4,
`no_leading_underscores_for_local_identifiers` 3, `unused_field` 2, `unreachable_switch_case` 2,
`unnecessary_string_interpolations` 2, `curly_braces_in_flow_control_structures` 2,
`unused_local_variable` 1, `prefer_final_fields` 1.

Introduced-in-Phase-01 diagnostics: **0** (no source edited). Everything is pre-existing.

---

## 6. Test baseline (full detail in `04_TEST_BASELINE.md`)

`flutter test` → **81 passed, 0 failed, 0 skipped**; output `00:03 +81: All tests passed!`
(3 s wall clock in the reporter). 12 test files. 2 golden tests (`test/goldens/`), 12 widget tests
(11 in `message_body_test.dart` + 1 app smoke), remaining unit tests on models/parsers/router.

No test expectations or goldens were modified. No live university API calls were made in tests.

---

## 7. Build & asset baseline (detail in `03_PERFORMANCE_BASELINE.md`)

| Artifact | Size |
|---|---|
| `build/app/outputs/flutter-apk/app-release.apk` (built 2026-12-21 00:02) | **72,233,609 bytes (≈68.9 MiB)** |
| `build/app/outputs/flutter-apk/app-debug.apk` | ≈96 MB |
| `assets/` in repo | 34 MB (fonts 34 MB) |
| Packaged font assets (8 declared SF Pro files) | ≈17.8 MB uncompressed |
| R8/AGP release mapping | `build/app/outputs/mapping/release/` present (code shrink enabled); `extractNativeLibs="false"`; baseline profile `.dm` present |
| ABI packaging | single fat release APK with `arm64-v8a`, `armeabi-v7a`, **`x86_64`** engines + `libapp.so` each (~66 MB of the APK is native libs) |
| Signing | **debug keystore** (verified `apksigner`: `CN=Android Debug`), placeholder TODO in `android/app/build.gradle.kts` |

---

## 8. Integrity confirmation for Phase 01

- Initial tracked tree: clean relative to HEAD `b79d7cc…`.
- Final tracked tree: `git diff` empty, no tracked file modified; only new untracked files under
  `docs/engineering/`.
- Method: compare `git status --porcelain` and `git diff --stat` before/after; the recorded
  initial status is in `/tmp/opencode/phase01_baseline.txt`.

## 9. Blockers & limitations of this baseline

1. Runtime measurements were collected on one physical device (Xiaomi 23027RAD4I) in a single
   session after unlock: release build for launch/CPU/memory, profile build for startup trace and
   engine frame timings via the VM-service timeline (`dumpsys gfxinfo` and `SurfaceFlinger --latency`
   were unusable on this Impeller stack). Results, caveats and the profile-mode memory growth
   observation are recorded in `03_PERFORMANCE_BASELINE.md`; no second device or low-end hardware was
   measured.
2. Live authenticated API behaviour was intentionally not exercised (no credentials used, no
   submissions). The device session was already logged in; runtime scenarios reused that session.
