# 04 — Test Baseline

## Phase 05B.2B update — Student eligibility, feature audit and menu visibility (2026-12-21; automated verification complete, physical-device verification pending)

Source state: Phase 05B.2A is committed at `7d3c5dd` (`fix: add quiz submission safety guards`) on
top of `fb501b9`; Phase 05B.2B is committed at `9addb80` on top of `7d3c5dd`. Baseline verified at
start: **360 passed / 0 failed / 0 skipped**, **23 files**; `flutter analyze` **0 errors / 25
warnings / 323 info = 348**.

Commands after changes: `flutter test` (exit 0; all tests pass), `flutter analyze` (346 issues:
0 errors / 23 warnings / 323 info; exit 1 due pre-existing diagnostics), `git diff --check`
(exit 0). No new diagnostics; the 2 removed warnings are pre-existing
`unreachable_switch_case` hits in `lib/utils/menu_router.dart` eliminated by removing duplicate
`sittingplan` and `studentedurevolution` cases. Both existing goldens unchanged and passing.

Added **37 synthetic tests** in two new files (no dependency changes, fake Dio transport where
needed, isolated temporary Hive, no live API calls):

- `test/feature_eligibility_test.dart` — **28 tests** (01–28): pure policy classification/
  visibility (01–09), `MenuRouter.catalog`/`visibleMenus`/`filterQuickAccess`/`screenFor`/alias
  conflict/normalization/role behavior (10–22), and `QuickAccessService` persisted-pref safety
  (23–28: in-memory init filtering, malformed fallback, invalid entries, sanitized save, 8-item
  cap/hidden drop, sanitized reset).
- `test/feature_eligibility_widget_test.dart` — **9 widget tests** (29–37): `AttendanceScreen`
  view-only attendance/duty leave/refresh with no rectification entry/calls (29);
  `AttendanceDetailScreen` Present/Absent/percent/refresh with zero rectification calls (30);
  `FeedbackScreen` student/GL/SDC/TD/LT/reference preserved and ODL category UI/request absent
  (31); `DashboardScreen` hidden catalog/stale Quick Access filtering non-destructive (32);
  `LiquidSearchOverlay` hides filtered menus in suggestions/results and selects visible entries
  (33); `QuickAccessSettingsScreen` hides hidden search entries/persists sanitized toggles (34)
  and enforces 8-pinned cap without writing hidden entries (35); `MenuRouter.open` no-ops hidden
  aliases while visible unknown still opens ComingSoon (36); stale hidden shortcuts blocked with
  zero network calls and visible student routes intact (37).

Total tests **397 passed / 0 failed / 0 skipped** across **25 files** (from 360/23, +37 tests,
+2 files).

| Metric | Phase 01 | Phase 05A | Phase 05B.1 | Phase 05B.2A | Phase 05B.2B current |
|---|---|---|---|---|---|
| Total / passed | 81 / 81 | 286 / 286 | 321 / 321 | 360 / 360 | **397 / 397** |
| Failed / skipped | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 19 | 21 | 23 | **25** |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 323 = 348 | 0 / 25 / 323 = 348 | 0 / 25 / 323 = 348 | **0 / 23 / 323 = 346** (2 old unreachable-switch warnings removed, no new) |
| Goldens | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

Physical-device verification for Phase 05B.2B is **PENDING** (`adb devices -l` empty at
verification time); see `09_STUDENT_FEATURE_ELIGIBILITY.md` §5. Remaining 05B.2C/05B.3/05B.4 and
Phase 06 are not started.

---

## Phase 05B.2A update — Quiz submission safety + foundation corrections (2026-12-21; automated + physical-device verification complete)

Commands: `flutter test` (exit 0; all tests pass), `flutter analyze` (348 issues: 0 errors / 25
warnings / 323 info; unchanged from Phase 05B.1/05A), `git diff --check` (clean). Starting
baseline verified at commit `fb501b97f6b2e8314be58b3d0b5b715786ebf6c6`: **321 passed** across
**21 files**, analyzer 348, both goldens unchanged. Added **39 tests**:

- `test/submission_safety_regression_test.dart` (**8 unit tests**, group E): HTTP 408/409
  classify uncertain (not rejection); verified 400/403/404/422 rejections retained; pre-dispatch
  failures remain distinct/retryable; sensitive/structured/technical server text rejected with
  local fallback; safe validation messages retained; failure tokens not shown; quiz
  `{ReturnValue, ReturnValue2}` explicit success/rejection/unknown/message-only behavior;
  pre-dispatch outcome releases guard for deliberate retry.
- `test/quiz_submission_test.dart` (**28 widget tests**, groups A–D) using real
  `QuizDetailScreen`/`AcademicService`/`AuthService`/`ApiClient`/`CacheService` with fake Dio
  transport, synthetic quiz/credentials and isolated temporary Hive:
  - A (01–05): ten rapid Submit taps -> one Save + one Insert in order, pending button/options
    disabled and single SnackBar; direct handler re-entry blocked; validation makes zero
    requests and releases guard; immutable identity/selection/`timeRemaining` snapshot; separate
    quiz identity/widget replacement resets state and ignores stale responses.
  - B (06–12): ratings-only Save only; questions-only Insert only; combined order/counts;
    confirmed rating rejection stops answers and allows corrected retry; uncertain rating
    timeout stops answers + duplicate-risk Cancel no request; rating success then answer timeout
    retains partial stage/selections/no rating replay; answer rejection preserves selections and
    partial state.
  - C (13–23): empty, malformed, message-only, nested-malformed/unknown responses uncertain;
    HTTP 409 on ratings uncertain/stops answers; HTTP 408 on questions uncertain/no retry;
    connection loss no auto-resubmit; 401 auth recovery no replay; deliberate Submit anyway one
    new request; read-only status check no mutations and completed-list lock; sensitive server
    text never rendered.
  - D (24–28): disposal during pending safe; navigation away during pending safe/no second
    stage; rebuild while pending no duplicate; timer countdown freeze/selection/payload/stop and
    completion lock; missing credentials fail pre-dispatch with zero requests and safe retry
    without a duplicate warning.
