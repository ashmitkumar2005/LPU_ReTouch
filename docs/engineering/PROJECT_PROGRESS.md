# PROJECT PROGRESS — LPU ReTouch architectural stabilization (24 phases)

Last updated: **Phase 05B.2B student eligibility, feature audit and menu visibility corrections complete (automated verification complete; physical-device verification pending, 2026-12-21). Phase 05B.2A is committed at `7d3c5dd`; Phase 05B.2B changes are uncommitted on top of it.**
Phase 01 baseline commit: `b79d7ccc8a175350f072e451f02569f6c0c88d88` (branch `main`, tracked tree clean at that point).
Phase 04A/04B base commit: `cbbb58fa3dcfd09a348618b50a283720a5f60e16`. Phase 04C reviewed base
commit: `abd38919bf82adaf31b19d20ca9596671d35936b`; Phase 04C is committed at
`39d77fe0c4a0f7440a849fdd15a54f9e61d53`. Phase 05A is committed at
`4435c5a99f90ffd2c0f8b4ba582fad7a27eac69a`. Phase 05B.1 is committed at
`fb501b97f6b2e8314be58b3d0b5b715786ebf6c6` (verified starting commit for Phase 05B.2A).
Phase 05B.2A is committed at `7d3c5dd` (`fix: add quiz submission safety guards`) on top of
`fb501b9`. Phase 05B.2B changes are uncommitted in the working tree on top of `7d3c5dd`.
Authoritative reference for all future phases: this `docs/engineering/` directory.

**Rule for future agents:** update this file at the end of every phase; preserve existing
functionality; never include credentials, tokens, personal data or sensitive screenshots in docs
or tests. Make minimal targeted edits consistent with surrounding code. Run `flutter analyze` and
`flutter test` before/after each change and record deltas.

---

## Status checklist

Legend: `[x]` complete · `[~]` in progress · `[ ]` not started · `[!]` blocked.
Phases 01–04C and Phase 05A are complete. Phase 05A made HTTP retries explicit and safe: only
verified side-effect-free reads may retry transient transport failures, while mutations,
authentication requests, side-effecting GETs, read-shaped POSTs and unknown operations never
retry. Phase 04C hardened stale-fallback eligibility, separated cache persistence failures from
network success, strengthened schedule response validation and verified account/session safety
with automated tests plus corrected on-device checks; the predecessor Phase 04B preview checks
remain historical and Phase 04C completed its pending corrected sensitive-domain check on the
Xiaomi device. Phase 05B.1 added the reusable per-operation submission safety foundation and
integrated it into hostel OTP generation and leave application submission; Phase 05B.2A hardened
HTTP 408/409 classification and server-text sanitization and integrated quiz ratings/answers
submission safety into `QuizDetailScreen` (automated + physical-device preview verification
complete, committed `7d3c5dd`). Phase 05B.2B audited feature role eligibility, added the pure
centralized visibility policy and corrected student navigation/search/Quick Access/routing
(automated verification complete; physical-device verification pending; attendance rectification
migration excluded while source/service are preserved and hidden from students). Remaining Phase
05B.2C (BackToBasics), 05B.3 (financial), 05B.4 (remaining submission screens) and Phase 06 have
not started. Do not begin them without explicit instruction.

- [x] **01 Project baseline** — COMPLETE
- [x] **02 Demo data removal** — COMPLETE
- [x] **03 Manual refresh repair** — COMPLETE (automated + physical-device verification)
- [x] **04A Cache storage and lifecycle foundation** — COMPLETE (automated + physical-device verification)
- [x] **04B Stale-data fallback and offline schedule recovery** — COMPLETE (automated + partial physical-device verification historically; corrected pending device check completed in Phase 04C)
- [x] **04C Cache correctness hardening** — COMPLETE (automated + physical-device verification)
- [x] **05A HTTP retry policy** — COMPLETE (automated + physical-device verification)
- [x] **05B.1 Submission safety foundation + hostel/OTP integration** — COMPLETE (committed `fb501b9`; automated + physical-device preview verification)
- [x] **05B.2A Quiz submission safety + shared foundation corrections** — COMPLETE (committed `7d3c5dd`; automated + physical-device preview verification)
- [x] **05B.2B Student eligibility, feature audit and menu visibility corrections** — COMPLETE (automated verification complete; physical-device verification pending; uncommitted on `7d3c5dd`)
- [ ] **05B HTTP retry safety follow-up (remaining UI double-tap prevention: 05B.2C–05B.4)** — NOT STARTED
- [ ] 06 Authentication concurrency
- [ ] 07 Credential and account isolation
- [ ] 08 Request deduplication
- [ ] 09 Shared schedule repository
- [ ] 10 Shared application state
- [ ] 11 Memory and cache optimization
- [ ] 12 Persistent main shell
- [ ] 13 Interactive page navigation
- [ ] 14 Navigation state preservation
- [ ] 15 Dock synchronization
- [ ] 16 Motion physics
- [ ] 17 Design token consolidation
- [ ] 18 Neumorphic rendering
- [ ] 19 Bevel rendering optimization
- [ ] 20 Component consistency
- [ ] 21 Widget rendering optimization
- [ ] 22 Adaptive motion
- [ ] 23 Memory, battery and APK optimization
- [ ] 24 Production readiness

---

## Phase 01 — Project baseline (COMPLETE)

**Scope executed:** read-only audit; no application source, tests, dependencies, assets, UI,
navigation, auth, cache, network, signing or goldens changed. Only `docs/engineering/` created.

**Deliverables:**
- `docs/engineering/00_PROJECT_BASELINE.md` — git/env/source/dependency/build/analysis/test
  baseline and integrity confirmation.
- `docs/engineering/01_ARCHITECTURE_INVENTORY.md` — 15-point architecture inventory with lines,
  ownership overlaps, circular dependencies.
- `docs/engineering/02_ISSUE_REGISTER.md` — classification of prior findings A–T + 349 analyzer
  diagnostics by severity + newly discovered issues N-01…N-19.
- `docs/engineering/03_PERFORMANCE_BASELINE.md` — device/build/asset measurements and
  runtime launch, startup trace, frame, memory, CPU measurements with method/caveats.
- `docs/engineering/04_TEST_BASELINE.md` — 81/81 tests pass, per-file coverage, missing regression
  matrix.
- `docs/engineering/05_DESIGN_SYSTEM_INVENTORY.md` — tokens, typography, fonts, neumorphism,
  motion inventory, adherence gaps.
- `docs/engineering/PROJECT_PROGRESS.md` — this file.

**Results:**
- Git: `main` @ `b79d7ccc8a175350f072e451f02569f6c0c88d88`; **tracked tree clean**; 11 untracked
  files (official xapk, ai-essay, prototype html, 8 golden-failure PNGs).
- `flutter analyze`: **0 errors, 25 warnings, 324 info = 349** (all pre-existing; 0 introduced).
- `flutter test`: **81 passed / 0 failed / 0 skipped**, 12 files, ≈3 s; 67 unit, 14 widget,
  2 golden.
- Source: 95 Dart files / 29,090 lines in `lib/`; 48 screens / 18,455 lines; 14 services / 3,814;
  9 models / 2,388; 13 widgets / 2,457; 2 utils / 547; 3 theme / 515; `main.dart` 784.
- Env: Flutter 3.41.4 (rev ff37bef603), Dart 3.11.1, DevTools 2.54.1, OpenJDK 17.0.21.1,
  Gradle 8.11.1, AGP 8.9.1, Kotlin 2.1.0, NDK 27.0.12077973, targetSdk 36 / minSdk 24, SDK
  platforms 34/35/36/37.0. Device: Xiaomi 23027RAD4I Android 15 API 35, 1080×2400 120 Hz, 5.77 GB
  RAM, wireless `192.168.1.5:37209` (unlocked and driven for runtime measurements).
- Runtime baseline (details/caveats in `03_PERFORMANCE_BASELINE.md`):
  - Release launch: cold 738 ms median (706–791, n=5), warm 115 ms median (110–131, n=5).
  - Profile startup trace: first frame built 677.9 ms, rasterized 744.4 ms.
  - Frame timings (VM timeline, profile, 12 scenarios with frames; idle 60 s = 0 frames):
    UI p50 0.40–1.00 ms, UI over-budget ≤1.2 %; raster p50 3.93–13.24 ms, over-budget 24.7–100 %
    (lowest: Home→Timetable 24.7 %, Attendance list scroll 30.1 %).
  - CPU: idle ≈0.08 % of one core (release), 0.4 % (profile); scroll burst peak 83 % of one core.
  - Memory: release idle 170–204 MB PSS, peak 212.9 MB across 24 rapid tab switches (no monotonic
    growth); profile session rose 232.8 → 343.5 MB PSS (465.1 MB RSS), fell to 262.0 MB after
    background→foreground — flagged for Phase 11/23 follow-up, not confirmed leak.
- Release APK: 72,233,609 bytes; 73.4 % native libs across 3 ABIs (incl. x86_64), 23.2 % fonts
  (18.3 MB uncompressed); R8 minify on, resource shrinking not configured; **debug-signed**.
- Repo dead assets: ≈15.8 MB unused/duplicate fonts (`assets/fonts/SF-Pro/` duplicate 6.85 MB,
  4 SF Pro Rounded files ≈9.2 MB, 0-byte `Virgo.ttf`).
- Prior audit findings: **18 Confirmed, 2 Partially resolved** (B, G); see register. Key high-severity: POST retried by shared `_execute` (D), auth refresh race
  (E), debug signing (S), missing `/attendance` route hiding the dock (I), demo flags on (A),
  `forceRefresh` not reaching timetable/makeup (B), cache expiration deleting stale data (C).
- New high/medium findings: sessionRefreshes never observed (N-02), original request rejected on
  refresh instead of replayed (N-03), offline launch routes to login (N-04), no stale-on-error
  fallback (N-05), notification refresh does 2 fetches on every dashboard creation + global seen
  lists (N-06), no app lifecycle observer (N-07), destructive Linux launch logout (N-09), fragile
  dock depth tracking (N-11).

**Remaining issues:** see `02_ISSUE_REGISTER.md` §1–§3 (all unfixed by design).
**Relevant files:** all listed in `01_ARCHITECTURE_INVENTORY.md` §16 and `02_ISSUE_REGISTER.md` §5.
**Rollback:** HEAD `b79d7cc…` remains the application baseline; reverting Phase 01 is simply
deleting `docs/engineering/` (no tracked source changed). Checkpoint manifest saved outside the
repo at `/tmp/opencode/phase01_baseline.txt`.

**Blockers carried forward:**
1. Runtime measurements come from one physical device (Xiaomi 23027RAD4I) in a single session;
   profile-mode PSS climbed 232.8 → 343.5 MB during the scripted interaction run (release 24-switch
   test showed no monotonic growth) — investigate in Phase 11/23 with repeated runs.
2. No mocking/HTTP seam exists for auth/cache/navigation tests — Phase 03+ should design test
   fakes without adding unnecessary dependencies (or justify one in `dev_dependencies`).
3. Live credentials must not be used for automated API tests; all endpoint behaviour must be
   verified against `docs/OFFICIAL_API_INVENTORY.md` and fake responses.
4. Demo flags intentionally left `true` in Phase 01 (no changes allowed).
5. `dumpsys gfxinfo` / `SurfaceFlinger --latency` are unusable on this Impeller stack; future frame
   measurements must use a profile build + VM-service timeline as recorded in
   `03_PERFORMANCE_BASELINE.md`.

---

## Phase 02 — Demo data removal and correct schedule states (COMPLETE)

**Scope executed:** removed production demo timetable fallbacks, added explicit empty/error/partial/
refresh-failure state handling in Dashboard and Timetable, preserved real timetable + makeup
parsing, and added isolated widget regression coverage. No dependency, navigation, cache, auth
lifecycle, HTTP retry, design-token or golden changes.

**Deliverables / changes:**
- `AGENTS.md` (repo root): persistent project instructions (identity, startup, engineering,
  design, performance, privacy, verification, version-control rules).
- `lib/screens/dashboard_screen.dart`: removed `kShowDemoClassCards`, `_demoClasses`,
  `_statusFrom` and demo injection/status branches. Added optional test injection for
  `AuthService`/`NotificationService`, refresh/partial flags and `ScheduleNotice` messages.
  Keeps last valid schedule on failed refresh; makeup failures no longer silently look complete.
- `lib/screens/timetable_screen.dart`: removed `kShowDemoClasses`, `_demoClasses`, demo counts,
  demo keys/branches and obsolete comments. Distinguishes successful empty (`[]`), failure
  (`null`), refresh failure with existing data, makeup-failure partial data and
  regular-failure-with-makeup data. Empty/unavailable states and non-empty grids are
  scrollable so pull-to-refresh works; short non-empty grids use
  `AlwaysScrollableScrollPhysics` after physical-device verification caught that pull-to-refresh
  did not fire when cards fit on screen. Unavailable state uses `ErrorRetryWidget` with title
  "Timetable unavailable". Added optional `AuthService` test injection.
