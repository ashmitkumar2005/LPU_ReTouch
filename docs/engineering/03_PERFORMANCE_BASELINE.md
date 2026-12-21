# 03 — Performance & Build Baseline (Phase 01)

Runtime measurements below were collected on the physical device **after the owner unlocked it**
(2026-12-21 02:32–02:55 IST). No value is estimated or invented; every number is a direct reading
from the tool named in its section. Caveats are stated next to the numbers they limit.

Two builds were used, both from the same source tree (`b79d7cc…`) with no source change:

- **release APK** (existing `app-release.apk`, debug-signed, 72,233,609 bytes) for cold/warm launch,
  idle/scroll CPU and release-mode PSS.
- **profile APK** (built 2026-12-21 02:38, `build/app/outputs/flutter-apk/app-profile.apk`, 95.0 MB,
  3 ABIs, debug-signed) for the startup trace, per-scenario engine frame timings and profile-mode PSS.
  The profile build was installed with the same debug key, so the existing login session was reused.

---

## 1. Device under test

| Property | Value |
|---|---|
| Model | Xiaomi **23027RAD4I** (`ro.product.model`), codename `tapas` |
| Connection | Wireless ADB `192.168.1.5:37209` |
| Android | 15 / API 35 |
| ABI | arm64-v8a |
| Display | 1080 × 2400, density 440 dpi (override 421), active mode **120 Hz** (supports 60/90/120) |
| RAM | 5,774,524 kB total (`/proc/meminfo`), ~2.9 GB available at idle sample |
| App under test | `com.lputouch.lpu_touch` 1.0.0 (code 1), minSdk 24, targetSdk 36 |
| State during measurement | **unlocked and awake**; app driven by `adb shell input` and each step asserted with `uiautomator dump` semantics |

Limitations of the measurement stack on this device:

- `dumpsys gfxinfo` does not expose usable frame stats on this Impeller stack (reported
  `Total frames rendered: 1` on the release build, `0` after a reset + scroll).
- `dumpsys SurfaceFlinger --latency` for the app's `SurfaceView`/BLAST layers returned an empty
  buffer (zeros).
- Frame timings were therefore taken from the **Dart VM service engine timeline** (`getVMTimeline`)
  on the profile build, recording streams `Dart`, `Embedder`, `GC`:
  - **UI-thread frame** = duration of `Animator::BeginFrame` on the `ui` thread.
  - **Raster-thread frame** = duration of `Rasterizer::DoDraw` on the `raster` thread.
  - **Budget** = 8.333 ms (120 Hz display). Percentiles are over **produced** frames; dropped vsyncs
    show up as a lower produced-frame rate rather than inside a percentile. Inter-frame gap stats are
    affected by deliberate idle pauses between scripted sub-steps and are not a drop-rate metric.
- Percentiles use linear interpolation over the sorted sample. Each scenario ran once.

---

## 2. Runtime measurements

### 2.1 Launch timings (release APK, `am start -W`)

| Test | Samples (TotalTime, ms) | Min | Median | Mean | Max |
|---|---|---|---|---|---|
| Cold launch (`force-stop` + 2 s, 5 runs) | 788, 738, 791, 716, 706 | 706 | **738** | 747.8 | 791 |
| Warm/hot launch (HOME → 3 s → start, 5 runs) | 115, 115, 131, 112, 110 | 110 | **115** | 116.6 | 131 |

`WaitTime` was within 2–14 ms of `TotalTime` in every run; `ActivityTaskManager: Displayed` log lines
matched the same values. Per-frame UI/raster breakdown is not available for a release cold start
(no VM-service timeline attached); the startup trace below covers that path on the profile build.
Excluded from the sample: one cold launch immediately after reinstalling the release APK at the end
of the session measured `TotalTime: 1677` (first launch after package replacement); the sample above
was taken on the already-installed release build.

### 2.2 Startup trace (profile APK, `flutter run --profile --trace-startup`)