- `test/hostel_submission_test.dart` (**+3 widget tests**, 36–38): HTTP 409/408 on leave
  submission uncertain/no retry; sensitive rejection text sanitized/local fallback.

Total tests **360 passed / 0 failed / 0 skipped** across **23 files** (+39 tests, +2 files);
analyzer unchanged; both existing goldens pass unchanged. Physical-device preview verification
completed on the unlocked Xiaomi `23027RAD4I` with isolated `com.lputouch.lpu_touch_p05b2a` and
fake transport/synthetic scenarios: combined rapid taps **G1 S1 I1**, ratings-only **G1 S1 I0**,
partial-insert timeout dialog/read-only status check with no mutation replay, and pending
navigation **G1 S1 I0** with no Flutter/FATAL exceptions; preview package/artifacts cleaned and
production app/data untouched. Full details: `08_SUBMISSION_SAFETY.md` §8.

| Metric | Phase 01 | Phase 05A | Phase 05B.1 | Phase 05B.2A current |
|---|---|---|---|---|
| Total / passed | 81 / 81 | 286 / 286 | 321 / 321 | **360 / 360** |
| Failed / skipped | 0 / 0 | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 19 | 21 | **23** |
| Unit tests | 67 | 216 | 226 | **234** (+8 foundation regression) |
| Widget tests (incl. 2 goldens) | 14 | 70 | 95 | **126** (+28 quiz, +3 hostel regression) |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 323 = 348 | 0 / 25 / 323 = 348 | **0 / 25 / 323 = 348** (unchanged) |
| Goldens | 2 unchanged | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New Phase 05B.2A coverage (39 tests)

- **Foundation corrections (8):** HTTP 408/409 ambiguity; verified 4xx rejection retention;
  pre-dispatch distinction; arbitrary sensitive/structured/technical text sanitization plus safe
  validation retention; failure token suppression; strict quiz pair success/rejection/unknown;
  guard release for deliberate pre-dispatch retry. (`test/submission_safety_regression_test.dart`)
- **Quiz guards/immutability (5):** rapid taps/locking/single SnackBar/order/payload; direct
  re-entry; validation zero-request; snapshot immutability; per-identity isolation. (`test/quiz_submission_test.dart`)
- **Quiz variants/stages (7):** ratings-only; questions-only; combined; rating rejection stops
  answers/corrected retry; rating uncertainty duplicate dialog/Cancel; rating success + answer
  timeout partial retention/no replay/limitation; answer rejection preserves selections/partial
  lock. (`test/quiz_submission_test.dart`)
- **Quiz responses/recovery/privacy (11):** empty/malformed/message-only/nested-malformed;
  HTTP 409/408; connection loss; 401 auth recovery no replay; deliberate uncertain resubmit;
  read-only status check/no mutation/completed lock; sensitive text never rendered.
  (`test/quiz_submission_test.dart`)
- **Quiz lifecycle/timer/pre-dispatch (5):** disposal pending; navigation pending; rebuild
  pending; timer selection/freeze/payload/stop; missing credentials fail pre-dispatch with zero
  requests and safe retry without duplicate warning. (`test/quiz_submission_test.dart`)
- **Hostel foundation regression (3):** HTTP 409/408 leave uncertain/no retry; sensitive
  rejection sanitized. (`test/hostel_submission_test.dart`)

---

## Phase 05B.1 update — Submission safety foundation + hostel/OTP integration (2026-12-21; automated and physical verification complete)

Commands: `flutter test` (exit 0; all tests pass) and `flutter analyze` (348 issues: 0 errors /
25 warnings / 323 info; unchanged from Phase 05A). Added two synthetic test files with **35 new
tests**: `test/submission_controller_test.dart` (10 unit tests for the reusable controller) and
`test/hostel_submission_test.dart` (25 widget tests for hostel OTP/leave/generation/recovery/
lifecycle/privacy). They use real `HostelScreen`/`CampusService`/`AuthService`/`ApiClient`/
`CacheService` code with a fake Dio transport, synthetic credentials/rows/OTP placeholders and
isolated temporary Hive storage; no dependency changes, no golden regeneration, no live API
calls, real OTPs or real leave submissions. Total tests **321 passed / 0 failed / 0 skipped**
across **21 files** (was 286 across 19); analyzer unchanged; both existing goldens pass
unchanged.

| Metric | Phase 01 | Phase 05A | Phase 05B.1 current |
|---|---|---|---|
| Total / passed | 81 / 81 | 286 / 286 | **321 / 321** |
| Failed / skipped | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 19 | **21** |
| Unit tests | 67 | 216 | **226** (+10 controller) |
| Widget tests (incl. 2 goldens) | 14 | 70 | **95** (+25 hostel) |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 323 = 348 | **0 / 25 / 323 = 348** (unchanged) |
| Goldens | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New Phase 05B.1 coverage (35 tests)

- **A. Submission foundation (01–10):** initial idle state; confirmed success transition; validation
  failure releases guard; rapid duplicate calls execute once; duplicate before first async
  completion executes once; exceptions release guard with uncertain outcome; independent
  operations do not block each other; subsequent deliberate submission after rejection; disposal
  during active operation is safe with no post-dispose notifications; rebuild/state reads do not
  reset in-flight protection. (`test/submission_controller_test.dart`)
- **B. OTP generation (11–16):** ten rapid OTP taps create exactly one request; button disabled
  with progress indicator while pending; timeout shows uncertain copy, restores button, no
  automatic retry; success restores button; deliberate subsequent OTP request allowed; raw
  payload/OTP/ReturnValue never rendered. (`test/hostel_submission_test.dart`)