- `lib/widgets/schedule_notice.dart` (new): unobtrusive inline partial/refresh failure notice
  using existing design tokens.
- `lib/widgets/error_retry_widget.dart`: optional `title` (default unchanged
  "Something went wrong"); button label made flexible to prevent narrow-width overflow.
- `lib/services/student_service.dart`: minimal timetable/makeup guards so `null`/non-collection
  payloads and error-only rows throw instead of silently becoming successful empty lists;
  legitimate empty `[]` and placeholder-only rows remain successful empties.
- `test/schedule_states_test.dart` (new): 23 synthetic widget tests covering scenarios 01–17,
  including a gesture test for pull-to-refresh on a short non-empty timetable grid.

**State behaviour after Phase 02:**
- Loading: skeleton only, no synthetic classes, no premature empty flash.
- Success with classes: real classes render with existing `TimetableClassCard`; multiple same-code
  lectures, makeup pills and genuine Saturday/Sunday classes preserved.
- Success empty: Dashboard "No classes today" / "Your schedule is clear for today."; Timetable
  "No classes scheduled for [selected day]"; both keep pull-to-refresh.
- Failure with no data: Dashboard "Timetable unavailable" / "Pull down to refresh and try again.";
  Timetable unavailable `ErrorRetryWidget` with same title/subtitle and Try Again, plus pull.
- Partial: makeup failure after regular success shows notice while keeping classes/empty state;
  regular failure with valid makeups preserves dated makeup classes and shows incomplete notice.
- Refresh failure with existing data: previous valid schedule stays visible with non-blocking
  `ScheduleNotice` (no clearing, no demo substitution).

**Results:**
- `flutter test`: **104 passed / 0 failed / 0 skipped** (was 81 passed; +23 new widget tests,
  13 test files). Existing golden tests passed unchanged (`class_card_preview.png`,
  `quick_access_preview.png` not regenerated).
- `flutter analyze`: **0 errors, 25 warnings, 324 info (349)** — identical to Phase 01 baseline;
  0 new warnings/errors, 0 new info after final cleanup.
- Demo search under `lib/`: `kShowDemoClasses`, `kShowDemoClassCards`, `_demoClasses` and
  `_statusFrom` absent. Historical audit references in `docs/engineering/` and `README.md`
  preserved.
- Physical device verification: **performed** on connected Xiaomi `23027RAD4I` (Android 15,
  API 35, 1080×2400, 421 dpi). A temporary synthetic-data preview build (separate application
  id, actual Dashboard/Timetable screens, injected fake `AuthService`/`NotificationService`, no
  network or real data) was installed, driven via adb, and uninstalled; original installed app
  data/session was not modified. Verified skeleton loading; empty Dashboard/Timetable;
  fetch-failure copy/retry/pull-to-refresh; real classes including duplicate `CSE202` and
  former-demo course codes; makeup-only; failed makeup load with preserved classes; failed
  regular load with preserved makeups; failed refresh preserving existing classes on both
  screens; empty state pull-to-refresh updating to a real class; placeholder-only successful
  empty; and real Saturday/Sunday classes via day selector. No Flutter errors or overflows in
  logcat. Device verification caught that a short non-empty Timetable grid could not
  pull-to-refresh; fixed and re-verified on device (synthetic screenshots kept outside the
  repository).

**Files changed (tracked):** `lib/screens/dashboard_screen.dart`,
`lib/screens/timetable_screen.dart`, `lib/services/student_service.dart`,
`lib/widgets/error_retry_widget.dart`.
**Files created:** `AGENTS.md`, `lib/widgets/schedule_notice.dart`,
`test/schedule_states_test.dart`.

**Remaining limitations / follow-ups:**
- `AuthService.fetchTimetable` / `fetchMakeupAdjustments` still collapse caught failures to
  `null` with `print` logs (existing N-12/G); screens now treat `null` vs `[]` distinctly.
- `forceRefresh` still does not propagate through timetable/makeup wrappers (finding B, Phase 03);
  timetable pull refresh still calls blocking `validateSession()`.
- Cached timetable/makeup payloads written by older builds are not revalidated beyond existing
  parser tolerance (6 h TTL; Phase 04 cache lifecycle).
- No shared repository/state yet; both screens still independently parse/group (Phase 09/10).
- Partial notices are inline text banners; no retry-specific network transport tests yet.

**Rollback:** revert the Phase 02 changes to the four tracked files above and delete the three
new files (`AGENTS.md`, `lib/widgets/schedule_notice.dart`, `test/schedule_states_test.dart`);
the application returns to `ac28573` / source baseline `b79d7cc` behaviour with demo flags on.
Phase 02 is committed/pushed as `0388356`; the physical-verification follow-up changes are
tracked on top and must be reverted separately if rolling back.

---

## Phase 03 — Manual refresh repair (COMPLETE; PHYSICAL-DEVICE VERIFICATION COMPLETE 2026-12-21)

**Scope executed:** repaired `forceRefresh` propagation from both schedule screens through
`AuthService` wrappers into `StudentService` and the existing Hive cache; repaired overlapping
refresh handling and screen-local stale-response protection; corrected the Phase 02 follow-up
edge cases (makeup-only preservation, contradictory empty/partial messaging, explicit retry
freshness); added isolated production-service cache tests and widget regression/interaction tests.
No auth-concurrency, HTTP retry policy, global deduplication, repository, navigation, theme,
rendering, dependency or golden changes.

**Confirmed root cause (Finding B):**
- `AuthService.fetchTimetable()` and `AuthService.fetchMakeupAdjustments()` exposed no
  `forceRefresh` parameter and always called `StudentService().fetchTimetableRows()` /
  `fetchMakeups()` with the default `forceRefresh: false`.
- `DashboardScreen._load` called both wrappers without `forceRefresh`; `TimetableScreen._load`
  called a blocking `validateSession()` and then both wrappers without `forceRefresh`.
- `StudentService._cachedList` returned any unexpired cache hit (6 h timetable/makeup TTL) before
  fetching, so pull-to-refresh and explicit retries could display stale cached data and avoid the
  network entirely.

**Previous refresh call chain:**
`RefreshIndicator` → `DashboardScreen._onRefresh/_load(forceRefresh:true)` or
`TimetableScreen._onRefresh/_load(forceRefresh:true)` → plain `AuthService.fetchTimetable()` /
`fetchMakeupAdjustments()` (parameter dropped) → `StudentService.fetchTimetableRows()` /
`fetchMakeups()` with `forceRefresh: false` → `_cachedList` returns unexpired Hive cache (no
network request). Timetable also awaited `AuthService.validateSession()` (extra blocking probe
network request through `_probeDio`) before the fetches.

**Corrected refresh call chain:**
`RefreshIndicator`/explicit Try Again → `_load(forceRefresh:true)` →
`AuthService.fetchTimetable({forceRefresh:true})` + `fetchMakeupAdjustments({forceRefresh:true})`
→ `StudentService.fetchTimetableRows(forceRefresh:true)` / `fetchMakeups(forceRefresh:true)` →
`_cachedList` bypasses `CacheService.get` → existing `ApiClient` GET → `_validatedRows` + error-row
validation → parse → `CacheService.set` on success → parsed result returned to screen. Normal
initial/non-forced loads retain cache-first `forceRefresh:false` behaviour. Timetable refresh no
longer performs the manual `validateSession()` preflight.

**ForceRefresh propagation changes:**
- `lib/services/auth_service.dart`: added optional `bool forceRefresh = false` to
  `fetchTimetable` and `fetchMakeupAdjustments`; forwarded to `StudentService.fetchTimetableRows`
  and `fetchMakeups`. Return types (`Future<List<dynamic>?>`) and existing catch/null contract
  preserved; no duplicate cache handling or new HTTP client introduced.
- `lib/services/student_service.dart`: `_cachedList` now parses/validates the fresh response
  before writing cache; added `_validatedRows` so non-collection payloads, empty maps and lists
  containing only non-map values throw instead of becoming a successful empty result; error-only
  rows still throw; valid `[]` and placeholder-only rows remain successful empty results.
- `lib/services/cache_service.dart`: added optional `init({String? path})` injection seam for
  isolated temporary Hive storage in tests; production callers still use `initFlutter()`.
- `lib/screens/dashboard_screen.dart`, `lib/screens/timetable_screen.dart`: forward `forceRefresh`
  to both wrappers; explicit retry actions request fresh data; initial loads stay cache-first.

**Cache correctness and evidence:**
- Manual `forceRefresh` skips only the read shortcut for that key, requests fresh network data,
  validates before writing, updates that cache key on success, and leaves unrelated keys and
  previous valid entries untouched on failure. A legitimate successful `[]` replaces the cache
  entry and clears outdated schedule classes.
- Production-path tests (`test/production_schedule_cache_test.dart`) exercise real
  `AuthService` → `StudentService` → `ApiClient` → real Hive `CacheService` with only the Dio
  adapter replaced by a controlled fake transport and an isolated temp cache directory +
  mocked secure storage (synthetic IDs only).
- Actual fake-transport invocation counts recorded by those tests:
  - Timetable: normal cached load **0** requests; forced refresh with updated row **1** request
    (CSE416 replaces CSE414); subsequent normal load **0** additional requests; forced refresh
    against HTTP 500 **1** request (non-transient, returns `null`, CSE416/cache preserved);
    subsequent normal load **0** additional requests; forced refresh with legitimate `[]`
    **1** request (cache updated to empty); normal load after empty **0** additional requests.
  - Malformed forced response: **1** request, returns `null`, prior CSE417 cache preserved.
  - Transient connection-error forced refresh: **3** transport attempts (1 initial + existing
    `ApiConfig.maxRetries = 2`), returns `null`, prior CSE418 cache preserved.
  - Makeup: same 0/1/1 cycle with CSE420 → CSE421 → failure → empty `[]`, preserving valid cache
    on HTTP 500 and malformed response.
  - Unrelated-key test: seeded makeups and unrelated key content remain intact after forced
    timetable refresh.

**Session validation decision and justification:**
- Removed the manual `await _authService.validateSession()` from `TimetableScreen` refresh loads.
- `validateSession()` used `_probeDio` (interceptor-free) to make an extra `StudentBasicInfo...`
  request solely to pre-detect a rejected session and trigger `_silentRelogin`. Every schedule
  request already goes through `AuthService._dio`, whose response/error interceptors detect
  session-expired bodies and 401 responses and perform silent re-login/force-logout.
- Therefore the preflight was redundant for schedule requests and unnecessarily blocked/doubled
  network work on manual refresh. Authentication, session expiry, revocation, QuitApp handling and
  logout paths are untouched; the app-startup `validateSession()` in `lib/main.dart` remains.
- Covered by a regression assertion that timetable refresh makes no `validateSession()` call.

**Overlapping refresh handling:**
- Both screens coordinate forced refreshes with a screen-local `_refreshInFlight` future:
  repeated pull-to-refresh/refresh calls during an active forced refresh await the existing
  operation instead of duplicating fetches.
- A per-screen request generation counter (`_requestGeneration`) prevents an older normal load
  (including the delayed initial load) from overwriting a newer forced refresh result; stale
  responses return without `setState`. A newly requested forced refresh is not ignored while a
  normal initial load is running.
- Refresh flags/errors reset reliably at start and in completion/exception paths;
  `mounted` checks prevent setState-after-dispose. Profile background refresh also respects the
  generation guard for user data. Cross-screen coordination remains outside this phase (Phase 08/09).

**Phase 02 follow-up corrections:**
- **9A makeup-only preservation:** Dashboard and Timetable now count date-aware visible makeup
  classes as existing schedule content (`_hasVisibleTodayMakeups` / date-in-week selected-day
  makeup check), so makeup-only schedules are not replaced by skeleton on refresh and survive
  refresh failures (including thrown exceptions) on both screens.
- **9B contextual messaging:** When the regular timetable succeeds with no classes but makeup
  loading fails, Dashboard shows "No regular classes found" / "Makeup schedule is unavailable."
  and Timetable shows "No regular classes scheduled for <day>" plus "Makeup schedule is
  unavailable." instead of claiming a clear day. Legitimate empty regular+makeup responses keep
  existing messages. Duplicate notices are suppressed when the empty state or refresh-failure
  notice already communicates the condition.
- **9C explicit retry:** Timetable `ErrorRetryWidget`/unavailable state and Dashboard
  `ErrorRetryWidget` now call force-refreshing retry handlers (Timetable retry also shows loading
  state); pull-to-refresh keeps content visible without replacing it with a skeleton.
- `TimetableScreenState` was made public with an `@visibleForTesting` `reload()` seam to test a
  forced refresh starting during an in-flight initial load; no production API contract changed.