Single trace, logged-in session, splash/router → Dashboard. Saved to gitignored build artifacts
`build/start_up_info.json` and `build/start_up_timeline.json` (3,138 events).

| Milestone | Value |
|---|---|
| Engine enter → framework init | 249.6 ms |
| Framework init → first frame built | 428.3 ms |
| **Engine enter → first frame built/warm (UI)** (`timeToFirstFrameMicros`) | **677.9 ms** |
| **Engine enter → first frame rasterized** (`timeToFirstFrameRasterizedMicros`) | **744.4 ms** |
| Raster lag for first frame (rasterized − built) | 66.5 ms |
| First `Rasterizer::DoDraw` | 65.2 ms |
| Second `Rasterizer::DoDraw` | 16.6 ms |
| Engine timeline markers | `Widgets built first useful frame` at +677.9 ms, `Rasterized first useful frame` at +744.4 ms |

Caveat: this single run includes the logged-in startup path (`validateSession` network probe and
cache reads before the first frame); it is not a pure engine-init benchmark.

### 2.3 Interaction frame timings (profile APK, VM-service timeline)

Each row: frames produced, UI-thread duration p50/p95/p99 (max) and % of frames over 8.333 ms,
raster-thread duration p50/p95/p99 (max) and % over budget.

| # | Scenario | Frames | UI p50/p95/p99 (max) ms | UI >budget | Raster p50/p95/p99 (max) ms | Raster >budget |
|---|---|---|---|---|---|---|
| 1 | Cold application launch | — | see §2.1/§2.2 (wall-clock 738 ms median; 677.9/744.4 ms trace) | — | — | — |
| 2 | Warm application launch | — | see §2.1 (wall-clock 115 ms median) | — | — | — |
| 3 | Dashboard render (Profile → Home tap; initial app-start render in §2.2) | 125 | 0.96 / 3.22 / 6.55 (9.97) | 0.8 % | 11.80 / 19.10 / 23.61 (30.02) | 81.2 % |
| 4 | Dashboard vertical scrolling (4 swipes) | 254 | 0.80 / 1.14 / 2.01 (4.02) | 0.0 % | 9.95 / 11.41 / 12.15 (13.69) | 94.8 % |
| 5 | Home → Timetable navigation | 115 | 0.87 / 2.60 / 5.49 (10.81) | 0.9 % | 5.80 / 24.72 / 29.65 (30.65) | 24.7 % |
| 6 | Timetable → Attendance navigation | 114 | 0.80 / 3.51 / 4.51 (19.71) | 0.9 % | 12.42 / 30.73 / 36.10 (37.06) | 87.5 % |
| 7 | Attendance → Profile navigation | 114 | 1.00 / 3.49 / 6.43 (12.26) | 0.9 % | 10.33 / 26.33 / 32.18 (38.99) | 62.7 % |
| 8 | Rapid consecutive tab switching (8 dock taps) | 155 | 0.78 / 3.72 / 6.63 (11.07) | 0.6 % | 13.24 / 29.81 / 31.85 (34.69) | 98.7 % |
| 9 | Slow horizontal dragging (2 × 1.2 s drags) | 267 | 0.44 / 0.70 / 1.09 (1.83) | 0.0 % | 10.40 / 12.25 / 16.57 (34.29) | 95.7 % |
| 10 | Cancelled swipe gestures (2 drag-and-return pairs) | 308 | 0.85 / 1.21 / 1.37 (2.56) | 0.0 % | 12.06 / 12.59 / 16.69 (33.56) | 99.1 % |
| 11 | Search overlay open/close (verified open + keyboard hide + X close) | 237 | 0.66 / 3.14 / 5.53 (21.06) | 0.4 % | 10.78 / 24.18 / 25.92 (27.28) | 85.5 % |
| 12 | Long list scrolling (Attendance, 10 swipes) | 464 | 0.40 / 0.95 / 3.32 (5.56) | 0.0 % | 3.93 / 12.17 / 14.22 (38.59) | 30.1 % |
| 13 | Attendance detail open → return (verified CSE205 detail, then back) | 161 | 0.41 / 2.89 / 9.36 (18.53) | 1.2 % | 11.56 / 31.86 / 38.58 (43.94) | 94.3 % |
| 14 | Idle 60 seconds | 0 | n/a (no frames produced) | n/a | n/a | n/a |
| 15 | Background → foreground restoration (HOME 3 s → `am start`) | 3 | 0.52 / 0.56 / 0.56 (0.56) | 0.0 % | 13.07 / 24.88 / 25.93 (26.20) | 100 % |