- **C. Leave application submission (17–26):** double-tap Submit creates one request; direct
  handler re-entry creates one request; validation errors make zero requests; success shows
  message once, clears form/dates, preserves selected type and refreshes history; confirmed
  rejection preserves input and allows subsequent request; ambiguous timeout is uncertain; lost
  connection never auto-resubmits; empty response uncertain; malformed response uncertain;
  unknown/message-only response uncertain. (`test/hostel_submission_test.dart`)
- **D. Recovery, lifecycle and privacy (27–35):** Check leave history makes only a read-only
  record fetch; failed history lookup never resubmits; navigating away during pending submission
  is lifecycle-safe; rebuild during submission does not duplicate; uncertain resubmission warns
  of duplicate risk and Cancel preserves input; deliberate Submit anyway sends one resubmission;
  pre-dispatch failure allows safe retry without duplicate warning; Check leave history from
  duplicate dialog never resubmits; raw server/exception details are never exposed or logged.
  (`test/hostel_submission_test.dart`)

Targeted suites run separately: new host test/controller tests **35 passed**; existing
`http_retry_policy_test.dart` (51), `production_schedule_cache_test.dart` (7) and
`offline_schedule_fallback_test.dart` (46) = **104 passed**, all green. Physical-device
verification complete on Xiaomi `23027RAD4I` (Android 15/API 35) with isolated preview package
`com.lputouch.lpu_touch_p05b1`, fake transport and synthetic data (rapid taps -> 1 request,
timeout uncertain/no auto-retry, preserved form/dates, read-only history switch, duplicate-risk
dialog/Cancel/Submit anyway single deliberate request, success clear + history refresh);
preview uninstalled and real package untouched. Full details: `08_SUBMISSION_SAFETY.md`.

---

## Phase 05A update — HTTP retry policy (2026-12-21; automated and physical verification complete)

Command: `flutter test` (exit 0; all tests pass). `flutter analyze` reports **348 issues**
(0 errors / 25 warnings / 323 info; unchanged from Phase 04C, no new diagnostics). Added one
synthetic test file `test/http_retry_policy_test.dart` with **51 new tests** (groups A–E) using
the real `AuthService`/`ApiClient`/service/`CacheService` path with a fake Dio transport,
isolated temporary Hive storage and synthetic credentials/rows; no dependency changes, no golden
regeneration, no live API calls/OTP/payments/submissions or real student data.

| Metric | Phase 01 | Phase 02 | Phase 03 | Phase 04A | Phase 04B | Phase 04C | Phase 05A current |
|---|---|---|---|---|---|---|---|
| Total / passed | 81 / 81 | 104 / 104 | 132 / 132 | 177 / 177 | 205 / 205 | 235 / 235 | **286 / 286** |
| Failed / skipped | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 13 | 15 | 16 | 18 | 18 | **19** |
| Unit tests | 67 | 67 | 74 | 119 | 135 | 165 | **216** (+51 retry policy) |
| Widget tests (incl. 2 goldens) | 14 | 37 | 58 | 58 | 70 | 70 | **70** |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 323 = 348 | **0 / 25 / 323 = 348** (unchanged) |
| Goldens | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New Phase 05A coverage (51 tests)

- **A. safe-read retry policy (9):** connection error retries to success on attempt 3;
  connection/send/receive timeout retries; max 2 retries then stop; first-attempt success;
  `unknown` null-status not transient; no retry on HTTP 500/502/503/504; no retry on
  HTTP 400/403/404/409/422; default GET no-retry; `authentication`/`mutation`/`noRetry` GET
  policies never retry.
- **B. mutation safety (14):** POST no retry on connection timeout, send timeout, connection
  error, unknown null-status, HTTP 500, HTTP 401, lost response, HTTP 400/403/404/409/422; POST
  default no-retry; POST never retried even with `safeRead`; programming exception and business
  rejection no retry; mutation 401 and session-expired body trigger auth recovery without replay.
- **C. side-effecting GET / read-shaped POST (6):** actual `generateLeaveOTP`, `validateLeaveOTP`,
  `fetchContinueFeePaymentLink`, `validateBasicsTestKey`, `GetMyMessagesHistory` POST and
  `GetDEContinueFee` POST each make 1 attempt on transient failure.
- **D. permanent/special failures (11):** HTTP 401 on safeRead not retried; session-expired body
  not retried; `QuitApp` revocation forces logout without retry; certificate failure not retried;
  malformed non-JSON maps to decode without retry; programming exception and business rejection
  not retried; cancellation during backoff stops retry and returns cancelled; pre-cancelled
  request makes 0 attempts; cancelled request never becomes stale fallback; logout during backoff
  prevents retry.
- **E. existing behavior and real call-site policy (11):** Phase 03 timetable retry still makes
  3 attempts; Phase 04C stale fallback on connection failure remains separate (3 attempts) and
  HTTP 503 remains single-attempt; HTTP 401 never returns stale data; real service safe-read GET
  retries; real domain mutations (attendance rectification, quiz submission, fee consent,
  laundry save, RMS create, BackToBasics mark-read) are single-attempt.

Targeted suites run separately, all green: `http_retry_policy_test.dart` 51,
`production_schedule_cache_test.dart` 7, `offline_schedule_fallback_test.dart` 46,
`cache_lifecycle_test.dart` 45 (149 total).