**Automated verification:**
- `flutter analyze`: **0 errors, 25 warnings, 324 info = 349** — identical to Phase 02 baseline
  (0 new diagnostics).
- `flutter test`: **132 passed / 0 failed / 0 skipped**, 15 test files (104 → 132; +28 tests:
  7 production-service/cache unit tests in `test/production_schedule_cache_test.dart`, 21 widget
  tests in `test/schedule_refresh_test.dart`; existing 23 schedule-state tests preserved with
  fake signatures updated). Both existing golden tests pass unchanged.
- Coverage maps requested scenarios 01–32: propagation (02/03/04/05/06/07/08), production cache
  bypass/preservation/empty/malformed/unrelated keys (09–16), data preservation/messaging
  (17–22), concurrency/lifecycle (23–28), interaction drag/indicator (29–32; 29 locked by the
  existing Phase 02 short-grid drag test).

**Physical-device verification:** **COMPLETE (2026-12-21)**. Verified on the connected Xiaomi
`23027RAD4I` (Android 15 / API 35, 1080×2400) using an isolated temporary
preview copy with separate `applicationId` `com.lputouch.lpu_touch_preview` and label, built from
the current working tree. The harness rendered the real `DashboardScreen` and `TimetableScreen`
through real `AuthService` → `StudentService` → `ApiClient` → Hive `CacheService`, replacing only
the Dio `HttpClientAdapter` with a synthetic recording transport and seeding synthetic secure
storage/rows (no live APIs, credentials, real student data or real app package access); the temp
Hive cache was isolated to the preview package. All **22 scripted checks passed** (12 Dashboard
D01–D12, 12 Timetable T01–T12), covering all 18 requested scenarios and milestones:
- Initial cache-first render `CSE416`; manual pull-to-refresh bypassed the fresh 6 h cache and
  updated `CSE416 → CSE417 → CSE418` with timetable/makeup requests on call 2/3 (status 200) and
  no duplicate requests. Repeated refreshes preserved this behavior on both screens.
- Failed refresh (HTTP 500 on call 2) preserved `CSE416` and showed the refresh-failed notice;
  the next successful refresh updated to `CSE419` and cleared the notice (both screens).
- A 3 s delayed refresh kept the old card visible during the in-flight request (no skeleton
  swap), then updated to `CSE418` with exactly one additional timetable request. A second swipe
  while that refresh was in flight produced no third request (screen-local coalescing).
- Dashboard explicit `Try Again` after a synthetic profile-read failure forced fresh schedule
  data (`CSE422 → CSE423` on timetable call 2), proving cached data from the failed initial
  attempt was bypassed; Timetable `Try Again` after initial HTTP 500 recovered to `CSE424` on
  call 2.
- Makeup-only schedule (`CSE430`) survived a 3 s slow refresh, updated to `CSE431`, and was
  preserved with the refresh-failed notice when both endpoints failed on call 3; regular+makeup
  failure rendered regular classes with the makeup-unavailable notice only.
- Empty regular + failed makeup showed contextual copy (not a "clear day" claim) and recovered
  the normal empty state after refresh; dragging on an empty schedule refreshed to `CSE450`.
- Selected weekday `WED` remained selected and updated `CSE460 → CSE461` after refresh; the
  short one-class grid supported pull-to-refresh on device.
- Logcat showed no Flutter exceptions, overflows or errors; only the expected synthetic
  HTTP 500 fetch-failure logs. The preview package was uninstalled and the temporary copy,
  build artifacts and outside-repo screenshots/UI dumps were removed. The real package
  `com.lputouch.lpu_touch` and its data were never modified (only that package remains installed).

**Performance/resource notes:** No new animations, filters, global listeners or continuous work.
Manual Timetable refresh removes one redundant blocking network probe (faster failure/success
path). No new rendering/complexity costs; device verification above was functional (debug preview
build), not a Phase 23 profile/timeline measurement.

**Files changed:** `lib/screens/dashboard_screen.dart`, `lib/screens/timetable_screen.dart`,
`lib/services/auth_service.dart`, `lib/services/cache_service.dart`,
`lib/services/student_service.dart`, `test/schedule_states_test.dart`.
**Files created:** `test/production_schedule_cache_test.dart`,
`test/schedule_refresh_test.dart`.

**Remaining limitations / follow-ups:**
- Phase 04 cache lifecycle defects remain: `CacheService.get` still deletes stale entries before
  `getStale` can read them (finding C), `_cachedList` has no stale-on-error fallback (N-05), and
  `CacheService.set` remains three non-atomic writes (N-08). Manual forced refresh avoids these by
  bypassing the read shortcut and only writing after validation; normal expired-cache reads still
  follow existing semantics until Phase 04.
- Cache ordering/deduplication across two screens (or multiple callers) is not globally
  coordinated; screen-local generation guards cover each screen's own overlap. Shared repository/
  request coordination remains Phase 08/09.
- `AuthService` wrappers still log and return `null` on failure (N-12/G); screens distinguish
  `null` from valid `[]`. Logging hygiene and auth concurrency belong to later phases.
- Physical-device verification is complete; no known Phase 03 blockers remain. Global cross-screen
  request coordination, auth-concurrency policy and cache lifecycle fixes stay in their later
  phases.

**Rollback:** revert the 5 changed `lib/` files, the `test/schedule_states_test.dart` fake
signature update and this documentation; delete `test/production_schedule_cache_test.dart` and
`test/schedule_refresh_test.dart`. No database/migration, dependency or committed asset changes.
The working tree started from base commit `f47480c38e5a7e36267ec89ac0fd08dfef57c8a8`.

## Phase 04A — Cache storage and lifecycle foundation (COMPLETE; PHYSICAL-DEVICE VERIFICATION COMPLETE 2026-12-21)

**Scope executed:** replaced the split payload/timestamp/TTL cache storage with one versioned cache
record per logical key, introduced explicit cache states, repaired read semantics (stale entries are
retained instead of deleted on read), added domain retention policies, added safe lazy legacy
handling, and hardened corruption/failure paths. No user-visible stale-data fallback, HTTP retry
change, auth redesign, dependency change, UI change or golden change.

**Confirmed defects before implementation:**
1. `get()` deleted an expired entry (`invalidate`) before `getStale()` could read it (finding C).
2. `set()` wrote payload, timestamp and TTL through three independent Hive operations (N-08).
3. Missing metadata left orphaned payloads that could still be returned by `getStale()`.
4. Legacy entries had no explicit schema version and `getStale()` ignored age entirely.
5. Invalid cached JSON could throw out of `get()`/`getStale()`.
6. Existing callers relied on `get()`/`getStale()`/`isExpired()` behaviour (profile,
   bearer token, QR, all domain caches).
7. `bearer_token` and `student_qr` could be served stale indefinitely by `getStale()`.

**New architecture (details in `06_CACHE_ARCHITECTURE.md`):**
- New `lib/services/cache_record.dart`: `CacheRecord` (schema v1), `CacheState`
  (`missing`/`fresh`/`stale`/`expired`/`invalid`) and `CacheLookup`.
- New Hive box `lpu_cache_records` (`Box<String>`) stores one JSON envelope per key:
  `{lpu_cache_record, schemaVersion, writtenAtMs, freshUntilMs, discardAfterMs, payload}`.
  One `put` per entry; no separate timestamp/TTL writes.
- Legacy boxes `lpu_cache_data` (`Box<String>`) and `lpu_cache_meta` (`Box<int>`) remain and are
  read in place. A legacy entry is removed when the key is rewritten or invalidated. No bulk
  startup migration; no box scans on read.
- `get()` returns only fresh payloads and never deletes retained stale data. `getStale()` returns
  fresh or retained-stale data and never returns expired/invalid data. `isExpired()` is true for
  missing/invalid/stale/expired. New helpers: `lookup()`, `isFresh()`, `isRetained()`.
- Exact boundaries: `now == freshUntil` → stale; `now == discardAfter` → expired.
- Policies: timetable freshness 6 h / retention 48 h; makeups 6 h / 24 h; every other domain
  retention = freshness (no stale window); sensitive names (bearer token, QR, fee/payment,
  admit card/exam attendance, `fee_statement_*`) can never be extended.
- `set()` rejects null payloads and failed serialization without touching the previous valid entry;
  it returns `Future<bool>` (existing callers await and ignore it) and accepts an optional
  `retention`. Retention shorter than freshness throws `ArgumentError`.
- Malformed JSON, unsupported schema, missing/wrong metadata, invalid ordering, non-positive TTL
  and write timestamps more than 5 minutes in the future are treated as invalid and never served.
- Legacy keys are trusted only when account-scoped (`u:<id>:<name>`) or one of the historical
  auth globals (`profile`, `bearer_token`, `student_qr`); ambiguous legacy ownership is discarded.
- `invalidate()` removes new + legacy formats; `invalidateAll()` clears all three boxes; `dispose()`
  closes all three.

**Files changed:** `lib/services/cache_service.dart`.
**Files created:** `lib/services/cache_record.dart`, `test/cache_lifecycle_test.dart`,
`docs/engineering/06_CACHE_ARCHITECTURE.md`.

**Automated verification:**
- `flutter analyze`: **0 errors, 25 warnings, 324 info = 349** — identical to the Phase 03 baseline
  (0 new diagnostics).
- `flutter test`: **177 passed / 0 failed / 0 skipped**, 16 test files (132 → 177; +45 cache
  lifecycle tests). Existing `production_schedule_cache_test.dart` (7) and
  `schedule_refresh_test.dart` (21) pass unchanged. Both goldens unchanged.
- `test/cache_lifecycle_test.dart` uses temporary Hive storage, synthetic keys/payloads and an
  injected deterministic clock; it covers basic storage, exact freshness/discard boundaries,
  timetable 48 h / makeup 24 h retention, non-opted domains, invalidation, legacy timestamp
  preservation, repeated idempotent transition, interrupted migration, corruption/failure,
  expired bearer/QR rejection, account isolation and persistence across close/reopen.

**Physical-device verification:** **COMPLETE (2026-12-21)** on the connected Xiaomi `23027RAD4I`
(Android 15 / API 35, serial `ca4e432b`). An isolated preview build with a separate
`applicationId` `com.lputouch.lpu_touch_p04a` used the real `CacheService`/Hive boxes and the real
`AuthService`/`StudentService`/`ApiClient` path, with a fake Dio transport, synthetic
secure-storage IDs and a persisted clock offset. All 11 requested checks passed: fresh load,
fresh schedule across restart, expired normal read = miss, retained stale retrievable, permanently
expired rejected, successful overwrite, failed refresh preserving valid data, cache clearing,
legacy read + migration, repeated reopening, and Phase 03 manual forced refresh (request counts
1 → 2, no extra normal-load request). No Flutter exceptions in logcat. The preview package/copy
were removed; the real package and its data were untouched. Evidence is outside the repo at
`/tmp/opencode/phase04a_device_log.txt`.

**Remaining limitations / follow-ups:**
- No user-visible stale-on-error fallback yet: `StudentService._cachedList` still calls only
  `get()`; retained timetable/makeup data is infrastructure for Phase 04B (N-05 remains open).
- `AuthService.fetchProfile`'s `getStale('profile')` branch is effectively unused because profile
  retention defaults to its TTL (the same outcome as the old defect-C behaviour). Phase 04B/07 may
  assign an explicit profile policy.
- Global auth keys (`profile`, `bearer_token`, `student_qr`) remain unscoped until Phase 07.
- Expired/invalid records are not eagerly evicted (deliberate, to avoid cleanup races); bounded
  eviction/size limits remain Phase 11.
- No stronger crash-durability is claimed than Hive provides; the single record removes the old
  split-write window but is not an application-level transaction.
- Clock changes beyond 5 minutes invalidate affected records (safe cache misses, not stale
  serving).

**Rollback:** revert `lib/services/cache_service.dart` to the Phase 03 version; delete
`lib/services/cache_record.dart`, `test/cache_lifecycle_test.dart` and
`docs/engineering/06_CACHE_ARCHITECTURE.md`. Before rolling back on a device, use Settings → Clear
Cache in the Phase 04A build to empty all three boxes (does not touch credentials/session).
The old version ignores `lpu_cache_records`; legacy keys rewritten by Phase 04A become cache misses
and refetch. No dependency, asset or schema-version bump is involved.

## Phase 04B — Stale-data fallback and offline schedule recovery (COMPLETE; automated verification complete 2026-12-21; on-device preview verification partial)

**Scope executed:** used the Phase 04A retention infrastructure to serve retained timetable and
make-up schedule data on failed normal loads, with explicit freshness metadata and a clearly
labelled UI notice. Manual/forced refreshes still bypass cache, sensitive/non-schedule data never
gets a stale fallback, permanently expired/invalid data is never shown, and Phase 03 refresh
behaviour is preserved. No dependency, golden, visual-identity or unrelated UI change.