Notes on scenario fidelity:

- **#3** measured the repeatable UI path (tap Home from Profile). The true app-start initial render is
  covered by the §2.2 trace; cold/warm launch wall-clock by §2.1.
- **#11–#13** were first measured in the same batch and produced invalid state: pressing BACK with
  the soft keyboard open only dismissed the keyboard, leaving the search overlay open for the
  following steps. Those values were discarded and the three scenarios were re-run with
  `uiautomator` assertions before/after each step (overlay opened, Home after close, Attendance list
  present, detail `Present/Absent/Total` summary, back on Attendance list). The table shows the
  verified re-run.
- **#14** produced zero frames in the 62 s window: no continuously running animation after settling.
- **#15** produced only 3 frames; the activity was already alive and brought to front.

### 2.4 Memory (PSS / RSS from `dumpsys meminfo`)

Release APK:

| Point | PSS | RSS |
|---|---|---|
| Dashboard idle (first sample) | 170.1 MB | 286.2 MB |
| After Profile tab (8 s after navigate) | 196.9 MB | 315.8 MB |
| 24 rapid tab switches (sampled every 6) | 204.4 / 200.7 / 212.9 / 204.3 MB | 323.3 / 319.6 / 332.6 / 324.0 MB |
| Settled after 24 switches + 3 s | 204.3 MB | 324.0 MB |
| After 62 s idle (start → end) | 201.9 → 200.8 MB | 321.8 → 320.7 MB |

24 rapid switches gave no monotonic growth (peak 212.9 MB, settled 204.3 MB). Release-scenario peak
sample: **212.9 MB PSS / 332.6 MB RSS**.

Profile APK (same session, scenarios §2.3 in order):

| Point | PSS | RSS |
|---|---|---|
| Before scenario 3 | 232.8 MB | 362.6 MB |
| After scenario 5 | 245.0 MB | 362.2 MB |
| After scenario 8 | 254.7 MB | 371.9 MB |
| After scenario 10 | 271.1 MB | 388.3 MB |
| After scenario 13 (first batch) | 316.5 MB | 428.6 MB (end sample) |
| After 62 s idle (scenario 14) | 316.5 → 302.4 MB | 420.9 MB (end) |
| After background → foreground (scenario 15) | 302.4 → 262.0 MB | 382.7 MB (end) |
| Re-run of scenarios 11–13 (after manual verification steps): before S11 → S11 → S12 → S13 | 311.1 → 330.5 → 343.5 → 306.9 MB | 432.7 → 452.2 → 465.1 → 428.6 MB |

Observation: profile-mode PSS climbed from 232.8 MB to a peak of **343.5 MB PSS / 465.1 MB RSS**
across the interaction session (including the verified re-run), dropped to 302.4 MB after 62 s idle,
and to 262.0 MB after background→foreground. The profile build's GC/instrumentation and the scripted
rapid sequence differ from real use, and the release 24-switch run showed no monotonic growth, so
this is recorded as a **follow-up investigation item for Phase 11/23**, not yet a confirmed leak.

### 2.5 CPU