Physical-device verification of Phase 05A is **complete** (2026-12-21) on the Xiaomi `23027RAD4I`
(Android 15/API 35, serial `ca4e432b`) using an isolated preview package
`com.lputouch.lpu_touch_p05a` (separate applicationId, fake Dio transport, synthetic
credentials/responses, real `ApiClient`/`AuthService`/services/`CacheService`; no live API, OTP,
payment or submission). All 11 checks passed: safe-read retry success on attempt 3; safe-read
max 3 attempts; mutation connection timeout single-attempt; mutation timeout single-attempt; OTP
generation single-attempt with matching URL; unknown/default policy single-attempt; cancellation
during backoff 1 attempt cancelled; logout during backoff 1 attempt unauthorized 401; HTTP 500
single-attempt; read-shaped POST single-attempt; mutation 401 auth recovery without replay. No
Flutter exceptions/FATAL lines in checked logcat. Preview package uninstalled and artifacts
removed; real `com.lputouch.lpu_touch` and data untouched. Evidence log:
`/tmp/opencode/phase05a_device_log.txt`.

---

## Phase 04C update — Cache correctness hardening (2026-12-21; automated and physical verification complete)

Command: `flutter test` (exit 0; all tests pass). `flutter analyze` reports **348 issues**
(0 errors / 25 warnings / 323 info; exit 1 due to those pre-existing warnings/infos, down one
info from the 349-issue baseline because an old `prefer_const_constructors` info was removed by
using `const ApiException`; no new diagnostics in changed files). Extended only
`test/offline_schedule_fallback_test.dart` with **30 new synthetic tests** (16 historical tests
preserved; 46 total in file). No dependency changes, no golden regeneration, no live API calls,
credentials or real student data; analyzed `lib/services` unchanged otherwise except the three
Phase 04C service files.

| Metric | Phase 01 | Phase 02 | Phase 03 | Phase 04A | Phase 04B | Phase 04C current |
|---|---|---|---|---|---|---|
| Total / passed | 81 / 81 | 104 / 104 | 132 / 132 | 177 / 177 | 205 / 205 | **235 / 235** |
| Failed / skipped | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 13 | 15 | 16 | 18 | **18** |
| Unit tests | 67 | 67 | 74 | 119 | 135 | **165** (+30 offline fallback) |
| Widget tests (incl. 2 goldens) | 14 | 37 | 58 | 58 | 70 | **70** |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | **0 / 25 / 323 = 348** (one old info removed, no new) |
| Goldens | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New Phase 04C coverage (30 tests)

- **Stale fallback eligibility (11):** connection error, send/receive/connection timeouts,
  HTTP 503, HTTP 500/502/504 return retained timetable; HTTP 401, HTTP 403, explicit session
  expiration, `QuitApp` revocation, logged-out state, cancelled request and unexpected
  programming exception never return retained schedule data.
- **Cache persistence failures (3):** fresh result survives serialization failure, `set()`
  exception and `set()` false return; previous valid cache remains intact and diagnostics are
  sanitized.
- **Schedule response validation (15):** arbitrary maintenance metadata, explicit failure
  envelope with empty list, malformed response (no stale fallback), invalid fresh cached shape
  (refetch), valid empty, placeholder-only, wrapped schedules/empty wrappers, verified
  single-record timetable, alternate `WeekDay` row, valid makeup schedule, 9-field makeup rows
  and supported dates, malformed mixed collection (preserves cache), invalid retained payload,
  and informational fields.
- **Account safety (1):** account mismatch/re-keying prevents stale-cache delivery.

Cache suites run separately, all green: `cache_lifecycle_test.dart` 45,
`offline_schedule_fallback_test.dart` 46, `production_schedule_cache_test.dart` 7,
`schedule_freshness_test.dart` 12, `schedule_refresh_test.dart` 21.

Physical-device verification of Phase 04C is **complete** (2026-12-21) on the Xiaomi `23027RAD4I`
(Android 15/API 35, serial `ca4e432b`) using an isolated preview package
`com.lputouch.lpu_touch_p04c` (separate applicationId, Android 15/API 35 device, fake Dio
transport, synthetic credentials/rows, controlled clocks, real Hive/services/screens). All five
checks passed: expired announcements have no fallback; retained stale timetable is served on
HTTP 500; HTTP 401 and 403 have no fallback; a fresh response survives an injected cache-write
exception and is visible in `TimetableScreen` while previous cache is preserved; successful
recovery refresh updates displayed data and fresh cache and clears the stale notice. No Flutter
exceptions/FATAL lines in logcat. The preview package and artifacts were removed; the real
package `com.lputouch.lpu_touch` and its data were untouched. This also closes the corrected
sensitive-domain device check left pending from Phase 04B.

---

## Phase 04B update — Stale-data fallback and offline schedule recovery (2026-12-21; automated verification complete, on-device preview verification partial)

Commands: `flutter analyze` and `flutter test` (both exit 0). Added two synthetic test files
(`test/offline_schedule_fallback_test.dart`, 16 production-path tests;
`test/schedule_freshness_test.dart`, 12 widget tests) with isolated temporary Hive storage,
synthetic keys/rows/IDs, a fake Dio transport and an injected deterministic clock. No dependency
changes, no golden regeneration, no live API calls/credentials/student data, and no existing test
expectation changed (two fake `AuthService` classes gained delegation methods for the new result
variants).

| Metric | Phase 01 | Phase 02 | Phase 03 | Phase 04A | Phase 04B current |
|---|---|---|---|---|---|
| Total / passed | 81 / 81 | 104 / 104 | 132 / 132 | 177 / 177 | **205 / 205** |
| Failed / skipped | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 13 | 15 | 16 | **18** |
| Unit tests | 67 | 67 | 74 | 119 | **135** (+16 offline fallback) |
| Widget tests (incl. 2 goldens) | 14 | 37 | 58 | 58 | **70** (+12 freshness UI) |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | **0 / 25 / 324** (unchanged) |
| Goldens | 2 unchanged | 2 unchanged | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New files and coverage