**Changes:**
- New `lib/services/cache_fetch_result.dart`: lightweight `CacheFetchResult<T>` (`data`,
  `isStale`, `writtenAt`) returned by cache-backed fetches. Fresh cache hits and fresh network
  responses have `isStale=false`, `writtenAt=null`; stale-on-error fallbacks carry `isStale=true`
  and the original cache write time.
- `lib/services/student_service.dart`: `_cachedListWithMeta` now performs strict cached-row
  decoding, fresh lookup via cache state, network fetch with existing validation, and — only on
  non-forced failure — one retained stale lookup (`state == stale` only). It parses the stale
  rows with the same parser/validation; shape-invalid, error-only, expired, missing or invalid
  data is never served. Old `_cachedList`/`fetchTimetableRows`/`fetchMakeups` signatures are
  preserved by delegating to result-returning variants.
- `lib/services/auth_service.dart`: added `fetchTimetableResult` and
  `fetchMakeupAdjustmentsResult`; existing `fetchTimetable`/`fetchMakeupAdjustments` wrappers
  remain source-compatible and delegate to them. `forceRefresh` bypasses both fresh and stale
  cache reads; failures still return `null`.
- `lib/services/...` (no new deps): schedule domain only (timetable 48 h retention, makeups 24 h)
  can enter the stale state. Announcements/attendance/messages/credentials/QR have
  `retention == freshness`, so the stale fallback path cannot trigger for them.
- `lib/screens/dashboard_screen.dart`, `lib/screens/timetable_screen.dart`: consume result
  variants, track stale status/`writtenAt` per timetable and makeups, preserve Phase 03
  refresh-failure handling, and render a `ScheduleNotice` whenever displayed schedule content is
  stale. Stale notice shows the saved timestamp and remains alongside any refresh-failure notice.
- `lib/widgets/schedule_notice.dart`: added `ScheduleNotice.staleScheduleMessage(writtenAt)` —
  "You're offline. Showing saved schedule from dd/mm HH:mm. Pull down to refresh." (or a generic
  saved-schedule message when timestamp is unavailable).
- Profile policy decision: `profile` is not given extended retention (personal data; retention
  remains its 1 h TTL). `AuthService.fetchProfile`'s existing `getStale('profile')` branch stays
  effectively inert. Full account isolation for global auth keys remains Phase 07.
- Existing test fakes in `test/schedule_states_test.dart` and `test/schedule_refresh_test.dart`
  were updated to implement the two new result methods by delegating to their existing helpers;
  no existing expectation changed.

**Files changed:** `lib/services/student_service.dart`, `lib/services/auth_service.dart`,
`lib/screens/dashboard_screen.dart`, `lib/screens/timetable_screen.dart`,
`lib/widgets/schedule_notice.dart`, `test/schedule_states_test.dart`,
`test/schedule_refresh_test.dart`.
**Files created:** `lib/services/cache_fetch_result.dart`,
`test/offline_schedule_fallback_test.dart`, `test/schedule_freshness_test.dart`.

**Automated verification:**
- `flutter analyze`: **0 errors / 25 warnings / 324 info = 349** — unchanged from Phase 04A;
  0 new diagnostics.
- `flutter test`: **205 passed / 0 failed / 0 skipped**, 18 test files (177 → 205; +28 tests:
  16 production-path offline fallback tests + 12 freshness/UI widget tests). Existing
  `production_schedule_cache_test.dart` (7), `schedule_refresh_test.dart` (21),
  `schedule_states_test.dart` (23) and `cache_lifecycle_test.dart` (45) all pass unchanged in
  behaviour. Both goldens unchanged.
- Offline fallback tests cover: fresh cache not stale/no request; stale timetable fallback at
  >6 h and exact 6 h boundary; retained stale makeups within 24 h; permanent expiry at 48 h
  timetable / exact 24 h makeups never served; forced refresh bypasses stale and returns null on
  failure; successful normal load replaces stale cache with fresh data; repeated failures do not
  extend age; shape-invalid and error-only stale payloads rejected; expired announcements and
  expired bearer/QR not served stale; old raw wrappers expose stale fallback correctly.
- Freshness UI tests cover: Dashboard/Timetable stale timetable cards plus labelled notice;
  stale empty timetable labelled as saved (not unavailable); stale makeup-only schedule visible;
  fresh schedules show no stale notice; failed manual refresh preserves stale data and shows
  both stale + refresh-failed notices; no cached data shows unavailable without stale label;
  timestamp formatting in `staleScheduleMessage`.
- Phase 03 manual `forceRefresh` propagation, failed-refresh preservation, cache bypass/update
  and refresh-coalescing/gesture tests remain green.

**Physical-device verification (partial, 2026-12-21):** The Xiaomi `23027RAD4I` (Android 15 /
API 35, serial `ca4e432b`) ran an isolated preview APK (`com.lputouch.lpu_touch_p04b`, separate
application id, using real `CacheService`/Hive, real `AuthService`/`StudentService`/`ApiClient`,
real `DashboardScreen`/`TimetableScreen`, a fake transport, synthetic IDs/rows and an injected
clock; real package `com.lputouch.lpu_touch` untouched). Observed device results:
- Step 0 (stale cache seeded 7 h ago): Dashboard showed retained `CSE700` and `CSE710`,
  "Showing saved schedule" present, "Timetable unavailable" absent.
- Step 1: Timetable showed retained `CSE700`/`CSE710` with "Showing saved schedule" and no
  unavailable state; forced refresh (successful synthetic transport) issued 2 requests, updated
  to `CSE701`, removed `CSE700` and cleared both the stale notice and refresh-failed notice.
- Step 2 (cache seeded 49 h ago, beyond 48 h retention): `CSE702`/`CSE712` absent, no saved
  schedule notice, "Timetable unavailable" shown.
- Step 3 (expired announcement no-fallback) was **not valid on device**: the preview harness's
  fake transport returned HTTP 200 `[]` for announcements instead of failing, so the read
  exercised a successful empty network response, not fallback. After correcting the harness,
  reinstall was blocked by MIUI (`INSTALL_FAILED_USER_RESTRICTED`), so this check is covered by
  the automated `offline_schedule_fallback_test.dart` tests only. The preview package was
  uninstalled; the real package and its data were untouched.

**Remaining limitations / follow-ups:**
- Device re-check of the corrected expired-announcement no-fallback harness remains optional;
  automated coverage exists.
- Stale schedule notice is informational only; no separate offline banner state or manual
  "use saved data" dialog was added.
- `profile` stale branch remains inert by decision; global auth keys still unscoped until Phase 07.
- Expired/invalid record eviction and size limits remain Phase 11.
- Clock changes beyond 5 min still invalidate affected records (safe cache misses).

**Rollback:** delete `lib/services/cache_fetch_result.dart`, the two new test files, and revert
the Phase 04B edits in `student_service.dart`, `auth_service.dart`, the two schedule screens,
`schedule_notice.dart` and the two fake test updates. Phase 04A cache format and docs remain
intact; no dependency/schema change is involved.

## Phase 04C — Cache correctness hardening (COMPLETE; automated + physical-device verification 2026-12-21)

**Scope executed:** targeted corrective hardening following independent review of Phase 04A/04B.
No new cache format, retention duration, dependency, UI/design change, golden change, HTTP retry
redesign, authentication concurrency redesign, request deduplication or shared repository was
introduced. No later phase or unrelated file was changed.

**Confirmed corrective findings:**
1. `StudentService._cachedListWithMeta` wrapped network fetch, response validation/parsing and
   cache persistence in one broad `catch`; any failure after a non-forced request could qualify
   for stale fallback, including auth failures, cancellations, validation errors, programming
   exceptions and cache write errors.
2. The fallback did not re-check that the cache key still belonged to the current account after
   the failed fetch.
3. A cache persistence exception/false return could turn a valid fresh network response into a
   stale substitute or a synthetic failure; cache writes were coupled to network success.
4. `_validatedRows` accepted any non-empty map as a single row and selected the first arbitrary
   list-valued property, allowing metadata objects/unsupported envelopes to become misleading
   successful schedule results.
5. Fresh cached payloads were decoded but not validated against the same schedule resource shape
   before parsing/serving.
6. Phase 04B's corrected expired-announcement device check remained pending because its harness
   returned HTTP 200 `[]` instead of failure and a reinstall was then blocked by MIUI.

**Implementation changes:**
- `lib/services/api_client.dart`: added backward-compatible `ApiFailureKind` and an optional
  `failureKind` field on `ApiException` (`unknown`, `timeout`, `connection`, `cancelled`,
  `http`, `unauthorized`, `decode`). Timeouts, connection errors, cancellations, 401/session
  expiry, non-2xx HTTP statuses and non-JSON decode errors are classified explicitly without
  changing existing retry behaviour. Missing credentials now map to unauthorized/session expired.
- `lib/services/student_service.dart`:
  - Added explicit `_isEligibleStaleFallback(error)` predicate and separate fetch/parse vs cache
    persistence handling in `_cachedListWithMeta`.
  - Fallback remains only for non-forced requests, only for approved transient availability
    errors, only when `_sameCacheAccount(key, name)` confirms the request account still owns the
    key, only when the retained lookup state is `stale` (inside domain retention), and only after
    strict cached-row decoding plus resource validation/parsing.
  - Added sanitized cache persistence diagnostics (logical name + error runtime type only; no
    payload, credentials, URLs or PII) and debug-friendly `debugPrint`; a failed write is
    best-effort and never changes the returned fresh result or triggers extra network attempts.
  - Strengthened resource-specific `_validatedRows` for timetable/makeups and reused
    `_areValidScheduleRows` for fresh cached and retained stale payloads.
- `lib/services/cache_service.dart`: added `CacheWriteFault` and an `@visibleForTesting`
  `debugWriteFault` seam to inject serialization failure, write exception or false return from
  `set()` in isolated tests only. Production cache policy, envelope format and storage layout are
  unchanged.
- `test/offline_schedule_fallback_test.dart`: extended by 30 targeted regression tests (16
  historical tests preserved; 46 total in file).

**Stale fallback eligibility matrix:**

| Failure/condition | Classification | Stale fallback? |
|---|---|---|
| Connection unavailable (`connectionError`, status null) | `ApiFailureKind.connection` | Yes, only normal request + retained policy + account match + valid payload |
| Connection/send/receive timeout (status null) | `ApiFailureKind.timeout` | Yes under the same safeguards |
| HTTP 500 / 502 / 503 / 504 | `ApiException` `http` with approved status | Yes under the same safeguards |
| HTTP 401 / missing credentials / expired session | `unauthorized` + `isSessionExpired=true` | **No** |
| HTTP 403 | `http` with status 403 | **No** |
| Explicit `QuitApp: Yes` revocation / forced logout | `unauthorized` + `isSessionExpired=true` | **No** |
| Logged-out state / no credentials | `unauthorized` (401) | **No** |
| Cancelled request | `ApiFailureKind.cancelled` (not `isNetwork`) | **No** |
| Unexpected programming exception | Non-`ApiException` | **No** |
| Response validation/parsing/decode failure | `ApiException` unknown/decode or parser error | **No** |
| Cache persistence exception or `set()` false | Caught after successful fetch | **No fallback; fresh result returned** |
| Account mismatch after failed fetch | `_sameCacheAccount` false | **No** |
| Permanently expired / invalid / missing retained cache | Lookup state not `stale` or decode/validation fails | **No** |
| `forceRefresh: true` | Cache reads skipped entirely | **No** |
| Non-opted domain (announcements, attendance, messages, profile, sensitive keys) | Retention == freshness, no stale window | **No** |

**Authentication/session safety:** stale fallback is never used for HTTP 401/403, session
expiry, revocation (`QuitApp`), logged-out state or account mismatch. The fallback path compares
the original request key with `ApiClient.cacheKey(name)` before returning retained data; this
check runs only after a failed fetch, not on normal cache hits, UI builds or frames. Residual
cross-session limitations are explicit: this is not the Phase 06 single-flight refresh/session
generation redesign and does not scope the global auth keys (`profile`, `bearer_token`,
`student_qr`) that remain Phase 07 work.

**Cache persistence failure handling:** network fetch and parsing finish before persistence is
attempted. If serialization fails, `set()` throws or `set()` returns `false`, the valid parsed
fresh response is still returned with `isStale=false`/`writtenAt=null`; the previous valid cache
entry is left untouched where storage permits; no artificial network error or stale substitution
is produced; no automatic retry is added; no UI warning banner is added. Diagnostics contain
only the logical cache name and error type.