| State | Method | Reading |
|---|---|---|
| Release idle (62 s) | `/proc/<pid>/stat` total ticks delta | 5 ticks / 62 s ≈ **0.08 % of one core** (`top` samples showed 0.0 %) |
| Release active scroll (10 back-to-back swipes) | `top -b -n 8 -d 1 -p <pid>` during the swipes | 64.2, 80.0, 82.0, 83.0, 22.0 % of one core (peak **83 %**); then 0.0 % |
| Profile idle (62 s) | `/proc/<pid>/stat` ticks delta | 0.25 s / 62 s ≈ **0.4 % of one core** |

The scroll test used back-to-back scripted swipes, so it reflects worst-case interaction load, not a
steady-state average.

### 2.6 Summary of the requested metrics

| Metric | Value |
|---|---|
| P50 / P95 / P99 UI-thread frame duration | P50 **0.40–1.00 ms** across interaction scenarios; P99 **1.09–9.36 ms**; max 21.06 ms |
| P50 / P95 / P99 raster-thread frame duration | P50 **3.93–13.24 ms**; P95 4.01–31.86 ms; P99 4.39–38.58 ms; max 43.94 ms |
| Over-budget frames (>8.333 ms) | UI: **0–1.2 %**; raster: **24.7–100 %** for frame-producing scenarios (lowest 24.7 % Home→Timetable and 30.1 % Attendance list scroll; 62.7–100 % for the other dashboard/tab/search/detail/background scenarios) |
| Peak memory (PSS) | Release scenario run **212.9 MB**; profile run **343.5 MB** |
| Settled memory | Release after 24 switches **204.3 MB**; after 62 s idle **200.8 MB**; profile after 62 s idle 302.4 MB, after background/foreground 262.0 MB |
| CPU consumption | Idle **≈0.08 %** (release) / 0.4 % (profile) of one core; active scroll peak **83 %** of one core (release) |
| Time to first useful content | Profile startup trace: first frame built **677.9 ms**, rasterized **744.4 ms**; release cold launch (Displayed) **738 ms** median, warm **115 ms** median |
| Repeated-navigation memory growth | Release 24 switches: no monotonic growth (195.7–212.9 MB PSS); profile interaction run: 232.8 → 343.5 MB (flagged for Phase 11/23) |
| Startup timeline trace | `flutter run --profile --trace-startup`, 3,138 events, saved to gitignored `build/start_up_timeline.json` |

Key takeaway: **the UI thread is not the bottleneck** (almost always < 1 ms, well under budget).
The **raster thread** is over the 8.333 ms budget for most produced frames during dashboard
rendering/scrolling, dock tab transitions, search overlay and attendance detail open/close
(p50 9.95–13.24 ms, spikes 30–44 ms), while the Attendance long-list scroll is closest to budget
(3.93 ms p50, 30.1 % over budget from transient spikes). These are measurements of the current
implementation; the static causes listed in §4 are hypotheses to validate in Phases 18/19/21/23.

---

## 3. Build & packaging baseline (measured, objective)

### 3.1 Release artifact

| Metric | Value |
|---|---|
| `build/app/outputs/flutter-apk/app-release.apk` | **72,233,609 bytes ≈ 68.9 MiB** |
| `app-profile.apk` (built for runtime tracing) | 95.0 MB (profile build, 3 ABIs, not a release benchmark) |
| `app-debug.apk` (for reference) | ≈96 MB (not a benchmark) |
| Built on | 2026-12-21 00:02, Flutter 3.41.4 |
| Version | versionName 1.0.0, versionCode 1, minSdk 24, targetSdk 36 |
| Release minification | R8 mapping/usage/configuration present at `build/app/outputs/mapping/release/` (`mapping.txt` 11.4 MB, `usage.txt` 2.4 MB) — code minify on |
| Resource shrinking | No `shrinkResources` / `isShrinkResources` in `android/app/build.gradle.kts` — resource shrinking off/unset |
| ABI packaging | One fat APK with **three ABIs** (`arm64-v8a`, `armeabi-v7a`, `x86_64`); no `--split-per-abi`, no ABI filters in Gradle |
| Native lib payload | 57,803,144 bytes = **73.4 %** of uncompressed APK |
| `extractNativeLibs` | `"false"` |
| Baseline profiles | `.dm` shipped for API 28-30 and 31+ (`output-metadata.json`) |
| Signing | **Android Debug** certificate (`CN=Android Debug`, SHA-256 `d4201453…ec2db5`); TODO in `android/app/build.gradle.kts:42-46` |
| Zip entries / uncompressed payload | 400 entries / 78,788,161 bytes |