- `test/offline_schedule_fallback_test.dart` (16 unit/service tests): real
  `AuthService`/`StudentService`/`ApiClient`/Hive `CacheService` path.
  - Fresh cache result `isStale=false`, no request.
  - Stale timetable served on HTTP 500 at 7 h and at exact 6 h freshness boundary, with original
    `writtenAt`; cache record remains stale and age/retention not extended by serving.
  - Stale makeups served within 24 h; rejected at exact 24 h boundary.
  - Permanently expired timetable rejected at 48 h; repeated failure at retention limit rejected.
  - Forced refresh bypasses stale cache (returns null on failure, preserves stale record);
    successful normal load replaces stale cache with fresh data.
  - Shape-invalid (`['not-a-row']`) and error-only retained payloads not served.
  - Expired announcements, bearer token and QR data not served through stale fallback; fresh
    announcement cache still works; raw `AuthService` wrappers expose stale makeup rows.
- `test/schedule_freshness_test.dart` (12 widget tests): production `DashboardScreen` /
  `TimetableScreen` with fake `AuthService` returning result metadata.
  - Stale timetable cards visible with exact `ScheduleNotice.staleScheduleMessage(writtenAt)`.
  - Stale empty timetable labelled saved, not "Timetable unavailable".
  - Stale makeup-only schedule visible on both screens with stale notice.
  - Fresh schedules show no stale notice; no cache + failure shows unavailable without stale label.
  - Failed manual refresh on stale data preserves cards and shows both stale + refresh-failed
    notices.
  - Stale message includes saved timestamp and refresh hint.

### Phase 04B scenario coverage

| Requirement | Test(s) |
|---|---|
| Network failure serves retained timetable/makeup data through internal API | `offline_schedule_fallback_test.dart` stale timetable/makeup fallback tests |
| Retention boundaries enforced (timetable 48 h, makeups 24 h; no renewal) | 7 h/6 h stale, 48 h/24 h expired, repeated-failure retention tests |
| Permanently expired/invalid data never shown | expired/error-only/shape-invalid tests + widget unavailable tests |
| No fallback for sensitive/non-opted data | expired announcements/bearer/QR tests |
| UI clearly labels retained data / freshness indicator | `schedule_freshness_test.dart` dashboard/timetable groups |
| Manual refresh still bypasses cache | forced refresh bypass failure/update tests + existing Phase 03 suite |
| Phase 03 refresh behavior preserved | Existing `production_schedule_cache_test.dart` (7) + `schedule_refresh_test.dart` (21) + `schedule_states_test.dart` (23) green |

On-device preview verification of Phase 04B on Xiaomi `23027RAD4I` (preview package
`com.lputouch.lpu_touch_p04b`, since removed; real app untouched) passed: stale Dashboard with
retained classes + saved-schedule notice, stale Timetable with notice, forced refresh issuing 2
requests and updating/clearing the stale notice, and 49 h-expired schedule showing unavailable
without a stale notice. The expired-announcement device check was invalid in the preview harness
(fake transport returned HTTP 200 `[]` rather than failing), and a corrected harness reinstall
was blocked by MIUI (`INSTALL_FAILED_USER_RESTRICTED`); that requirement remains covered by the
automated expired announcements/bearer/QR tests. Phase 04A device evidence remains historical.

---

## Phase 04A update — Cache storage and lifecycle foundation (2026-12-21; automated and physical verification complete)

Commands: `flutter analyze` and `flutter test` (both exit 0). Added one synthetic unit test file
(`test/cache_lifecycle_test.dart`, 45 tests) with isolated temporary Hive storage, synthetic
keys/payloads and an injected deterministic clock. No dependency changes, no golden regeneration,
no real API calls/credentials/student data, and no changes to existing tests.

| Metric | Phase 01 historical | Phase 02 historical | Phase 03 historical | Phase 04A current |
|---|---|---|---|---|
| Total / passed | 81 / 81 | 104 / 104 | 132 / 132 | **177 / 177** |
| Failed / skipped | 0 / 0 | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 13 | 15 | **16** |
| Unit tests | 67 | 67 | 74 | **119** (+45 cache lifecycle) |
| Widget tests (incl. 2 goldens) | 14 | 37 | 58 | **58** (unchanged) |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 324 | 0 / 25 / 324 | **0 / 25 / 324** (unchanged) |
| Goldens | 2 unchanged | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New file and coverage

`test/cache_lifecycle_test.dart` (45 tests) exercises the real production `CacheService` and
`CacheRecord` against temporary Hive boxes with a controllable clock:

- Basic storage: missing entry, fresh payload round-trip, empty list, empty map, scalars, nested
  JSON, successful replacement.
- Freshness/retention: fresh before TTL, exact freshness boundary (stale), stale normal read = null
  without deleting, retained-stale retrieval, repeated reads never extend age, exact discard
  boundary = expired, permanently expired never returned, timetable 48 h, makeups 24 h,
  non-opted domains have no stale window.
- Invalidation: fresh, retained stale, `invalidateAll` (new + legacy boxes), key isolation,
  no resurrection after restart.
- Legacy compatibility: original timestamp preserved, stale legacy not made fresh, missing
  metadata (orphan payload), orphan metadata, repeated/idempotent transition, interrupted
  migration + invalidation safety.
- Corruption/failure: invalid JSON, unsupported schema, invalid timestamp ordering, malformed
  metadata types/zero TTL/future-dated write, failed serialization preserves existing data,
  one bad key isolated, no deferred-cleanup deletion of replacement.
- Security/isolation: expired bearer token and QR not returned stale, expired legacy credential
  rejected, ambiguous legacy ownership discarded (auth globals remain readable), distinct
  account-scoped keys isolated, sensitive categories cannot get extended retention.
- Persistence: fresh, stale and permanently expired entries survive close/reopen with original
  age.