**Schedule validation rules:** validation is resource-specific for `timetable` and `makeups` and
runs on fresh network responses, fresh cached payloads and retained stale payloads. Accepted:
`[]`, recognised wrapped empty lists, verified timetable rows (`AttendanceDay`/`Day`/`WeekDay`/
`AttendanceTime`/`Description`, including `AttendanceDay: NA` placeholder rows), verified makeup
rows (the nine documented fields and supported `MakeupAdjustmentDate` forms), verified
single-record maps, placeholder-only schedules and legitimate responses with additional
informational fields. Rejected: arbitrary metadata objects (e.g. `message`/`success:false`,
`status:maintenance`/`code:503`), error-only collections, invalid scalar collections, unsupported
wrappers (only established schedule wrapper keys such as service-specific `...Result`, `data`,
`result`, `items`, `rows`, `item1` are recognised; ambiguous multiple wrappers rejected),
explicit failure envelopes even with empty nested lists, and collections that silently lose
invalid entries. Mixed valid/invalid records are not silently truncated: non-map entries or
non-schedule maps reject the response; mixed error rows are dropped only when at least one valid
schedule row remains, while error-only collections are rejected. Malformed responses never
overwrite previously valid cache entries.

**Automated verification:**
- Baseline before Phase 04C: `flutter test` **205 passed / 0 failed / 0 skipped**, 18 files;
  `flutter analyze` **0 errors / 25 warnings / 324 info = 349**.
- After Phase 04C: `flutter test` **235 passed / 0 failed / 0 skipped**, 18 files (+30 tests in
  `test/offline_schedule_fallback_test.dart`); both goldens pass unchanged.
- Cache-focused suites separately: `cache_lifecycle_test.dart` 45, `offline_schedule_fallback_test.dart`
  46, `production_schedule_cache_test.dart` 7, `schedule_freshness_test.dart` 12,
  `schedule_refresh_test.dart` 21 — all pass.
- `flutter analyze` after Phase 04C: **0 errors / 25 warnings / 323 info = 348** (no new
  diagnostics; one existing `prefer_const_constructors` info removed by using `const
  ApiException` in `api_client.dart`).
- New tests cover all Phase 04C eligibility, cache-persistence, validation, account/session and
  regression-preservation requirements without duplicating existing Phase 03/04B coverage.

**Physical-device verification — COMPLETE (2026-12-21):** On the connected Xiaomi `23027RAD4I`
(Android 15 / API 35, serial `ca4e432b`, 1080×2400), an isolated preview APK with separate
`applicationId` `com.lputouch.lpu_touch_p04c` and label `LPU P04C Preview` used the real
`CacheService`/Hive boxes and real `AuthService`/`StudentService`/`ApiClient`/`TimetableScreen`
path with a fake Dio transport, synthetic credentials/rows and controlled clocks. All five
required checks passed:
1. Expired announcements were not returned as retained fallback (`expired_announcements_no_fallback=true`).
2. Eligible expired-but-retained timetable was returned during simulated failure (`retained_timetable_fallback=true`).
3. HTTP 401 and HTTP 403 did not produce stale schedule fallback (`401_no_fallback=true`, `403_no_fallback=true`).
4. A valid fresh response survived an injected cache write exception, remained visible in the
   actual Timetable UI, and the previous valid stale cache entry was preserved (`fresh_survives_cache_failure=true`,
   `fresh_visible=true`).
5. Successful network recovery updated visible timetable data, wrote fresh cache and cleared
   stale indicators (`stale_indicator_before=true`, `fresh_visible_after_recovery=true`,
   `stale_indicator_cleared=true`, `fresh_cache_after_recovery=true`).
No `FATAL EXCEPTION`, `E/flutter` or unhandled exception lines appeared in the checked logcat.
The preview package was uninstalled and the temporary preview copy/APK/build artifacts were
removed; the real `com.lputouch.lpu_touch` package and its data were untouched. Evidence log:
`/tmp/opencode/phase04c_device_log.txt`.

**Remaining limitations / deferred work:**
- Account identity is checked only at fallback time via the account-scoped cache key; full
  session-generation concurrency/replay remains Phase 06 and account-scoped auth globals remain
  Phase 07.
- Global request deduplication/coordination remains Phase 08; shared schedule repository remains
  Phase 09.
- Bounded cache eviction/size limits remain Phase 11; Hive durability still does not claim
  application-level crash atomicity.
- Existing broad `AuthService` wrapper logging/`return null` behaviour (N-12/G) is not redesigned
  here; Phase 04C only added sanitized diagnostics for cache persistence failures.
- No stale-while-revalidate UI, retry policy change, performance optimization or unrelated
  cleanup was added.

**Files modified (Phase 04C):** `lib/services/api_client.dart`, `lib/services/cache_service.dart`,
`lib/services/student_service.dart`, `test/offline_schedule_fallback_test.dart`, plus this
documentation (`PROJECT_PROGRESS.md`, `02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`,
`06_CACHE_ARCHITECTURE.md`).

**Rollback:** revert the four Phase 04C source/test files to base commit `abd3891` (preserving
unrelated untracked files); no dependency, golden, database schema or cache-record format change
is involved, so existing Phase 04A/04B cache data remains valid and no device cache clear is
required. Remove the Phase 04C doc sections or revert the docs to their Phase 04B state.

## Phase 05A — HTTP retry policy (COMPLETE; automated + physical-device verification 2026-12-21)

**Scope executed:** fixed finding **D (S1)** — automatic replay of POST/mutation and unclassified
GET requests. Added an explicit request policy, propagated it through all service call sites,
hardened transient-failure classification, made backoff cancellation-aware, and reviewed the
`AuthService` interceptors for replay. No Phase 05B UI double-tap work, Phase 06 auth-concurrency
redesign, Phase 07 credential isolation, Phase 08 deduplication, repository/queue, dependency,
UI/theme/navigation or golden change was introduced.

**Implementation changes:**
- `lib/services/api_client.dart`: added `RequestPolicy { safeRead, authentication, mutation,
  noRetry }`; `get()` and `post()` default to `noRetry`; `post()` hard-codes
  `allowAutomaticRetry: false`; `_execute()` receives the explicit policy and only retries when
  `allowAutomaticRetry && policy == safeRead && transient && attempt < maxRetries`.
  `_isTransientTransportFailure()` accepts only status-null `connectionTimeout`, `sendTimeout`,
  `receiveTimeout` and `connectionError`; `DioExceptionType.unknown`, certificates, cancellations,
  all HTTP statuses (including 5xx) and decode/programming errors never retry. Added optional
  `CancelToken` support with pre-cancel handling, cancellable backoff and stored-session checks
  before/after backoff so logout/session invalidation during the request or backoff prevents
  replay. Preserved `maxRetries = 2`, `retryBackoff = 400 ms` (400 ms/800 ms) and the existing
  `ApiFailureKind` classification.
- `lib/services/student_service.dart`, `academic_service.dart`, `fee_service.dart`,
  `campus_service.dart`, `engagement_service.dart`: `_mobileGet` helpers now default to
  `noRetry` and take an explicit `policy`; `_mobilePost` passes `mutation`; verified
  side-effect-free GETs explicitly opt into `safeRead`; all POSTs are classified; read-shaped
  POSTs `GetMyMessagesHistory` and `GetDEContinueFee` use `noRetry`; side-effecting GETs
  `GenerateLeaveOTP`, `ValidateLeaveOTP`, `GetDEPaymentLink` and `ValidateTestKey` use `noRetry`.
  `CampusService.generateLeaveOTP()` is protected (1 attempt only).
- `lib/services/auth_service.dart`: review confirmed no automatic replay — `onResponse` rejects
  the original request with a synthetic `badResponse` after silent re-login, and `onError`
  passes the original 401 through after recovery; neither replays the failed request. Added
  explanatory comments documenting the invariant and the existing process-wide
  `_reloginInFlight` limitation (Phase 06 work, not redesigned here).
- `test/http_retry_policy_test.dart` (new, 51 tests): production-path fake-transport coverage of
  safe-read retries, mutation safety (timeout/send/connection/unknown/500/401/lost-response/auth
  refresh), side-effecting GETs and read-shaped POSTs, permanent/special/cancellation/logout
  failures, Phase 03/04C regressions and real domain mutation call sites.

**Classification summary (full inventory and matrix in `07_HTTP_RETRY_POLICY.md`):**
- 165 service API call sites audited: **134 safeRead GET**, **25 mutation POST**,
  **4 side-effecting noRetry GET**, **2 read-shaped noRetry POST**.
- Max attempts: safe read **3** (1 initial + 2 retries); mutation, auth, side-effecting GET,
  read-shaped POST and unknown/default operations **1**.
- Retry eligibility: safe reads only on status-null connection/timeout transport failures.
  HTTP 400/401/403/404/409/422/500/502/503/504, session expiry/revocation, cancellation,
  certificate failure, malformed/JSON decode, business rejection, programming exceptions and
  cache persistence failures never retry. `DioExceptionType.unknown` with null status is not
  transient.
- Phase 04C stale fallback remains a separate decision: retry exhaustion can still serve eligible
  retained schedule data on connection/timeout; HTTP 5xx is not retried but can still serve stale
  schedule data; auth/cancellation/decode/validation failures never fall back.

**Automated verification:**
- Baseline before Phase 05A: `flutter test` **235 passed / 0 failed / 0 skipped**, 18 files;
  `flutter analyze` **0 errors / 25 warnings / 323 info = 348**.
- After Phase 05A: `flutter test` **286 passed / 0 failed / 0 skipped**, **19 files** (+51 new
  tests); targeted retry/cache suites **149 passed**; both goldens pass unchanged.
- `flutter analyze` after Phase 05A: **0 errors / 25 warnings / 323 info = 348** — unchanged; no
  new warnings or errors.

**Physical-device verification — COMPLETE (2026-12-21):** On the connected Xiaomi `23027RAD4I`
(Android 15 / API 35, serial `ca4e432b`, 1080×2400), an isolated temporary preview copy with
separate applicationId `com.lputouch.lpu_touch_p05a` and label `LPU P05A Preview` used the real
`ApiClient`/`AuthService`/service/`CacheService` path with a fake Dio transport and synthetic
credentials/responses (no live API, OTP, payment or submission). All 11 checks passed: safe-read
retry success on attempt 3; safe-read max 3 attempts; mutation connection timeout single-attempt;
mutation send timeout single-attempt; actual `generateLeaveOTP` single-attempt with matching URL;
unknown/default policy single-attempt; cancellation during backoff stopped at 1 attempt
(`cancelled`); logout during backoff stopped at 1 attempt (`unauthorized`, 401); HTTP 500
single-attempt; read-shaped POST single-attempt; mutation 401 auth recovery without replay. No
`FATAL EXCEPTION`, `E/flutter` or unhandled Flutter exception appeared in checked logcat. The
preview package was uninstalled and temporary preview copy/artifacts were removed; the real
`com.lputouch.lpu_touch` package and its data were untouched. Evidence log:
`/tmp/opencode/phase05a_device_log.txt`.

**Remaining limitations / deferred work:**
- Phase 06 auth concurrency/single-flight refresh and deliberate queued replay remain pending;
  `_reloginInFlight` is still process-wide and the 15 s cooldown can refuse a genuinely new
  expiry. Auth recovery rejects rather than replays the original request.
- Phase 05B UI double-tap prevention and caller-level cancellation wiring remain pending.
- No idempotency keys, request queues, repositories or global deduplication were added
  (Phases 08/09). Side-effect classification is based on the documented API inventory and
  call-site semantics, not live production probing.
- HTTP 5xx is not retried by the HTTP layer (Phase 04C stale schedule fallback is separate).
- `DioExceptionType.unknown` and certificate failures are not retried.
- Broad legacy `AuthService` wrapper logging/`return null` behavior (N-12/G) and Phase 07
  account-scoped auth globals are unchanged.

**Files modified (Phase 05A):** `lib/services/api_client.dart`,
`lib/services/auth_service.dart`, `lib/services/student_service.dart`,
`lib/services/academic_service.dart`, `lib/services/fee_service.dart`,
`lib/services/campus_service.dart`, `lib/services/engagement_service.dart`, plus this
documentation (`PROJECT_PROGRESS.md`, `02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`,
`07_HTTP_RETRY_POLICY.md`). New test: `test/http_retry_policy_test.dart`.

**Rollback:** revert the seven Phase 05A service files to base commit
`39d77fe0c4a0f7440a849fdd15a54f9e61d53` (preserving unrelated untracked files), delete
`test/http_retry_policy_test.dart`, remove `07_HTTP_RETRY_POLICY.md` and revert the Phase 05A
doc sections. No dependency, cache/schema, golden or API-contract change is involved.

## Phase 05B.1 — Submission safety foundation + hostel/OTP integration (COMPLETE; automated + physical-device preview verification 2026-12-21)

**Scope executed:** built the reusable `lib/core/submission/` foundation and integrated it only
into `HostelScreen` OTP generation and leave application submission. At the time of Phase 05B.1
the remaining 05B.2–05B.4 screens (quiz, attendance, fees, visitor pass, laundry/mess, RMS,
BackToBasics, feedback, etc.) were untouched and not started; quiz was later addressed in Phase
05B.2A and all other screens remain untouched. No HTTP retry engine, auth/session concurrency,
cache, dependency, navigation, theme, API contract or golden change was introduced.