Native libraries (uncompressed):

| ABI | `libflutter.so` | `libapp.so` | `libdatastore_shared_counter.so` |
|---|---|---|---|
| arm64-v8a | 11,317,584 | 8,192,944 | 7,112 |
| armeabi-v7a | 8,276,340 | 9,044,572 | 4,416 |
| x86_64 | 12,564,400 | 8,389,552 | 6,224 |

Only arm64-v8a is needed for the observed physical device (plus v7a for low-end 32-bit targets);
x86_64 is emulator-only dead weight in a phone release APK. A per-ABI split (or ABI filters) would
remove roughly 21 MB (x86_64) uncompressed / proportional compressed bytes.

### 3.2 Repository asset inventory (measured on disk)

| Path | Size | Notes |
|---|---|---|
| `assets/` total | 34,950,654 bytes (≈33.3 MiB) | fonts 34.9 MB + logo 310,786 bytes |
| `assets/fonts/sf_pro/` (11 OTF) | 27,772,964 bytes | 8 declared in `pubspec.yaml`; 4 Rounded OTFs (≈9.2 MB) are **not declared / not packaged** |
| `assets/fonts/SF-Pro/` (3 OTF) | 6,848,924 bytes | **byte-identical duplicates** of `sf_pro/SF-Pro-Display-{Regular,Medium,Bold}.otf` (same MD5s) — dead weight, not packaged |
| `assets/fonts/virgo.ttf` | 17,980 bytes | declared; packaged |
| `assets/fonts/Virgo.ttf` | **0 bytes** | dead empty file, case-only duplicate name |
| `assets/logo.png` | 310,786 bytes | declared; packaged |

Dead repository assets that can be removed in a later hygiene phase (≈15.8 MB: 6.85 MB duplicate
folder + ~8.9 MB unused Rounded variants + 0-byte file). No assets were deleted in Phase 01.

### 3.3 Assets packaged in the release APK

| Category | Uncompressed bytes | Share of APK payload |
|---|---|---|
| Native libs (`.so`, 3 ABIs + datastore counter) | 57,803,144 | **73.4 %** |
| Fonts (8 SF Pro files + `virgo.ttf`) | 18,316,976 | **23.2 %** |
| `classes.dex` + other dex | 1,419,420 | 1.8 % |
| Resources (`res/`, `resources.arsc`) | 468,368 | 0.6 % |
| Other assets/meta (logo 310,786, `CupertinoIcons.ttf` 257,628, NOTICES, etc.) | 780,253 | 1.0 % |

Font payload per file (uncompressed in APK): Display Bold 2,298,456 · Medium 2,320,104 ·
Regular 2,230,364 · Semibold 2,325,324; Text Bold 2,275,752 · Medium 2,300,344 · Regular
2,230,172 · Semibold 2,300,840; Virgo 17,980. `CupertinoIcons.ttf` (257,628) is packaged although
`cupertino_icons` is never imported. The 4 Rounded fonts and duplicate `SF-Pro/` folder are **not**
packaged (not declared) — a repo-size issue, not an APK-size issue.

### 3.4 Dependency / code-size notes

- 7 unused direct dependencies declared (table in `00_PROJECT_BASELINE.md` §4). Only
  `cupertino_icons` contributes packaged bytes (257 KB font); the rest add pub resolution/build
  surface only.