All 44 listed Phase 04A scenarios are covered; scenario 44 (existing manual `forceRefresh`
behaviour) is covered unchanged by `test/production_schedule_cache_test.dart` (7 tests) and
`test/schedule_refresh_test.dart` (21 tests), both green.

Physical-device verification of Phase 04A is **complete** (2026-12-21) on the connected Xiaomi
`23027RAD4I` (Android 15 / API 35, serial `ca4e432b`). An isolated preview build with a separate
`applicationId` `com.lputouch.lpu_touch_p04a` used the real `CacheService`/Hive boxes and real
`AuthService`/`StudentService`/`ApiClient` path with a fake Dio transport, synthetic
secure-storage IDs and a persisted clock offset. All 11 requested checks passed: fresh entry
load; fresh schedule across restart; expired normal read = cache miss; retained stale retrievable
internally; permanently expired rejected; successful overwrite; failed refresh preserving valid
data; cache clearing (all three boxes empty); legacy read + lazy migration; repeated reopen;
Phase 03 manual refresh intact (forced refresh updated cache with request count 1 → 2 and no
extra normal-load request). No Flutter exceptions appeared in logcat. The preview package and
temporary copy were removed; the real package `com.lputouch.lpu_touch` and its data were
untouched. Detailed evidence is in `06_CACHE_ARCHITECTURE.md` §14.

---

## Phase 03 update — Manual refresh repair (2026-12-21; automated and physical verification complete)

Commands: `flutter analyze` and `flutter test` (both exit 0). Added two synthetic test files
with no dependency changes, no golden regeneration and no real API calls/credentials/student
data. Existing `test/schedule_states_test.dart` tests were preserved (fake `AuthService`
signatures updated for the new optional `forceRefresh` parameter).

| Metric | Phase 01 historical | Phase 02 historical | Phase 03 current |
|---|---|---|---|
| Total / passed | 81 / 81 | 104 / 104 | **132 / 132** |
| Failed / skipped | 0 / 0 | 0 / 0 | **0 / 0** |
| Test files | 12 | 13 | **15** |
| Unit tests | 67 | 67 | **74** (+7 production cache tests) |
| Widget tests (incl. 2 goldens) | 14 | 37 | **58** (+21 refresh tests) |
| Analyzer errors / warnings / info | 0 / 25 / 324 | 0 / 25 / 324 | **0 / 25 / 324** (unchanged) |
| Goldens | 2 unchanged | 2 unchanged | **2 unchanged, both pass** |

### New files and coverage

- `test/production_schedule_cache_test.dart` (7 unit tests): real
  `AuthService`/`StudentService`/`ApiClient`/Hive `CacheService` path with a fake
  `HttpClientAdapter` transport, mocked secure storage and an isolated temporary Hive directory
  (`CacheService.init(path: ...)`). Covers unexpired 6 h cache served with 0 requests, forced
  refresh bypass/update (1 request), failed refresh cache preservation (HTTP 500 = 1 attempt;
  transient connection error = existing 3-attempt retry policy), malformed response rejection
  without cache overwrite, successful `[]` replacing cache, makeup path parity, unrelated
  cache keys preserved, and manual refresh after cache TTL bypassing/updating expired data.
- `test/schedule_refresh_test.dart` (21 widget tests): production `DashboardScreen` /
  `TimetableScreen` with injected fakes and mocked `SharedPreferences`. Covers forceRefresh
  propagation, explicit retry freshness, makeup-only data preservation, failure preservation and
  contextual messaging, retry clearing notices, coalescing duplicate refreshes, stale initial
  response discard, exception recovery, dispose safety, weekday preservation, drag
  pull-to-refresh on empty states and `RefreshIndicator` lifecycle.

### Scenario coverage map (01–32)

| Scenario | Test(s) |
|---|---|
| 01/02/03/04/05/06/07/08 propagation + explicit retries | `refresh propagation` group (4 tests; 01/03/04, 02/05/06, 07, 08) |
| 09–16 production cache path | `production_schedule_cache_test.dart` (7 tests: timetable/makeup bypass, update, preserve, empty, malformed, retry, unrelated keys, expired TTL refresh) |
| 17 makeup-only preservation | 2 refresh-in-progress tests + failure test in `data preservation and messaging` |
| 18–19 failure preservation / notices | `data preservation and messaging` group |
| 20 successful empty refresh clears data | `successful empty refresh clears previously populated schedule` |
| 21 retry clears failure notice | `21 successful retry clears previous refresh failure notice` |
| 22 contextual empty + makeup unavailable | `22 empty regular schedule with failed makeup...` |
| 23/24/28 coalescing + stale discard | `23 rapid duplicate...`, `23b rapid duplicate dashboard...`, `24/28 forced refresh during initial load...` |
| 25 exception recovery | `25 refresh flags reset after exceptions...` |
| 26 dispose safety | `26 disposing screen during refresh...` |
| 27 weekday preservation | `27 selected weekday is preserved across refresh` |
| 29 short-grid drag | Existing Phase 02 test `13 short non-empty timetable grid supports pull-to-refresh` |
| 30–32 gesture/indicator | `interaction` group (4 tests) |