**Implementation changes:**
- `lib/core/submission/submission_state.dart` (new): `SubmissionStatus { idle, validating,
  submitting, succeeded, rejected, uncertain }`.
- `lib/core/submission/submission_controller.dart` (new): per-operation `SubmissionController`
  with synchronous `beginSubmission()`, `beginValidation()`, `cancelValidation()`,
  `startSubmission()`, `complete(outcome)`, `release()`, `reset()` and guarded `run()`;
  independent instances (no global queue), no new dependencies/state framework, disposal-safe
  no-ops/no notifications after dispose, and safety completion of an unexpectedly busy guard.
- `lib/core/submission/submission_outcome.dart` (new): immutable `SubmissionOutcome`
  (`confirmedSuccess`, `confirmedRejection`, `uncertain`, `preDispatchFailure`);
  `classifySubmissionResponse()` and `classifySubmissionError()`. Explicit success markers are
  required; empty/list/malformed/message-only/unknown responses are uncertain; explicit
  rejection/HTTP 4xx with safe scalar message is rejection; timeout/connection/unknown/cancel/
  decode/HTTP 5xx/other errors are uncertain; local missing-credential/token failures are
  pre-dispatch failures; no raw payload/exception text or `response.toString() ?? 'Submitted'`
  fallback remains. Response shapes for `GenerateLeaveOTP` and `InsertLeaveApplication` are not
  documented in `docs/OFFICIAL_API_INVENTORY.md`; classification is conservative and this
  limitation is documented in `08_SUBMISSION_SAFETY.md`.
- `lib/screens/hostel_screen.dart`: OTP handler now acquires a synchronous guard before the
  request, disables the button with inline progress while pending, uses `RequestPolicy.noRetry`
  service path and sanitized generic messages, never shows raw OTP/response/exception text and
  never auto-retries timeout. Leave handler acquires validation guard before validation/dialogs
  and request, snapshots the validated payload/date formatting unchanged, disables Submit with
  spinner while busy, preserves input on rejection/uncertain/pre-dispatch failure, clears only
  confirmed success and refreshes records best-effort. Uncertain outcomes show the required
  message and Check leave history action; deliberate resubmission opens a duplicate-risk dialog
  (Cancel / Check leave history / Submit anyway). Check leave history uses existing read-only
  forced `fetchLeaveRecords`, switches to Records via `_tabsKey`/`DefaultTabController`, does not
  submit or match automatically and does not permanently lock the form. `_snack()` replaces
  stale SnackBars to avoid duplicates; controllers are disposed and all awaits are `mounted`-
  guarded.
- `test/submission_controller_test.dart` (new, 10 unit tests) and
  `test/hostel_submission_test.dart` (new, 25 widget tests): synthetic fixtures/fake Dio
  transport exercising the real screen/service/controller path, including all 35 enumerated
  scenarios 01–35 (rapid consecutive taps, disabled/loading, timeout no auto-retry, rejection
  correction, ambiguous/empty/malformed/unknown responses, read-only history recovery,
  duplicate-risk dialog Cancel/Submit anyway, pre-dispatch safe retry, rebuild/navigation
  lifecycle, raw-detail privacy) plus isolated temporary Hive cache setup.

**Automated verification (baseline -> current):**
- Baseline before Phase 05B.1: `flutter test` **286 passed / 0 failed / 0 skipped**, 19 files;
  `flutter analyze` **0 errors / 25 warnings / 323 info = 348**.
- After Phase 05B.1: `flutter test` **321 passed / 0 failed / 0 skipped**, **21 files** (+35
  new tests: 10 unit + 25 widget); targeted new files **35 passed**; existing
  `http_retry_policy_test.dart` (51), `production_schedule_cache_test.dart` (7) and
  `offline_schedule_fallback_test.dart` (46) = **104 passed**; both existing goldens pass
  unchanged; `flutter analyze` **0 errors / 25 warnings / 323 info = 348** (unchanged).

**Physical-device preview verification — COMPLETE (2026-12-21):** On Xiaomi `23027RAD4I`
(Android 15/API 35, serial `ca4e432b`, 1080×2400), isolated preview package
`com.lputouch.lpu_touch_p05b1` (separate applicationId, fake in-process Dio transport, synthetic
credentials/cache/form values; no live API/OTP/submission) exercised the real screen/services.
Checks passed: foundation controller guard/dispose/classification bootstrap; six rapid OTP taps
with delayed fake response -> exactly 1 `GenerateLeaveOTP` request; OTP timeout -> uncertain
copy, restored button, no auto-retry; filled synthetic leave form + six rapid Submit taps with
delayed fake `receiveTimeout` -> exactly 1 `InsertLeaveApplication` request, uncertain copy,
preserved fields/dates; Check leave history -> only `GetLeaveRecord`, Records tab shows synthetic
Pending record, no POST; returning to Apply preserves form; Submit again -> duplicate-risk dialog
with no request; Cancel -> no request/preserved input; deliberate Submit anyway -> exactly 1
second fake POST, success message, form cleared and history refreshed; no checked
Flutter/FATAL errors. Preview package uninstalled, temporary preview files/artifacts and
`/sdcard` dumps removed, device "Install via USB" toggle restored off; real
`com.lputouch.lpu_touch` package/data was untouched. Full evidence/limitations:
`08_SUBMISSION_SAFETY.md`.

**Remaining limitations / deferred work:**
- Only hostel OTP/leave is integrated; remaining user-initiated submission screens are not
  started (05B.2–05B.4) and require explicit instruction. No global queue/repository/dedup/state
  framework exists (later phases).
- Response shapes for the two hostel endpoints are undocumented in the repository inventory;
  message-only/unknown successful-looking responses show uncertain by design. No live probing
  or invented fields.
- In-memory outcome only (no persistence across screen/app restart); no idempotency keys or
  server-side duplicate detection; no automatic retry/history matching/polling; pre-dispatch
  classification limited to known local credential/token errors.
- Synthetic debug preview only; not a live production API or release build.

**Files changed/created (Phase 05B.1):** modified `lib/screens/hostel_screen.dart`; created
`lib/core/submission/{submission_state.dart, submission_controller.dart,
submission_outcome.dart}`, `test/{submission_controller_test.dart, hostel_submission_test.dart}`,
and `docs/engineering/08_SUBMISSION_SAFETY.md`; updated `PROJECT_PROGRESS.md`,
`02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`.

**Rollback:** restore `lib/screens/hostel_screen.dart` to `HEAD` (`4435c5a`), delete
`lib/core/submission/`, both new test files and `docs/engineering/08_SUBMISSION_SAFETY.md`, and
revert the Phase 05B.1 doc sections; no dependency/schema/cache/golden/device migration needed.
(Phase 05B.1 itself is committed at `fb501b97f6b2e8314be58b3d0b5b715786ebf6c6`.)

## Phase 05B.2A — Quiz submission safety + shared foundation corrections (COMPLETE automated + physical-device preview, 2026-12-21)

**Verified starting state:** commit `fb501b97f6b2e8314be58b3d0b5b715786ebf6c6`
(`fix: add submission safety guards for hostel OTP and leave`), tracked tree clean, untracked
`LPU+Touch_23.53_APKPure.xapk`, `ai-essay.md`, `prototype/`, `test/failures/` preserved.
Starting `flutter test`: **321 passed / 0 failed / 0 skipped**, 21 files; `flutter analyze`:
**0 errors / 25 warnings / 323 info = 348**.

**Scope executed:** exclusively Phase 05B.2A — quiz submission safety in `QuizDetailScreen` plus
two narrow shared submission-foundation corrections (HTTP 408/409 uncertainty classification;
server-text sanitization on outcome/error paths) with regression tests. Did not start
05B.2B/2C/3/4 or Phase 06, did not redesign UI/navigation, did not commit or push.

**Implementation changes:**
- `lib/core/submission/submission_outcome.dart`: HTTP 408/409 from `classifySubmissionError()`
  are now `uncertain` (no documented rejection evidence), while verified 4xx rejections and
  pre-dispatch credential/token failures remain distinct. `_safeServerMessage()` and error-body
  message extraction now reject structured JSON/XML/HTML, control/multiline text, URLs, emails,
  technical exception/stack strings, sensitive labels (OTP/token/password/bearer/authorization/
  registration/student or user ids/mobile/phone/device id/payload/raw/card data), long
  digit/phone runs and opaque tokens; safe short validation messages (e.g. `"Invalid leave
  dates"`) are retained and sensitive/technical text falls back to local messages. Added
  `classifyQuizSubmissionResponse()` with strict explicit success/failure handling for the
  documented `{ReturnValue, ReturnValue2}` pair (unknown/message-only/empty/malformed ->
  uncertain; local success message only).
- `lib/services/academic_service.dart`: quick-quiz response fields are read as scalars only
  (map/list values become empty/uncertain instead of being flattened), preserving the exact
  request payload contracts and endpoint shapes for `submitQuizRatings` and `submitQuizAnswers`.
  `_quizCredentials()` resolves `LoginName`/`AccessToken`/`deviceId` before building a quiz
  request and throws the local pre-dispatch `Not logged in` error when userId/token are missing,
  so no mutation is dispatched with empty auth fields and safe retry is preserved.
- `lib/screens/quiz_screen.dart`: reuses a per-screen `SubmissionController`; synchronous
  `beginValidation()` before validation/dialogs/await with settlement on every path and a
  `finally` safety release; disposable/mounted/generation/identity guards; pending Submit/option
  controls disabled with inline spinner; immutable snapshot of quiz identity, selections and
  per-question `timeRemaining` before async work; validation errors make zero requests; timer
  logic/`TimeAllowedInSeconds` behavior preserved (decrement first unanswered, selection freezes,
  timer stopped/cancelled on completion/partial/identity change/dispose). Supports ratings-only,
  questions-only and combined: combined sends `/SaveQuickQuizResponse` first and only advances on
  verified rating success; confirmed rating rejection/uncertainty stops answer dispatch and
  preserves selections. Local stage `idle -> ratingsConfirmed -> completed` per screen attempt:
  first-stage rejection allows corrected deliberate retry; first-stage uncertainty shows
  duplicate-risk dialog (Cancel / Check quiz status via existing read-only
  `fetchPendingQuizzes` + `fetchCompletedQuizzes(forceRefresh: true)` / Submit anyway); rating
  success plus answer rejection/timeout/pre-dispatch keeps `ratingsConfirmed`, preserves and
  locks selections, never replays confirmed ratings, dispatches no unverified answers-only
  continuation, and shows explicit partial-submission limitation with status check; completed
  attempts lock Submit and block handler re-entry. Removed raw server/exception text,
  `Submitted` fallbacks and duplicate SnackBars; all user messages are sanitized/local.
- `test/submission_safety_regression_test.dart` (new, 8 unit tests) and
  `test/quiz_submission_test.dart` (new, 28 widget tests) plus 3 added foundation-regression
  tests in `test/hostel_submission_test.dart` (36–38) exercise the real production paths with
  fake Dio transport, synthetic quiz/credentials and isolated temporary Hive storage, asserting
  exact transport invocation counts/order/bodies, stage transitions, ambiguity/privacy/recovery/
  lifecycle/timer/pre-dispatch behavior, and no live endpoints.

**Automated verification (baseline -> current):**
- `flutter test`: **360 passed / 0 failed / 0 skipped**, **23 files** (+39 tests: 8 foundation
  unit + 28 quiz widget + 3 hostel widget); both existing goldens unchanged and passing.
- `flutter analyze`: **0 errors / 25 warnings / 323 info = 348** (unchanged); no new
  diagnostics suppressed; `git diff --check` clean (exit 0).

**Contract limitations / deferred work:**
- Quick-quiz result value semantics and answers-only continuation are unverified in
  `docs/OFFICIAL_API_INVENTORY.md`; no endpoints/idempotency/contracts invented. Partial failure
  is conservatively locked (status check + explicit limitation only).
- Attempt/stage state is in memory per screen instance (no disk persistence/global registry);
  popping/reopening loses local partial/uncertain context without automatic resubmission.
- No dependency, cache schema, HTTP retry engine, auth concurrency, navigation, theme or golden
  changes; remaining UI submission screens (then planned as 05B.2B–05B.4) and Phase 06 remain not
  started. (05B.2B was subsequently authorized as the eligibility/visibility phase above; 05B.2C–
  05B.4 and Phase 06 remain not started.)