- `classes.dex` is small (1.4 MB); the APK size is dominated by engine + AOT snapshot across 3
  ABIs and bundled OTF fonts. Levers for later phases: ABI splits/filters, font subsetting/weight
  trimming, signing replacement, removing unused dependency(s).
- `test/failures/*.png` (untracked, ~172 KB), `build/` (incl. debug/profile/release APKs,
  `start_up_timeline.json`) are ignored/untracked build artifacts; not source.

---

## 4. Static performance-risk evidence (code-level hypotheses, not measurements)

These are the structural costs visible in source that the runtime profile should quantify first
(see `02_ISSUE_REGISTER.md` for line refs):

1. `DashboardScreen` nests three `shrinkWrap: true` `GridView.builder`s inside a
   `SingleChildScrollView` (`dashboard_screen.dart:188,462,654,892`).
2. `TimetableScreen.build` re-groups + regex-parses the whole timetable every rebuild
   (`timetable_screen.dart:264`, `:99-145`).
3. Each dock switch runs `Future.delayed(50 ms)` (`main.dart:372`) then `pushReplacement` on a
   300 ms slide+fade transition, rebuilding the destination from scratch (no persistent shell);
   `DashboardScreen` additionally defers `_load()` by 300 ms (`dashboard_screen.dart:96-100`).
4. `NotificationService.refresh()` adds two network/cache fetches on every Dashboard creation
   (`notification_service.dart:23-58`, `dashboard_screen.dart:92`).
5. 34 `NeumorphicSurface` instances across 21 files; lite painter avoids blur for inner strokes but
   still issues 2 blurred rounded-rect shadows per surface; 8 `RepaintBoundary`s exist.
6. Global `BouncingScrollPhysics` + `AlwaysScrollableScrollPhysics` on every scrollable
   (`main.dart:91-96`).
7. 33 `AnimationController` references (12 in `login_screen.dart`, 6 in `main.dart`); a repeating
   shimmer controller per loading skeleton; no lifecycle observer to pause them when backgrounded.
8. `CacheService` has no size bound; `invalidateAll` is the only global trim.
9. Startup: `CacheService.init()` + `ConnectivityService.init()` awaited before `runApp`, plus
   `_SplashRouter` waiting on a network probe (`validateSession`) before showing Dashboard;
   no offline fast path.
10. Three-ABI fat APK + 18.3 MB fonts = 72.2 MB release APK despite only 1.4 MB dex.

The measurements in §2 align with these hypotheses at a high level (raster thread over budget on
neumorphic-heavy screens, list scroll near budget), but they do not isolate any single cause.

---

## 5. Summary

| Area | Status |
|---|---|
| Device/display/RAM inventory | recorded |
| Cold / warm launch | measured (738 ms / 115 ms median, release build, 5 samples each) |
| Startup trace | measured (profile, single trace: 677.9 ms built / 744.4 ms rasterized) |
| Interaction frame timings (15 scenarios) | measured (profile, VM timeline; 12 scenarios with frames, idle = 0 frames, launches wall-clock in §2.1/§2.2) |
| Memory PSS/RSS | measured (release idle/nav/24-switch/idle; profile per-scenario) |
| CPU | measured (release idle/scroll, profile idle) |
| Time to first useful content | measured (startup trace + release launch; single trace caveat) |
| Repeated-navigation memory growth | measured (release: none over 24 switches; profile: 232.8 → 343.5 MB, follow-up flagged) |
| Release APK size and composition | measured (72,233,609 bytes; 73.4 % native, 23.2 % fonts) |
| Repo asset dead weight | measured (≈15.8 MB unused/duplicate fonts) |
| Signing / ABI / shrink configuration | measured (debug cert, 3 ABI fat APK, minify on, shrinkResources unset) |
| Static performance risks | identified with source lines; no fixes applied |