Physical-device verification of the Phase 03 scenarios is **complete** (2026-12-21) on the
connected Xiaomi `23027RAD4I` (Android 15/API 35, 1080×2400). An isolated
temporary preview copy with separate `applicationId` `com.lputouch.lpu_touch_preview` and label
rendered the real `DashboardScreen`/`TimetableScreen` through the real
`AuthService`/`StudentService`/`ApiClient`/Hive `CacheService`, replacing only the Dio transport
with a synthetic recording fake and using synthetic rows/secure-storage IDs and temporary cache
(no live APIs, credentials or real student data). All 22 scripted checks passed (12 Dashboard,
12 Timetable), covering forceRefresh cache bypass/update on repeated manual refreshes, failed
refresh preservation + notice and recovery clearing, explicit `Try Again` freshness after both
screens' failure states, 3 s slow refresh UI preservation/update, duplicate-swipe coalescing
(no extra request), makeup-only slow/update/failure preservation, regular+makeup failure notice,
empty+makeup-failure contextual messaging and recovery, empty-state drag refresh, weekday
preservation (`WED`), and short-grid pull-to-refresh. Logcat had no Flutter exceptions,
overflows or errors (only expected synthetic HTTP 500 fetch logs). The preview package,
temporary build copy and outside-repo screenshots/UI dumps were removed; the real package
`com.lputouch.lpu_touch` and its data were untouched. Phase 02 device verification above remains
historical record; Phase 01 baseline below is preserved unchanged.

---

## Phase 02 update — Demo removal and schedule states (2026-12-21)

Command: `flutter test` (exit 0). Added `test/schedule_states_test.dart` with **23 synthetic
widget tests** exercising production `DashboardScreen` / `TimetableScreen` with an injected fake
`AuthService`/`NotificationService` seam and mocked `SharedPreferences`. No live API calls, no
credentials, no real student data, no golden regeneration, no dependency changes.

| Metric | Phase 01 historical baseline | Phase 02 current |
|---|---|---|
| Total / passed | 81 / 81 | **104 / 104** |
| Failed / skipped | 0 / 0 | **0 / 0** |
| Test files | 12 | **13** |
| Unit tests | 67 | 67 |
| Widget tests (incl. 2 goldens) | 14 | **37** (+23 widget) |
| Analyzer errors / warnings / info | 0 / 25 / 324 | **0 / 25 / 324** (unchanged) |
| Goldens | `class_card_preview.png`, `quick_access_preview.png` | **unchanged, both pass** |

### Phase 02 regression coverage (all 17 requested scenarios)

| Scenario | Test(s) in `test/schedule_states_test.dart` |
|---|---|
| 01 Dashboard successful empty | `01 dashboard shows empty-today state` |
| 02 Timetable successful empty | `02 timetable shows empty schedule for selected day` |
| 03 Dashboard failed timetable | `03 dashboard shows timetable unavailable state` |
| 04 Timetable failed timetable | `04 timetable shows unavailable error/retry state` |
| 05 Success with real classes | `05 timetable renders real classes`, `05 dashboard renders real classes for today` |
| 06 Empty Sunday schedule | `06 empty Sunday schedule is not treated as an error` |
| 07 Actual Sunday classes | `07 actual Sunday classes remain visible` |
| 08 Actual Saturday classes | `08 actual Saturday classes remain visible` |
| 09 Makeup-only schedule | `09 makeup-only schedule renders on dashboard`, `09 makeup-only schedule renders on timetable screen` |
| 10 Regular classes + failed makeup load | `10 regular classes survive failed makeup loading` |
| 11 Failed regular + valid makeups | `11 failed regular schedule keeps valid makeups` |
| 12 Failed refresh preserves data | `12 dashboard failed refresh preserves existing data`, `12 timetable failed refresh preserves existing data` |
| 13 Empty-state pull-to-refresh | `13 empty dashboard supports pull-to-refresh`, `13 empty timetable supports pull-to-refresh`, `13 short non-empty timetable grid supports pull-to-refresh` |
| 14 Loading without fake classes | `14 dashboard loading shows skeleton only`, `14 timetable loading shows skeleton only` |
| 15 Legitimate former-demo course codes | `15 legitimate codes matching former demo fixtures render` |
| 16 Same course code, multiple lectures | `16 multiple real lectures with the same code render` |
| 17 Placeholder-only successful response | `17 placeholder-only response shows successful empty state` |

Fixtures use synthetic student/rows/makeups (`Test Student`, `SYN-001`, `CSE410`, etc.); the
existing `class_card_preview_test.dart` fixture is unchanged. Physical-device verification was
performed on 2026-12-21 on the connected Xiaomi `23027RAD4I` (Android 15/API 35) with a temporary
synthetic preview build that rendered the real screens and was removed afterwards. It covered
loading, empty, fetch-failure/retry, classes, make-up/partial, failed-refresh preservation,
empty-state pull-to-refresh, placeholder and weekend classes, with no Flutter errors/overflows
in logcat. Device testing caught that the short non-empty Timetable grid could not
pull-to-refresh; `AlwaysScrollableScrollPhysics` was added and the new gesture test above locks
it in; the fixed build was re-verified on device. Remaining gaps: forceRefresh propagation
(Phase 03), cache lifecycle (04), auth/cache/account isolation (06–07), HTTP retry safety (05),
shared repository/grouping performance (09/21). The Phase 01 baseline below is preserved as
historical record.

---

# Phase 01 Baseline (historical)

Command: `flutter test --reporter expanded` (exit 0). No test file, expectation or golden was
changed in Phase 01.

---

## 1. Results

| Metric | Value |
|---|---|
| Total tests | **81** |
| Passed | **81** |
| Failed | **0** |
| Skipped | **0** |
| Reporter duration | `00:03` (last line `00:03 +81: All tests passed!`) |
| Test files | 12 (`test/*.dart`) |
| Unit tests (`test(...)`) | 67 |
| Widget tests (`testWidgets(...)`) | 14 |
| Golden tests | 2 |
| Test code size | 1,476 lines across 12 files |

No test output was suppressed, no golden regenerated. `test/failures/` contains 8 untracked PNGs
left from an earlier failing golden run (Dec 20 23:33); masters in `test/goldens/` are newer
(23:34) and current tests pass.

---

## 2. Tests by file