- Physical-device preview verification completed on the unlocked Xiaomi `ca4e432b` with
  isolated package `com.lputouch.lpu_touch_p05b2a`, fake transport and synthetic scenarios:
  combined rapid taps **G1 S1 I1** (one Save then one Insert), ratings-only **G1 S1 I0**,
  partial Insert timeout dialog + read-only status check **L1 C1** with no mutation replay, and
  back-navigation during pending Save **G1 S1 I0** with disabled pending Submit and no
  Flutter/FATAL exceptions. Direct `adb install` remained MIUI-restricted; installation used
  the on-device Package Installer with owner-authorized confirmation. Preview package, APK/UI
  dumps and temporary source were removed; only the real `com.lputouch.lpu_touch` remains and
  production app/data was untouched. Synthetic notes: `/tmp/opencode/p05b2a_device_verified.txt`.

**Files changed/created (Phase 05B.2A):** modified
`lib/core/submission/submission_outcome.dart`, `lib/screens/quiz_screen.dart`,
`lib/services/academic_service.dart`, `test/hostel_submission_test.dart`; created
`test/submission_safety_regression_test.dart`, `test/quiz_submission_test.dart`; updated
`docs/engineering/08_SUBMISSION_SAFETY.md`, `02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`,
`PROJECT_PROGRESS.md`.

**Rollback:** Phase 05B.2A is committed at `7d3c5dd`; relative to `fb501b9`, restore
`lib/core/submission/submission_outcome.dart`, `lib/screens/quiz_screen.dart`,
`lib/services/academic_service.dart` and `test/hostel_submission_test.dart`; delete the two new
test files and revert the Phase 05B.2A doc sections. No dependency/schema/cache/golden/device
migration needed; no preview package remains installed.

**Subsequent status:** Phase 05B.2A is committed at `7d3c5dd`; Phase 05B.2B (student eligibility,
feature audit and menu visibility corrections) is complete for automated verification and
uncommitted on top of `7d3c5dd`. 05B.2C, 05B.3, 05B.4 and Phase 06 remain not started.

## Phase 05B.2B — Student eligibility, feature audit and menu visibility corrections (COMPLETE automated; physical-device verification pending, 2026-12-21)

**Verified starting state:** commit `7d3c5dd` (`fix: add quiz submission safety guards`) on top of
`fb501b9`, branch `main`, untracked `LPU+Touch_23.53_APKPure.xapk`, `ai-essay.md`, `prototype/`,
`test/failures/` preserved. Starting `flutter test`: **360 passed / 0 failed / 0 skipped**, 23
files; `flutter analyze`: **0 errors / 25 warnings / 323 info = 348**.

**Scope executed:** exclusively Phase 05B.2B — audited implemented features against official
bundle/dashboard evidence, added a centralized pure-Dart student feature eligibility policy,
hidden confirmed faculty/employee and ODL/other-role workflows from student navigation, search,
Quick Access, settings, routing and stale shortcuts, fixed conflicting normalized route aliases,
preserved persisted Quick Access safely, removed the student attendance rectification entry and
gated ODL feedback categories. Attendance rectification submission migration is explicitly
excluded (source/service preserved, hidden from students, zero rectification calls while browsing
attendance). No 05B.2C BackToBasics, 05B.3 financial, 05B.4 remaining screens or Phase 06 work was
started; no commit or push.

**Implementation changes:**
- Created `lib/utils/feature_eligibility.dart` (pure Dart, no Flutter/storage/network imports):
  `FeatureRole {student, employee, odl}`, `FeatureClassification` (core student, conditional
  student, shared, faculty/employee, other role, unverified, application local), `FeedbackTab`
  and `StudentFeatureEligibility` (`normalize`, `eligibilityOf`, `isVisible`,
  `isVisibleForStudent`, `feedbackTabEligibility`, `isFeedbackTabVisible`,
  `sanitizeQuickAccessTitles`). Default role is student; unknown titles default `unverified` and
  visible; conflicting normalized aliases throw; duplicate same-class aliases allowed.
- `lib/utils/menu_router.dart`: `_isMenuVisible` checks title/route/OutAppBrowser;
  `catalog`, `visibleMenus`, `filterQuickAccess`, `screenFor` and `open` are role-aware and filter
  hidden entries; `filterQuickAccess` matches normalized titles, preserves order/dedupes/caps at
  8 and safely ignores malformed/stale entries; hidden titles no-op in `open` (no ComingSoon
  fallback). Removed conflicting/duplicate cases: `sittingplan` now maps only to
  `SeatingPlanScreen` (not `ExamTasksScreen`) and duplicate `studentedurevolution` removed.
- `lib/screens/attendance_screen.dart`: removed rectification import and header edit-calendar
  entry; attendance data/percentages/duty leave/detail navigation/refresh preserved.
- `lib/screens/feedback_screen.dart`: ODL category fetch and UI gated by
  `isFeedbackTabVisible(FeedbackTab.odl)`; student/GL/SDC/TD/LT/reference flows preserved.
- `lib/services/quick_access_service.dart`: `init()` reads raw prefs and sanitizes in memory
  without persisting; `saveItems()`/reset persist sanitized selections; malformed prefs fall back
  to defaults.
- `lib/widgets/liquid_search_overlay.dart`: uses `MenuRouter.visibleMenus` for empty-query list
  and query results.
- Created `test/feature_eligibility_test.dart` (28 tests, scenarios 01–28) and
  `test/feature_eligibility_widget_test.dart` (9 widget tests, scenarios 29–37) using synthetic
  fixtures/fake transport; updated `test/menu_router_test.dart` and
  `test/menu_router_phase_g_test.dart` expectations for hidden student entries while preserving
  staff/ODL role checks. Details in `09_STUDENT_FEATURE_ELIGIBILITY.md`.

**Automated verification (baseline -> current):**
- `flutter test`: **397 passed / 0 failed / 0 skipped**, **25 files** (+37 tests: 28 policy/prefs
  unit + 9 widget; +2 files); both existing goldens unchanged and passing.
- `flutter analyze`: **0 errors / 23 warnings / 323 info = 346** (no new diagnostics; 2 old
  `unreachable_switch_case` warnings removed by the duplicate-alias cleanup; baseline 348);
  `git diff --check` clean (exit 0).

**Physical-device verification:** PENDING — `adb devices -l` returned no attached devices at
verification time. Production `com.lputouch.lpu_touch` and its data were not touched; no preview
package remains installed. See `09_STUDENT_FEATURE_ELIGIBILITY.md` §5 for the isolated-preview
checklist when the Xiaomi `23027RAD4I` (`ca4e432b`) is available.

**Files created/modified (Phase 05B.2B):** created `lib/utils/feature_eligibility.dart`,
`test/feature_eligibility_test.dart`, `test/feature_eligibility_widget_test.dart`,
`docs/engineering/09_STUDENT_FEATURE_ELIGIBILITY.md`; modified `lib/utils/menu_router.dart`,
`lib/screens/attendance_screen.dart`, `lib/screens/feedback_screen.dart`,
`lib/services/quick_access_service.dart`, `lib/widgets/liquid_search_overlay.dart`,
`test/menu_router_test.dart`, `test/menu_router_phase_g_test.dart`, `PROJECT_PROGRESS.md`,
`02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`, `08_SUBMISSION_SAFETY.md`.

**Rollback:** on top of `7d3c5dd`, restore the six modified `lib/`/test files, delete the three
new code/test files plus `09_STUDENT_FEATURE_ELIGIBILITY.md`, and revert the Phase 05B.2B doc
sections; preserve unrelated untracked files. No dependency/schema/cache/API/golden migration.

**Next phase (awaiting explicit instruction/review):** 05B.2C BackToBasics, 05B.3 financial, 05B.4
remaining submission screens or as explicitly assigned; do not proceed automatically. Re-check
baseline and device verification/authorization before starting.

## Phase 05B — HTTP retry safety follow-up (05B.1 + 05B.2A + 05B.2B COMPLETE; remaining NOT STARTED)


- **Status:** 05B.1 is committed at `fb501b9`; 05B.2A is committed at `7d3c5dd`; 05B.2B (student
  eligibility, feature audit and menu visibility corrections) is complete for automated
  verification, uncommitted on top of `7d3c5dd`, with physical-device verification pending. See
  `08_SUBMISSION_SAFETY.md` and `09_STUDENT_FEATURE_ELIGIBILITY.md`. Remaining 05B.2C
  (BackToBasics), 05B.3 (financial) and 05B.4 (remaining submission screens) plus Phase 06 remain
  **not started** pending explicit instruction; do not proceed automatically.
- **Remaining scope:** 05B.2B was assigned to eligibility/visibility corrections (not another
  submission migration); attendance rectification submission migration is excluded, with source
  and service preserved and hidden from student navigation. For remaining explicitly assigned
  05B.2C–05B.4 work, apply the documented per-operation submission safety migration checklist to
  the remaining user-initiated mutation/side-effecting-request screens (e.g. fee
  extension/undertaking, visitor pass, laundry/mess, RMS, BackToBasics, feedback as separately
  assigned; quiz was completed in 05B.2A). The HTTP retry loop and mutation replay protection
  from finding D are already addressed in Phase 05A; see `07_HTTP_RETRY_POLICY.md`.

## Phase 06 — Authentication concurrency (NOT STARTED)

- **Goal:** single shared refresh future; no cooldown false negatives; replay original request
  after successful refresh; notify screens via `sessionRefreshes`.
- **Known locations:** `lib/services/auth_service.dart:42-149` (`_reloginInFlight` bool,
  cooldown 15 s, immediate false for waiters, synthetic rejection `:70-78`, 401 pass-through
  `:94-105`, `login` side-effects `:326-340`); `lib/main.dart:130` (`validateSession`);
  `lib/services/api_client.dart:232-262` (error mapping); no listeners for `sessionRefreshes`.
- **Remaining issues:** E, N-02, N-03, N-16.
- **Tests:** N simultaneous 401/expired-body → 1 login, all waiters proceed; refresh failure →
  single forceLogout; no cooldown blind spot for genuinely new expiry; no nested interceptor
  recursion; `validateSession` offline/refused behaviours defined.
- **Acceptance:** deterministic single-flight refresh, queued request replay, listeners notified;
  tests green.

## Phase 07 — Credential and account isolation (NOT STARTED)

- **Goal:** no cross-account cache leaks; sensible logout/device-id policy.
- **Known locations:** `lib/services/auth_service.dart:334` (login invalidates only `profile`),
  `:361-373,438` (`profile`), `:512-576` (`bearer_token`, `student_qr`), `:237-255`
  (`lpu_deviceId`/`_deviceIdCache`), `:680-684` (`logout` deleteAll wipes device id);
  `lib/services/notification_service.dart:11-12,60-84` (global seen lists);
  `lib/services/quick_access_service.dart:10` (global prefs key); `lib/main.dart:81-83` (Linux
  auto logout).
- **Remaining issues:** F, H, G (logging), N-01, N-06, N-09.
- **Tests:** per-account key namespacing for all cached values (incl. bearer/QR/profile/seen/quick
  access), login switch isolation, logout clearing + device id contract, no credentials/PII in
  logs.
- **Acceptance:** account A's data never visible to B in same process; documented device-id
  lifecycle; logging redacted.

## Phase 08 — Request deduplication (NOT STARTED)

- **Goal:** coalesce identical in-flight requests and avoid duplicate fetches from multiple
  screens/services.
- **Known locations:** `lib/services/api_client.dart` (no in-flight map); `student_service.dart`
  per-call cache; `notification_service.dart:28-29` calls announcements/messages independently;
  `dashboard_screen.dart:110-123,148` + `timetable_screen.dart:76-79`; `auth_service.dart:337`
  background `fetchProfile`.
- **Remaining issue:** N-06 / architecture overlap (no dedup).
- **Tests:** concurrent same-key GET → 1 HTTP call; refresh/forceRefresh semantics; no dedup for
  mutations; page revisits hit cache not network.
- **Acceptance:** measurable reduction in duplicate requests (unit-level with fake adapter).

## Phase 09 — Shared schedule repository (NOT STARTED)

- **Goal:** single source of truth for timetable/makeups (and parsed weekday groups) shared by
  Dashboard and TimetableScreen.
- **Known locations:** `lib/screens/timetable_screen.dart:51-172,264` (grouping in build, selected
  day reset), `lib/screens/dashboard_screen.dart:555-660` (independent parse),
  `lib/services/student_service.dart:159-190`, `lib/utils/timetable_parser.dart`.
- **Remaining issue:** O (repeated grouping) and duplicate parsing/fetching.
- **Tests:** grouping computed once per data change; makeup placement; both screens render same
  data; empty/placeholder rows.
- **Acceptance:** no regex/grouping in `build`; shared repository consumes service/cache.

## Phase 10 — Shared application state (NOT STARTED)

- **Goal:** introduce a lightweight shared state layer (without unnecessary heavy dependencies)
  for user/session/menus/schedule/badges, respecting existing patterns.
- **Known locations:** `lib/main.dart:261-538` (`GlobalLayout` local `_activeIndex`), services'
  `ValueNotifier`s, all screens construct singletons directly; unused `provider`/`riverpod`
  declared.
- **Tests:** state updates propagate (login/logout, refresh, schedule reload), no duplicate
  service instances, widget rebuild scope.
- **Acceptance:** defined ownership for cross-screen state; screens don't duplicate shared
  fetches; existing behavior preserved.

## Phase 11 — Memory and cache optimization (NOT STARTED)

- **Goal:** bound memory/cache growth (Hive size limits/eviction, image/fonts, controller
  disposal, pagination/lazy lists).
- **Known locations:** `cache_service.dart` (no size cap, invalidation), screens holding large raw
  lists, `liquid_search_overlay.dart` (BackdropFilter), `record_list.dart`/scroll lists,
  33 controllers, repeating shimmer/splash.
- **Tests:** cache bound/eviction; no leaked controllers/timers; scroll rebuild counts.
- **Acceptance:** documented cache/memory limits with unit tests; no unbounded growth on repeated
  navigation (profile-mode RSS; baseline profile-session PSS 232.8 → 343.5 MB recorded in
  `03_PERFORMANCE_BASELINE.md`).

## Phase 12 — Persistent main shell (NOT STARTED)

- **Goal:** keep the four tab screens alive (e.g. IndexedStack/StatefulShellRoute pattern) instead
  of `pushReplacement` per switch.
- **Known locations:** `lib/main.dart:338-376` (pushReplacement root nav), `:373`; all four tab
  screens' `initState` loads; `GlobalLayout` `_activeIndex`.
- **Remaining issue:** J, N-19 (state lost on every switch).
- **Tests:** switching tabs preserves state (selected day, scroll, loaded data); no refetch;
  back behavior; logout stack clear.
- **Acceptance:** tab instances/state survive switching; navigation transitions remain smooth.

## Phase 13 — Interactive page navigation (NOT STARTED)

- **Goal:** interactive (gesture-driven) page transitions aligned with dock swipes.
- **Known locations:** `lib/main.dart:692-783` (`TabSwipeArea`), `:378-404` (`_createRoute`),
  `:360-376` (navigateTo delay), `:541-646` (LiquidHighlighter).
- **Remaining issue:** K, L, M, N.
- **Tests:** swipe distance/velocity thresholds, cancel/snap-back, no double navigation, route
  direction, edge cases (first/last tab), debounce.
- **Acceptance:** gesture physics/tests defined; no fixed artificial delay.

## Phase 14 — Navigation state preservation (NOT STARTED)

- **Goal:** restore tab/sub-page state across process recreation and tab switches; deep-linkable
  routes where useful.
- **Known locations:** `lib/main.dart` (no RouteInformationParser/restoration), all screens
  recreated, `MenuRouter.open` unnamed routes (`lib/utils/menu_router.dart:362-370`).
- **Tests:** state restoration after tab switch/background; selected sub-page route naming;
  logout resets state; back stack correctness.
- **Acceptance:** return-to-tab preserves UI state; named routes consistent.

## Phase 15 — Dock synchronization (NOT STARTED)

- **Goal:** single source of truth for tab route names/indices; dock visibility reliable on all
  routes, popups, replacements; correct active pill.
- **Known locations:** `lib/main.dart:24` (`_mainRoutes` missing `/attendance`), `:26-61`
  `_DockObserver`, `:338-358` `navigateToIndex`, `:431-520` dock, `lib/utils/menu_router.dart:362-370`.
- **Remaining issue:** I, N-11, N-17.
- **Tests:** dock hidden/shown for each route (incl. `/attendance`, popups, sub-pages, named/
  unnamed), depth consistency after replacements, active index after swipe/tap/profile async.
- **Acceptance:** no stuck/leaked hidden dock; every main tab route tracked.

## Phase 16 — Motion physics (NOT STARTED)

- **Goal:** consistent, interruptible motion with defined spring/timing curves.
- **Known locations:** `main.dart:541-646` (spring), `:378-404` (route), `:692-783` (swipe),
  `lib/widgets/animated_list_item.dart`, `shimmer_loading.dart`, `liquid_search_overlay.dart`,
  `profile_screen.dart`, `login_screen.dart`.
- **Tests:** animation controllers disposed, no leaking timers, no rebuild storms, golden frames
  only when intended.
- **Acceptance:** motion spec documented and implemented via tokens.

## Phase 17 — Design token consolidation (NOT STARTED)

- **Goal:** single source of truth for colors/spacing/radius/type/shadow/duration; remove raw
  literals and deprecated `withOpacity`.
- **Known locations:** `lib/core/theme/design_tokens.dart` (incl. `withOpacity` static fields),
  `app_theme.dart`, `app_text_styles.dart`; 582 `Colors.*` + 51 `Color(0x…)` usages across
  screens/widgets; examples in `05_DESIGN_SYSTEM_INVENTORY.md` §5.
- **Remaining issue:** Q; plus dark theme token gap (N-14).
- **Tests:** golden/visual regression after intentional changes; analyzer clean of
  deprecated_member_use; token usage lint/check.
- **Acceptance:** no raw colors/durations outside tokens where avoidable; goldens updated only
  deliberately.

## Phase 18 — Neumorphic rendering (NOT STARTED)

- **Goal:** resolve visual fidelity vs performance: decide blurred vs unblurred inset strokes,
  consistent lighting presets, fewer per-card costs.
- **Known locations:** `lib/widgets/neumorphic_surface.dart:134-325` (`lite` default, `_paintLite`,
  `_innerShadow`, grain), 34 call sites across 21 files.
- **Remaining issue:** R (unblurred strokes) + surface palette inconsistency.
- **Tests:** golden comparisons for both painters on representative surfaces; paint timing under
  profile mode.
- **Acceptance:** documented decision, visual reference match, no frame regressions.

## Phase 19 — Bevel rendering optimization (NOT STARTED)

- **Goal:** cache/reuse bevel/neumorphic layer recordings or `Picture`s; reduce shader/blur passes
  further for low-end devices.
- **Known locations:** `neumorphic_surface.dart` painters, `RepaintBoundary` 8 sites; static
  `_grainTile` pattern.
- **Tests:** golden equality after optimization; benchmark profile-mode frame durations.
- **Acceptance:** same visual output, fewer paint/raster costs measured.

## Phase 20 — Component consistency (NOT STARTED)

- **Goal:** unify cards, chips, buttons, skeletons, empty/error states across 48 screens.
- **Known locations:** `lib/widgets/record_list.dart`, `dynamic_fields.dart`,
  `error_retry_widget.dart`, `shimmer_loading.dart`, `sub_page_scaffold.dart`, `app_card.dart`,
  `timetable_class_card.dart`, all screens; README §15 widget reference.
- **Tests:** widget tests for shared components; golden previews updated intentionally.
- **Acceptance:** screen layouts use shared components; duplicate styles removed.

## Phase 21 — Widget rendering optimization (NOT STARTED)

- **Goal:** remove shrinkWrap grids/eager layouts and rebuild-time work.
- **Known locations:** `dashboard_screen.dart:188,462,654,892` (`shrinkWrap` inside
  `SingleChildScrollView`), `timetable_screen.dart:99-145,264` (grouping in build), list builders,
  `AnimatedListItem` usage.
- **Remaining issue:** O, P; static risks in `03_PERFORMANCE_BASELINE.md` §4.
- **Tests:** widget tests for layout correctness; profile-mode frame measurements before/after.
- **Acceptance:** sliver/lazy layouts where appropriate; no data transformation in build.

## Phase 22 — Adaptive motion (NOT STARTED)

- **Goal:** respect reduced motion, device performance tiers, and backgrounding.
- **Known locations:** all `AnimationController`s (33 refs/9 files), `ShimmerLoading`,
  `_PremiumSplash`, `TabSwipeArea`, route transitions; no `WidgetsBindingObserver` or
  `MediaQuery.disableAnimations` usage.
- **Remaining issue:** N-07 + no reduced-motion support.
- **Tests:** lifecycle observer pauses/resumes timers & animations; reduced-motion disables
  non-essential animations; timers cancelled on dispose.
- **Acceptance:** battery/CPU lower in background; accessibility setting honored.

## Phase 23 — Memory, battery and APK optimization (NOT STARTED)

- **Goal:** reduce release APK size, startup time, idle battery/memory.
- **Known locations:** `android/app/build.gradle.kts` (no ABI splits/filters, no shrinkResources),
  `pubspec.yaml` (7 unused deps; 8 SF Pro fonts ≈18 MB; cupertino_icons font),
  `assets/` dead fonts ≈15.8 MB, signing, `main.dart` startup await chain, `validateSession`
  blocking splash, `connectivity_plus` listener, repeating animations.
- **Remaining issue:** build/asset baseline in `03_PERFORMANCE_BASELINE.md`; signing S/T.
- **Tests:** build size report, startup trace, split APK verification, analyzer/test baseline.
- **Acceptance:** measured APK/startup/memory/battery improvements without regressions; store
  signing configured with user-supplied keystore (never commit secrets).

## Phase 24 — Production readiness (NOT STARTED)

- **Goal:** signing, release checklist, crash/log hygiene, privacy, version consistency, offline
  behaviour, store readiness.
- **Known locations:** `android/app/build.gradle.kts:42-46` (debug signing TODO),
  `AndroidManifest.xml:7` (label `lpu_touch`), `settings_screen.dart:201` (v2.0 vs 1.0.0+1),
  print logging across services, backup flags, README disclaimer.
- **Remaining issues:** S, T, G/N-01, N-15; all docs.
- **Tests:** release build install/launch/full sweep on unlocked device; no PII in logs; no
  crashes; regression matrix.
- **Acceptance:** signed release, consistent version/brand, verified device sweep, all prior
  phase tests green.

---

## Cross-phase dependency map

```
01 baseline ─┬─► 02 demo removal
             ├─► 03 refresh repair ─► 04 cache lifecycle ─► 08 dedupe
             ├─► 05 POST retry safety
             ├─► 06 auth concurrency ─► 07 credential isolation
             ├─► 09 shared schedule ─► 10 shared state ─► 12 persistent shell ─► 14 state preservation
             ├─► 13 navigation ─► 15 dock sync ─► 16 motion physics ─► 22 adaptive motion
             ├─► 17 design tokens ─► 18 neumorphic ─► 19 bevel optimization ─► 20 component consistency
             ├─► 21 widget rendering optimization ─► 23 memory/battery/APK ─► 24 production readiness
             └─► 11 memory/cache optimization
```

## Handoff protocol for next agent

1. Read `docs/engineering/00_PROJECT_BASELINE.md`, `02_ISSUE_REGISTER.md`, and this file.
2. Verify git state: `git status --porcelain`. Phase 05A is committed at
   `4435c5a99f90ffd2c0f8b4ba582fad7a27eac69a` on `main`; Phase 05B.1 is committed at
   `fb501b97f6b2e8314be58b3d0b5b715786ebf6c6`; Phase 05B.2A is committed at `7d3c5dd`
   (`fix: add quiz submission safety guards`); Phase 05B.2B changes are uncommitted in the working
   tree on top of `7d3c5dd`. Preserve unrelated untracked files (`LPU+Touch_23.53_APKPure.xapk`,
   `ai-essay.md`, `prototype/`, `test/failures/`); do not reset/clean.
3. Re-run `flutter analyze` and `flutter test` before changes and record counts (current
   baseline after Phase 05B.2B: 0 errors / 23 warnings / 323 info = 346; 397 pass across 25 files;
   goldens unchanged; 2 pre-existing unreachable-switch warnings removed). Phase
   04A/05A/05B.1 physical verification is complete (Phase 04B historical checks partial; Phase
   04C corrected pending checks completed on device); Phase 05B.2A physical-device preview
   verification is also complete on `ca4e432b` (see `08_SUBMISSION_SAFETY.md` §8 and
   `/tmp/opencode/p05b2a_device_verified.txt`). Phase 05B.2B physical-device verification is
   **pending** (no device attached at verification time; see
   `09_STUDENT_FEATURE_ELIGIBILITY.md` §5). Remaining 05B.2C, 05B.3, 05B.4 and Phase 06 have not
   started; do not begin them without explicit instruction. See `08_SUBMISSION_SAFETY.md` for the
   submission foundation and migration checklist and `09_STUDENT_FEATURE_ELIGIBILITY.md` for the
   feature visibility policy.
4. Execute only the next explicitly approved phase; keep changes minimal; add tests in the same
   phase for the matrix in `04_TEST_BASELINE.md`; update `PROJECT_PROGRESS.md` and relevant docs.
5. If device measurements are needed, ensure the Xiaomi 23027RAD4I is unlocked and awake; use a
   `--profile` build + VM-service timeline (`Animator::BeginFrame` UI / `Rasterizer::DoDraw` raster)
   as in `03_PERFORMANCE_BASELINE.md`; never report debug-mode or invented numbers.
6. Record rollback notes per phase.