| File | Tests | Type | Covers |
|---|---|---|---|
| `test/timetable_parser_test.dart` | 13 | unit | weekday resolution (`AttendanceDay`/`WeekDay`/`Day`), placeholder `Day==0`/`NA` filtering, all makeup date formats, `makeupEntryForDay`, `isSameDay` |
| `test/models_test.dart` | 13 | unit | Phase A models + `model_utils` (`asString/asDouble/asInt/asBool/asMap/asMapList/cleanRows`, attendance/announcement/message/timetable parsing) |
| `test/academic_models_test.dart` | 11 | unit | results/marks/reappear/ODL/assignment/exam/quiz models, TGPA/CGPA fallbacks |
| `test/fee_models_test.dart` | 8 | unit | fee statement/head-wise grouping/receipts/FeeExt/DEApp |
| `test/campus_models_test.dart` | 8 | unit | campus models + `rowsOf` normalisation (list, `item1`, first-list, object) |
| `test/engagement_models_test.dart` | 6 | unit | RMS, teacher on leave, minor polling, gamification, Thrive, feedback models |
| `test/menu_router_test.dart` | 5 | unit | `screenFor` title mapping + icon map |
| `test/menu_router_phase_g_test.dart` | 3 | unit | catalogue merge/dedupe, `filterQuickAccess` regression (typed-list crash), new routes |
| `test/message_body_test.dart` | 11 | **widget** | URL/date/time/room/phone linkification and emphasis, entity decoding, paragraphs/`<br>`, script/style stripping, URL normalisation, `messagePlainText` |
| `test/class_card_preview_test.dart` | 1 | **golden widget** | `TimetableClassCard` at phone width vs `test/goldens/class_card_preview.png` (fonts loaded manually) |
| `test/quick_access_preview_test.dart` | 1 | **golden widget** | Quick Access card vs `test/goldens/quick_access_preview.png` |
| `test/widget_test.dart` | 1 | **widget (smoke)** | `pumpWidget(const LpuTouchApp())` + `find.byType(LpuTouchApp)` |

Golden images: `test/goldens/class_card_preview.png` (24,370 B), `test/goldens/quick_access_preview.png`
(9,291 B).

Not covered by any test: any real screen beyond the two card previews and the app-type smoke test;
no service, repository, cache, HTTP, auth, navigation or clock behaviour is instantiated in tests.

---

## 3. Missing regression coverage (gap analysis)

The following scenarios from the project goals have **zero** automated coverage today. These are
the minimum regression set future phases should build before/with fixes (do not add or alter tests
in Phase 01):

| Required area | Current coverage | Missing regression tests (suggested target) |
|---|---|---|
| Authentication | none | login payload construction (encrypted envelope shape, AccessToken selection, ExtractedName precedence), failed login messages, PVR error paths — with a fake Dio/Adapter |
| Concurrent session expiration | none | N concurrent 401/expired-body responses → exactly one re-login request, others await and retry/refresh, no double logout; `sessionRefreshes` observers notified; 401 during in-flight refresh |
| Logout | none | logout clears Hive + secure storage, preserves/handles device id policy, resets notifiers, global layout returns to login, settings logout route |
| Cache expiration | none | `get` returns null after TTL; stale entry still retrievable via `getStale` (contract of C); `isExpired`; `invalidate`/`invalidateAll`; key scoping `u:<id>:` |
| Manual refresh (`forceRefresh`) | none | pull-to-refresh on Dashboard/Timetable/Attendance bypasses cache, propagates through all AuthService wrappers and service calls, updates UI state |
| Network failure | none | offline/timeout during launch (`validateSession`), during screen load, during refresh; stale-cache fallback; friendly error messages; retry button |
| Mutation retry | covered (Phase 05A) | POST endpoints (rectification, feedback, laundry, RMS, fee consent…) are **never** automatically retried after send (or are idempotent) — locked in by `test/http_retry_policy_test.dart` (51 tests, groups A–E) |
| Account switching | none | user A caches profile/QR/bearer/menus, logs out or logs in as B → B never reads A's keys; seen-lists isolated; device id behaviour defined |
| Timetable rendering | 1 golden card only | full `TimetableScreen` empty/loading/error/data states, day selector, makeup merge into correct weekday, grouping not recomputed per build (perf smoke optional) |
| Empty schedules | none | dashboard "No classes today" / "Timetable unavailable" states, empty timetable screen, demo flags off → no sample data (Phase 02) |
| Navigation | none | dock tap debounce, `TabSwipeArea` velocity/distance/cancel thresholds, dock visibility on `/attendance` and sub-pages, logout clears stack, profile user fetch |
| State preservation | none | returning to a tab preserves selected day/scroll/data; no duplicated network fetch; persistent shell contract (Phases 12–14) |
| Auth/session restoration | none | valid token + probe success → dashboard; rejected probe → silent relogin; no credentials → login; offline → defined behaviour |
| Notification badges | none | `NotificationService.refresh` unread computation, seen lists scoped per account, no extra network on every dashboard build |

---

## 4. Test infrastructure notes

- No mocking/fake HTTP package is present in `dev_dependencies` (`flutter_test`, `flutter_lints`
  only). Phase 03/04/05A tests use a small fake `HttpClientAdapter`/Dio transport harness with
  isolated Hive storage; no dependency was added.
- `widget_test.dart` pumps the full `LpuTouchApp`, which starts `_SplashRouter` →
  `AuthService().validateSession()`; it only checks widget presence. It is not a session/navigation
  test and can pass without any storage/network assertion.
- Golden tests manually load the four SF Pro Display OTFs from `assets/fonts/sf_pro/` (so the
  `SF-Pro/` duplicate folder is not used by tests either). Do not regenerate goldens until visual
  changes are intentional.
- Runtime of the whole suite is a few seconds; all tests are deterministic and offline.

---

## 5. Restrictions observed

- Did not edit tests, expectations, goldens, or failure outputs.
- Did not run `--update-goldens`.
- Did not make live university API calls during testing (no test performs network I/O).
