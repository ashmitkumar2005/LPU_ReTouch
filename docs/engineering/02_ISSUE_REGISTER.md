# 02 — Issue Register (verification of prior findings + static diagnostics)

Phase 01 was **read-only** on application code. Nothing in this register was fixed in Phase 01.
Severity: **S1** critical data/session risk · **S2** high user-visible defect · **S3** medium ·
**S4** low/housekeeping.

---

## Phase 05B.2B update — Student eligibility, feature audit and menu visibility corrections (2026-12-21; automated verification complete, physical-device verification pending)

Phase 05B.2B replaces the previously planned attendance-rectification submission migration with
an evidence-based student eligibility audit and visibility correction. It is committed at
`9addb80` on top of Phase 05B.2A (`7d3c5dd`, `fix: add quiz submission safety guards`) and
Phase 05B.1 (`fb501b9`).

- **Centralized policy:** new pure-Dart `lib/utils/feature_eligibility.dart` (no Flutter/storage/
  network imports) classifies core student, conditional student, shared, faculty/employee, other
  role (ODL), unverified and application-local workflows plus feedback tabs. Default role is
  student (no verified stored role flag exists, so none is fabricated and no eligibility network
  call/startup call was added); unknown titles default `unverified` and visible; conflicting
  normalized aliases throw. Full evidence matrix is in `09_STUDENT_FEATURE_ELIGIBILITY.md`.
- **Hidden student workflows:** confirmed faculty/employee workflows — Attendance Rectification
  (`1399/3670*.js` staff data), Exam Tasks (`2407*.js` exam-duty workflow, no explicit role check
  documented), Phone Directory (`call-directory` in `3577*.js` staff tabs) — and ODL/other-role
  workflows — Continue Fee/DEApp (`6549*.js`, ODL dashboard `1025/3786*.js`; includes
  `student-fee-payment` local alias previously mapped to ODL `ContinueFeeScreen` while official
  regular `student-fee-payment` module is unimplemented), ODL feedback/categories, ODL dashboard
  routes — are filtered from student dashboard/catalog, search overlay, Quick Access
  selection/settings/routing and stale shortcuts. Unverified Inventory (`6489*.js` report, no
  role gate) and Appointments (`4435*.js`, no role gate) remain visible to avoid destructive
  hiding.
- **Attendance rectification migration excluded:** `AttendanceRectificationScreen` and its
  service code are preserved; student `AttendanceScreen` no longer imports/renders the
  edit-calendar rectification entry or makes rectification calls while viewing/refreshing
  attendance, percentages, duty leave or details. Aliases `attendancerectification`,
  `rectification`, `attendance-rectification`, etc. are blocked from student routing/search/
  Quick Access.
- **Feedback:** student/GL/SDC/TD/LT/reference tabs remain visible (conditional student flows);
  ODL category fetch/UI is gated off for regular students so no `SelectfeedbackCategory` call is
  made (`lib/screens/feedback_screen.dart`).
- **Quick Access safety:** `QuickAccessService.init()` reads raw prefs and sanitizes hidden/
  duplicate/oversized/malformed entries in memory without persisting; `saveItems()`/reset persist
  sanitized selections; `MenuRouter.filterQuickAccess` matches normalized titles, preserves
  requested order, dedupes, caps at 8 and safely ignores stale/unknown entries.
- **Alias conflict fixes:** removed duplicate `studentedurevolution` and conflicting
  `sittingplan` (`ExamTasksScreen`) cases; `sittingplan` now maps only to `SeatingPlanScreen`.
- **Tests (+37):** new `test/feature_eligibility_test.dart` (28 policy/routing/Quick Access/
  persisted-prefs tests, 01–28) and `test/feature_eligibility_widget_test.dart` (9 widget tests,
  29–37: attendance screen/detail without rectification entry or calls, feedback ODL absence/no
  request, dashboard hide/non-destructive prefs, search overlay filtering, Quick Access settings
  filter/persist/8-cap, router hidden no-ops and visible student route regression). Existing
  router tests updated for hidden student entries while preserving employee/ODL role checks.
  All fixtures synthetic/fake transport with isolated temporary Hive.

Verification: `flutter test` **397 passed / 0 failed / 0 skipped**, **25 files** (baseline 360/23);
`flutter analyze` **0 errors / 23 warnings / 323 info = 346** (no new diagnostics; 2 pre-existing
`unreachable_switch_case` warnings removed by the duplicate-alias cleanup; baseline 348 =
0/25/323); `git diff --check` clean; both goldens unchanged and passing. Physical-device
verification **PENDING** — `adb devices -l` returned no attached device at verification time;
production `com.lputouch.lpu_touch` and data untouched; no preview package remains installed.
Remaining 05B.2C (BackToBasics), 05B.3 (financial), 05B.4 (remaining submission screens) and
Phase 06 are **not started**. Details/rollback: `09_STUDENT_FEATURE_ELIGIBILITY.md`.

---

## Phase 05B.2A update — Quiz submission safety + shared foundation corrections (2026-12-21; implementation/automated/physical-device verification complete)

Phase 05B.2A is built on committed Phase 05B.1 (`fb501b97f6b2e8314be58b3d0b5b715786ebf6c6`) and is now committed at `7d3c5dd` (`fix: add quiz submission safety guards`).
It addresses the UI double-tap / unsafe-submission follow-up to finding **D** for
`QuizDetailScreen` ratings/feedback and answers submission, and applies two narrow shared
foundation corrections confirmed during review:

1. **HTTP 408/409 ambiguity:** without documented endpoint evidence proving rejection,
   `classifySubmissionError()` now classifies HTTP 408/409 as `uncertain` rather than
   `confirmedRejection`. Verified 4xx rejections and pre-dispatch failures remain distinct;
   5xx/timeout/connection/unknown/cancellation remain uncertain with no auto-retry.
2. **Server-text sanitization:** `_safeServerMessage()`/error-body message extraction now reject
   JSON/XML/HTML/structured text, control/multiline text, URLs, emails, technical
   exception/stack tokens, sensitive labels (OTP/token/password/bearer/registration/student/user
   ids/mobile/phone/device id/payload/raw/card data), long digit/phone runs and opaque tokens,
   falling back to local controlled messages while retaining safe short validation text (e.g.
   `"Invalid leave dates"`). Hostel regression behavior is preserved.

Quiz integration reuses a per-screen `SubmissionController` with synchronous validation guard
before validation/dialogs/await, disabled pending controls/options, immutable identity/selection/
`timeRemaining` snapshot, and exact payload contracts unchanged (`AcademicService` now resolves
the existing credentials before building a quiz request and fails pre-dispatch with zero requests
when they are missing). Ratings-only, questions-only and
combined flows are supported; combined sends ratings first and only dispatches answers after
verified rating success. Confirmed rating rejection or uncertainty stops answer dispatch and
preserves selections; first-stage uncertainty requires the **"Previous submission unconfirmed"**
dialog (Cancel / Check quiz status via existing read-only `fetchPendingQuizzes` +
`fetchCompletedQuizzes(forceRefresh: true)` / Submit anyway) before deliberate resubmission.
Rating success followed by answer rejection/timeout/pre-dispatch keeps local stage
`ratingsConfirmed`, preserves selections, disables mutations, never replays confirmed ratings
and shows an explicit partial-submission limitation with read-only status check (no unverified
answers-only continuation). Confirmed completion locks Submit and prevents handler re-entry;
empties/malformed/message-only/unknown responses (HTTP 200 alone included) are never success;
raw server text/technical exceptions/old empty-`Submitted` fallbacks are removed; sanitized local
messages and non-duplicating SnackBars are used. Timer behavior/contract is preserved and timer
is stopped/cancelled on completion/partial/dispose; quiz identity replacement resets attempt
state and ignores stale responses. No new endpoints, idempotency keys, dependencies, global
registry, polling, storage or auto-retry were added.

Contract limitation: the API inventory documents only the quick-quiz `{ReturnValue,
ReturnValue2}` result wrappers without verified value/continuation semantics, so quiz
classification accepts only explicit success/failure markers and treats unknown/message-only
responses as uncertain; partial answers continuation remains conservatively locked. Stage state is
in-memory per screen instance (no disk persistence), so popping/reopening a screen loses local
partial/uncertain context without auto-resubmitting. Details/tests/rollback are in
`08_SUBMISSION_SAFETY.md`.

Verification: **+39 tests** (`test/submission_safety_regression_test.dart` 8 unit tests;
`test/quiz_submission_test.dart` 28 widget tests using real `QuizDetailScreen`/`AcademicService`/
`AuthService`/`ApiClient`/`CacheService` with fake Dio transport + synthetic data; +3 hostel
foundation-regression widget tests in `test/hostel_submission_test.dart`). Full suite **360
passed / 0 failed / 0 skipped**, **23 files** (from 321/21); analyzer unchanged at **0 errors /
25 warnings / 323 info = 348**; `git diff --check` clean; goldens unchanged and passing.
Physical-device preview verification completed on the unlocked Xiaomi `ca4e432b` with isolated
package `com.lputouch.lpu_touch_p05b2a`, fake transport and synthetic scenarios: combined rapid
taps **G1 S1 I1** in Save→Insert order, ratings-only **G1 S1 I0**, partial answer-timeout
dialog + read-only status check (`L1 C1`) without mutation replay, and back-navigation during
pending Save **G1 S1 I0** with no Flutter/FATAL exceptions. The preview package, APK/UI dumps
and temporary source were removed; only the real `com.lputouch.lpu_touch` remains, with
production app/data untouched. Details are in `08_SUBMISSION_SAFETY.md` §8; synthetic
verification notes are outside the repository at `/tmp/opencode/p05b2a_device_verified.txt`.

---

## Phase 05B.1 update — Submission safety foundation + hostel/OTP integration (2026-12-21, implementation/automated/physical verification complete)

Phase 05B.1 addresses the UI double-tap / unsafe-submission follow-up to finding **D** for
`HostelScreen` OTP generation and leave application submission only. It adds the reusable
per-operation `lib/core/submission/` foundation (`SubmissionController`, `SubmissionStatus`,
`SubmissionOutcome`, response/error classifiers) with synchronous handler-level guards, no
global queue, independent operations, disposal safety and no new dependencies/state frameworks.
The hostel screen now guards OTP and leave handlers before the first async step, disables the
action controls while pending, snapshots the validated leave payload unchanged, and no longer
places raw exceptions, raw OTPs/payloads or `response?.toString() ?? 'Submitted'` fallbacks in
the UI. Confirmed success requires an explicit success marker; explicit rejection preserves
input and allows correction; timeout/connection loss/5xx/empty/malformed/message-only/unknown
responses are classified uncertain and never auto-retried. Uncertain leave resubmission requires
a duplicate-risk confirmation; Cancel and Check leave history never submit, and Check leave
history is a fresh read-only existing-history retrieval that switches to Records. Pre-dispatch
local credential/token failures remain safely retryable. OTP generation remains
`RequestPolicy.noRetry` (1 attempt), and leave POST remains a single-attempt mutation.

Response-shape limitation: `docs/OFFICIAL_API_INVENTORY.md` documents the leave request body and
lists `GenerateLeaveOTP`, but does not document verified response shapes for either endpoint.
No fields or responses were invented; message-only/unknown shapes are therefore conservatively
classified uncertain. The classification matrix, state transitions, limitations, rollback and
migration checklist for 05B.2–05B.4 are in `08_SUBMISSION_SAFETY.md`.

Verification: **35 new tests** (`test/submission_controller_test.dart` 10 unit tests,
`test/hostel_submission_test.dart` 25 widget tests using the real screen/services with a fake
Dio transport, synthetic fixtures and isolated temporary Hive); full suite **321 passed / 0
failed / 0 skipped**, **21 files** (baseline 286/19); targeted existing retry/cache suites **104
passed**; analyzer unchanged at **0 errors / 25 warnings / 323 info = 348**; both goldens
unchanged. Physical-device preview verification **complete** on Xiaomi `23027RAD4I` (Android
15/API 35, serial `ca4e432b`) with isolated package `com.lputouch.lpu_touch_p05b1`, fake
transport and synthetic data: rapid OTP/leave taps each produced one request; OTP/leave timeout
showed the uncertain copy with no auto-retry; form/dates preserved; Check leave history made
only a read-only record fetch and switched tabs; uncertain resubmission dialog warned of
duplicates, Cancel preserved input and made no request, Submit anyway sent one deliberate request
and success cleared the form; preview package uninstalled, artifacts removed and real
`com.lputouch.lpu_touch` untouched. Remaining UI submission screens (fee, visitor,
laundry/mess, RMS, BackToBasics, feedback, etc.; quiz was addressed in Phase 05B.2A) are **not
started** and remain for explicitly authorized 05B.2C–05B.4 work; do not begin them automatically.
(Phase 05B.2B was authorized for student eligibility/visibility corrections instead; attendance
rectification submission migration is excluded and its source/service are preserved while hidden
from student navigation — see the Phase 05B.2B update above and
`09_STUDENT_FEATURE_ELIGIBILITY.md`.)

---

## Phase 05A update — HTTP retry safety (2026-12-21, implementation/automated/physical verification complete)

Finding **D (S1) is resolved**. `ApiClient` now uses an explicit `RequestPolicy`
(`safeRead`, `authentication`, `mutation`, `noRetry`) passed into `_execute()`. Only verified
side-effect-free `safeRead` GETs may retry genuine transient status-null connection/timeout
transport failures; POSTs are never replayed (even if a caller passes `safeRead`), unknown/default
operations never retry, and HTTP 400/401/403/404/409/422/500/502/503/504, session
expiry/revocation, cancellation, certificate failure, malformed/JSON decode, business rejection,
programming exceptions and cache persistence failures never retry. `DioExceptionType.unknown`
with null status is not treated as transient. Max safe-read attempts remain **3** (1 initial + 2
retries, 400 ms/800 ms backoff); mutation/auth/side-effect/unknown attempts are **1**.

All 165 service API call sites were audited and classified: **134 safeRead GET**, **25 mutation
POST**, **4 side-effecting noRetry GET** (`GenerateLeaveOTP`, `ValidateLeaveOTP`,
`GetDEPaymentLink`, `ValidateTestKey`) and **2 read-shaped noRetry POST**
(`GetMyMessagesHistory`, `GetDEContinueFee`). `CampusService.generateLeaveOTP()` is protected and
single-attempt. Phase 04C stale fallback remains a separate decision (connection/timeout retry
exhaustion and non-retried HTTP 5xx can still serve eligible stale schedule data; auth/
cancellation/decode failures never do).

`AuthService` interceptors were reviewed: `onResponse` rejects the original request with a
synthetic `badResponse` after silent re-login and `onError` passes the original 401 through after
recovery — neither replays the failed request. Phase 05A added explanatory comments; the existing
process-wide `_reloginInFlight` bypass and 15 s cooldown remain documented Phase 06 work. Optional
`CancelToken` support and stored-session checks before/after backoff prevent retry after
cancellation or logout/session invalidation.

Verification: **51 new tests** in `test/http_retry_policy_test.dart` (groups A–E); targeted
retry/cache suites **149 passed**; full suite **286 passed / 0 failed / 0 skipped**, 19 files
(was 235/18); analyzer **0 errors / 25 warnings / 323 info = 348** (unchanged); goldens unchanged.
Physical-device verification **complete** on Xiaomi `23027RAD4I` (Android 15/API 35, serial
`ca4e432b`) with isolated preview package `com.lputouch.lpu_touch_p05a` (fake transport,
synthetic credentials/responses, no live OTP/payment/submission): all 11 checks passed, no
Flutter exceptions in checked logcat; preview uninstalled and artifacts removed, real
`com.lputouch.lpu_touch` untouched. Evidence log: `/tmp/opencode/phase05a_device_log.txt`.
Detailed policy, matrix, inventory, limitations and rollback are in `07_HTTP_RETRY_POLICY.md` and
`PROJECT_PROGRESS.md`.

Remaining limits: Phase 06 single-flight auth concurrency/replay; Phase 05B UI double-tap
prevention; no idempotency keys/queues/repositories; HTTP 5xx and `unknown`/certificate failures
not retried; classification based on documented API inventory/call-site semantics rather than
live production probing.

---

## Phase 04C update — Cache correctness hardening (2026-12-21, implementation/automated/physical verification complete)

Targeted repair after independent review of Phase 04A/04B; no new cache format, retention
duration, dependency, visual change, golden, HTTP retry redesign or later-phase work.

**Confirmed and fixed defects:**
- `StudentService._cachedListWithMeta` previously caught network, validation, programming and
  cache-write failures together and could serve stale data after any of them. It now separates
  network fetch/parse from cache persistence, classifies failures via `ApiException.failureKind`
  (`unknown`, `timeout`, `connection`, `cancelled`, `http`, `unauthorized`, `decode` in
  `api_client.dart`), and falls back only for approved transient availability failures
  (status `500/502/503/504`, or status-null `timeout`/`connection`). HTTP 401/403, session
  expiry/revocation (`QuitApp`), logged-out state, cancellations, programming errors, decode/
  validation failures and cache-persistence errors never trigger stale fallback.
- Fallback re-verifies `_sameCacheAccount(key, name)` (cache key still matches the current
  account via `ApiClient.cacheKey`) after the failed fetch; account mismatch rejects fallback.
- Cache persistence is best-effort after a valid fresh parse: if serialization fails, `set()`
  throws or returns `false`, the fresh result is still returned (`isStale=false`,
  `writtenAt=null`), the previous cache record is left intact where storage permits, and no
  stale substitution or extra network attempt occurs. Diagnostics log only the logical cache
  name and error runtime type (`[CACHE] Failed to persist "timetable" (StateError)`).
- Schedule response validation is now resource-specific for `timetable`/`makeups` and applies
  to fresh network data, fresh cached payloads and retained stale payloads. It rejects
  arbitrary metadata/error envelopes and failure flags, unsupported/ambiguous wrappers,
  scalar/non-map collections, non-schedule maps, invalid mixed entries, error-only collections
  and malformed single records; it preserves `[]`, recognised wrapped empties, verified rows
  (including `AttendanceDay: NA` placeholders and 9-field makeups/dates), `WeekDay` variants,
  verified single-record maps, placeholder-only schedules, informational fields and mixed
  collections only when valid rows remain after dropping error rows.
- `CacheService` gained a test-only `@visibleForTesting debugWriteFault` seam
  (`CacheWriteFault.serialization/writeException/returnFalse`) used with isolated Hive; no
  production storage behavior changed.
- Corrected the pending Phase 04B expired-announcement device check using an isolated synthetic
  preview APK (`com.lputouch.lpu_touch_p04c`, fake transport, controlled clocks) on the Xiaomi
  `23027RAD4I` (Android 15/API 35, serial `ca4e432b`): all five required device checks passed
  (expired announcements rejected, retained stale timetable served on 500, 401/403 rejected,
  fresh response survived injected cache-write failure and displayed in `TimetableScreen`,
  recovery refresh updated data and cleared stale notice). Preview package/artifacts removed;
  `com.lputouch.lpu_touch` untouched.

Verification: **30 new tests** in `test/offline_schedule_fallback_test.dart` (46 total in file)
covering eligibility, cache persistence failures, schedule validation and account safety;
full suite **235 passed / 0 failed / 0 skipped**, 18 files; analyzer **0 errors / 25 warnings /
323 info = 348** (one old info removed by `const ApiException`, no new diagnostics); goldens
unchanged. Cache suites separately green: `cache_lifecycle_test.dart` 45,
`offline_schedule_fallback_test.dart` 46, `production_schedule_cache_test.dart` 7,
`schedule_freshness_test.dart` 12, `schedule_refresh_test.dart` 21. Detailed rules, matrix and
rollback are in `06_CACHE_ARCHITECTURE.md` §18 and `PROJECT_PROGRESS.md`.

Remaining limits: full session-generation concurrency/refresh replay is Phase 06; account-scoped
auth globals (`profile`, `bearer_token`, `student_qr`) and legacy auth-key scoping are Phase 07;
global request deduplication is Phase 08; shared repository is Phase 09; bounded cache eviction
is Phase 11; broad legacy `AuthService` wrapper `print`/`return null` behavior (N-12/G) remains
otherwise unchanged.

---

## Phase 03 update — Manual refresh repair (2026-12-21, implementation/automated/physical verification complete)

Finding **B is resolved**. `AuthService.fetchTimetable` and `AuthService.fetchMakeupAdjustments`
now accept `bool forceRefresh = false` and forward it to `StudentService.fetchTimetableRows` /
`fetchMakeups`. Both Dashboard and Timetable pass `forceRefresh` for manual refresh and explicit
Try Again actions, while initial loads remain cache-first. `StudentService._cachedList` validates
and parses fresh responses before writing cache, and `_validatedRows` rejects non-collection,
empty-map and malformed non-map-row payloads (and error-only rows still throw) so malformed
responses cannot overwrite valid cache or become successful empty lists.

The blocking `TimetableScreen` refresh preflight `validateSession()` was removed: every API call
already goes through `AuthService._dio`'s session-expiry/401 interceptor, so the extra
`_probeDio` network probe was redundant (startup `validateSession()` in `main.dart` remains).
`CacheService.init` gained an optional `path` seam for isolated temporary Hive storage in tests.
Overlapping refresh requests are coalesced per screen via `_refreshInFlight`, and a request
generation guard stops delayed older responses overwriting newer successful data (including a
delayed initial load after a forced refresh). Phase 02 follow-ups fixed makeup-only schedule
preservation using date-aware visible content, contextual empty states (regular empty + makeup
unavailable no longer claims a clear day), and forced-fresh explicit retry behavior.

Verification (`test/production_schedule_cache_test.dart`) exercises the real
AuthService/StudentService/ApiClient/Hive cache path with a fake Dio adapter and isolated
temporary storage: unexpired cache is served with 0 requests; forced refresh makes 1 request and
replaces data/cache; failed HTTP 500 makes 1 attempt and preserves valid cache; transient
connection errors follow the existing 3-attempt retry policy and preserve cache; malformed
responses preserve cache; successful `[]` replaces cached classes; unrelated cache keys remain.
Remaining cache lifecycle issues (C, N-05, N-08, stale-on-error fallback) are intentionally left
for Phase 04; cross-screen global cache ordering/dedup remains Phase 08/09. Full test results:
132 passed / 0 failed / 0 skipped, 15 files; analyzer unchanged at 0 errors / 25 warnings /
324 info. Physical-device verification of Phase 03 scenarios is **complete** (2026-12-21): an
isolated synthetic preview build (`com.lputouch.lpu_touch_preview`, real screens/services/cache
with fake transport) ran all 22 scripted checks on the Xiaomi `23027RAD4I` (Android 15/API 35),
covering refresh cache bypass/update, failed-refresh preservation and notice clearing, explicit
retry freshness, slow refresh and duplicate-swipe coalescing, makeup-only preservation,
contextual empty states, empty-state drag refresh, weekday preservation and short-grid
pull-to-refresh; all passed with no Flutter exceptions in logcat. The preview was removed
afterwards and the real package `com.lputouch.lpu_touch` remained untouched.

---

## Phase 04B update — Stale-data fallback and offline schedule recovery (2026-12-21, implementation/automated verification complete; on-device preview verification partial)

Finding **N-05 is resolved**. `StudentService._cachedListWithMeta` now attempts a retained
stale-cache fallback only after a failed normal (non-forced) fetch: it reads the existing cache
record, accepts only `CacheState.stale`, decodes cached rows strictly, validates/parses them with
the same timetable/makeup parser, and returns `CacheFetchResult<T>` with `isStale=true` and the
original `writtenAt`. Expired, invalid, missing, malformed and error-only cached data is never
served. Manual/forced refreshes bypass both fresh and stale cache reads; failed forced refreshes
still return `null` and preserve current screen/cache data (Phase 03 behaviour intact).
`AuthService` added result-returning wrappers for timetable and makeups while preserving existing
List-returning signatures. Dashboard/Timetable display a clearly labelled
`ScheduleNotice.staleScheduleMessage(...)` ("You're offline. Showing saved schedule from
dd/mm HH:mm. Pull down to refresh.") whenever retained schedule data is shown. Only timetable
(48 h retention) and makeups (24 h) can reach the stale state; announcements, attendance,
messages, credentials, QR and sensitive categories have no stale window. Profile policy decided:
no extended retention for personal profile data; its stale branch remains inert; global auth keys
remain Phase 07.

Verification: 16 production-path offline fallback tests
(`test/offline_schedule_fallback_test.dart`) and 12 freshness/UI widget tests
(`test/schedule_freshness_test.dart`); existing tests preserved; **205 passed / 0 failed / 0
skipped**, 18 files; analyzer unchanged at **0 errors / 25 warnings / 324 info**. On-device
preview verification passed stale Dashboard/Timetable rendering, forced-refresh update and
permanently-expired rejection on the Xiaomi device; the sensitive-domain device check was
invalid in the preview harness (fake transport returned an empty 200) and is covered by the
automated tests only. Preview package removed; real app data untouched.

---

## Phase 04A update — Cache storage and lifecycle foundation (2026-12-21, implementation/automated/physical verification complete)

Finding **C is resolved**. `CacheService.get()` no longer deletes an expired entry; it returns null
while the record stays retained until its retention deadline. `getStale()` can now retrieve stale
schedule data inside its permitted window (timetable 48 h, makeups 24 h), never permanently expired
or malformed data. Finding **N-08 is partially resolved**: payload and lifecycle metadata are now a
single versioned record (`lpu_cache_records`, one Hive `put`), legacy entries are read in place and
removed on rewrite/invalidate, and a failed serialization/null payload leaves the previous valid
entry intact. There is still no size cap/LRU (Phase 11) and no application-level crash transaction
beyond Hive's own durability. Finding **N-05 remains open** and is scheduled for Phase 04B: no
user-visible stale-on-error fallback was enabled; `StudentService._cachedList` still calls only
`get()`. Finding **H is partially mitigated** for legacy entries: account-scoped `u:<id>:<name>`
keys are trusted, ambiguous legacy keys are discarded, and the auth globals (`profile`,
`bearer_token`, `student_qr`) are the only trusted global legacy keys; those globals remain
unscoped until Phase 07.

New cache semantics: `missing`/`fresh`/`stale`/`expired`/`invalid` states; exact boundaries
(`now == freshUntil` → stale, `now == discardAfter` → expired); `get()` returns only fresh payloads;
`getStale()` returns retained data only; `isExpired()` is true for missing/invalid/stale/expired;
invalid JSON, unsupported schema, missing/wrong metadata, invalid ordering, non-positive TTL and
timestamps more than 5 minutes in the future are never served; `invalidate()`/`invalidateAll()`
remove both new and legacy formats. Sensitive names (bearer token, QR, fee/payment, admit card/exam
attendance, `fee_statement_*`) can never receive an extended retention window. Full design and
evidence: `06_CACHE_ARCHITECTURE.md`.

Verification: 45 new isolated lifecycle tests in `test/cache_lifecycle_test.dart` (temporary Hive,
synthetic keys, injected clock), existing Phase 03 tests unchanged, **177 passed / 0 failed / 0
skipped**, 16 files; analyzer unchanged at **0 errors / 25 warnings / 324 info**. Physical-device
verification **complete** (2026-12-21) on the Xiaomi `23027RAD4I` (Android 15/API 35) with an
isolated preview package `com.lputouch.lpu_touch_p04a` using real cache/service code and a fake
transport: all 11 requested cache checks passed (fresh load/restart, expired miss, retained stale,
permanent expiry, overwrite, failed-refresh preservation, clearing, legacy read/migration, repeated
reopening, Phase 03 forced refresh), no Flutter exceptions in logcat, preview removed and the real
package untouched.

---

## Phase 02 update — Demo removal and schedule states (2026-12-21)

Finding **A is resolved**. Phase 01 evidence in §1 is historical; current source no longer contains
`kShowDemoClasses`, `kShowDemoClassCards`, `_demoClasses` or the demo-only `_statusFrom` helper in
`lib/`. Both screens now distinguish loading, success-with-classes, successful empty, fetch
failure, partial availability (makeup failure / regular failure with makeups) and refresh failure
with preserved data. Related issues found and fixed in Phase 02: timetable empty state was not
vertically scrollable for pull-to-refresh; `ErrorRetryWidget`'s 160 px button row could overflow
with wide font metrics; `StudentService` silently converted null/non-collection or error-only
timetable/makeup payloads into successful empty lists (now guarded; `[]` and placeholder-only
responses remain successful empties). Physical-device verification on 2026-12-21 (Xiaomi
`23027RAD4I`, Android 15/API 35) additionally caught that a short non-empty Timetable grid could
not overscroll, so pull-to-refresh never fired when cards fit on screen; fixed with
`AlwaysScrollableScrollPhysics` and locked in by a widget drag test, then re-verified on device.
The temporary preview build used synthetic data and a separate application id, and was removed
after verification. Remaining limitations: wrappers still log/return `null` on failure (N-12/G),
`forceRefresh` propagation is Phase 03 (B), and cached legacy payloads rely on parser tolerance
until TTL expiry.

## 1. Verification of the 20 audit findings (A–T)

| ID | Finding | Classification | Evidence (current source) | Severity |
|---|---|---|---|---|
| A | Production demo timetable flags | **Resolved (Phase 02)** | Phase 01 historical evidence: `timetable_screen.dart:41` `kShowDemoClasses = true` used at `:298`; `dashboard_screen.dart:502` `kShowDemoClassCards = true` used at `:626`. Phase 02 removed both flags, `_demoClasses` lists, demo counts/keys/branches and demo injection; grep under `lib/` finds no demo symbols. | S2 (resolved) |
| B | `forceRefresh` propagation through Dashboard, TimetableScreen, AuthService, StudentService | **Resolved (Phase 03)** | Phase 01/02 historical evidence: `StudentService.fetchTimetableRows/fetchMakeups` accepted `forceRefresh`, but `AuthService.fetchTimetable`/`fetchMakeupAdjustments` exposed no parameter and screens called them plainly. Phase 03 added `forceRefresh` to both AuthService wrappers and forwards it from Dashboard/Timetable manual refreshes and explicit retries; production-path tests verify cache bypass, cache update, failure preservation and empty replacement with a fake transport. | S2 (resolved) |
| C | Cache expiration deletes stale entries before `getStale()` can read them | **Resolved (Phase 04A)** | Phase 01/03 historical evidence: `cache_service.dart:72-76` deleted data + ts + ttl on an expired `get()`, so `getStale()` read null. Phase 04A `get()` returns null without deleting; the versioned record keeps the payload until `discardAfterMs`. `getStale()` now returns retained timetable/makeup data inside 48 h/24 h and never permanently expired or malformed data. Covered by `test/cache_lifecycle_test.dart` scenarios 09–18, 25. | S2 (resolved) |
| D | Shared automatic retry for GET and POST | **Resolved (Phase 05A)** | Phase 01 evidence: both `ApiClient.get` and `.post` shared `_execute`, which retried the closure for `maxRetries = 2` on timeouts/connectionError/unknown-with-null-status, creating duplicate-mutation risk. Phase 05A added explicit `RequestPolicy` (`safeRead`/`authentication`/`mutation`/`noRetry`), explicit policy propagation through all 165 service call sites, POST hard-coded no-replay, transient classification excluding `unknown`/HTTP/cancel/certificate, and cancellation/logout checks. Covered by `test/http_retry_policy_test.dart` (51 tests). | S1 (resolved) |
| E | Concurrent auth refresh race conditions | **Confirmed** | `auth_service.dart:42-44` (`_reloginInFlight`, `_lastReloginAt`, 15 s cooldown). `onResponse` skips handling when `_reloginInFlight` (`:64`), and `_silentRelogin` returns `false` immediately when in flight (`:119`) or inside cooldown (`:121-125`). Concurrent 401s therefore fail hard instead of awaiting the in-flight refresh; two genuine expiries <15 s apart are refused; `_reloginInFlight` is a plain bool across async gaps. Original request is rejected, not replayed (`:70-78`, `:97-99`) | S1 |
| F | Logout deletes the installation device identifier | **Confirmed** | `logout()` → `await _storage.deleteAll()` (`auth_service.dart:680-684`) removes `lpu_deviceId` (`:237`). `_deviceIdCache` (`:238`) masks this only until process death; next cold start `getDeviceId()` (`:240-255`) generates a new `flutter-<uuid>`, so UMS sees a new device after logout/relogin | S2 |
| G | Sensitive response logging | **Partially resolved** | Broad response logging was mostly removed (login logs status/length/key **names** only, `:271,279,295`), but `auth_service.dart:67` still prints the full `response.data` body whenever the session-expiry detector fires. `print` is not stripped in release (87 `avoid_print` diagnostics); profile name is printed at `:439` | S2 |
| H | Account-specific data stored under global cache keys | **Partially resolved (Phase 04A)** | Phase 01 historical evidence: auth-owned keys have no user segment: `'profile'` (`:361,368,438`), `'bearer_token'` (`:512,536,559`), `'student_qr'` (`:552,576`); `login()` invalidated only `'profile'`. Domain caches are already scoped via `ApiClient.cacheKey` → `u:<userId>:<name>` (`api_client.dart:121-124`). Phase 04A discards ambiguous legacy ownership: only account-scoped legacy keys and the historical auth globals (`profile`, `bearer_token`, `student_qr`) are trusted; full account isolation/redesign of those globals remains Phase 07. `NotificationService` seen-lists `seen_announcements`/`seen_messages` (`notification_service.dart:11-12`) remain global across accounts | S2 |
| I | Missing `/attendance` route in dock route tracking | **Confirmed** | `_mainRoutes = {'/', '/dashboard', '/timetable', '/profile', '/login'}` (`main.dart:24`). Dock passes `'/attendance'` (`:349, :492`). `_DockObserver._shouldHide` returns `true` for `/attendance` (`:30-41`) → `modalDepth` increments on entering the Attendance tab and never decrements on `pushReplacement` away, so the dock slides out permanently after visiting Attendance | S2 |
| J | `pushReplacement`-based root navigation | **Confirmed** | `navigateTo` → `navigatorKey.currentState?.pushReplacement(_createRoute(...))` (`main.dart:373-375`) for every dock switch; back stack holds a single tab root; no persistent shell (`IndexedStack`/`ShellRoute` absent) | S2 |
| K | Fixed 180 px swipe displacement | **Confirmed** | `main.dart:704` `static const double _maxDrag = 180.0;`; clamp applied at `:738-740`; no width/DPR-relative factor | S3 |
| L | Velocity-only swipe completion | **Confirmed** | `_onDragEnd` decides purely from `details.primaryVelocity` vs `±300.0` (`main.dart:744-758`); `_drag` distance is never consulted; `onHorizontalDragEnd` has no distance threshold or edge resistance | S3 |
| M | Artificial 50 ms navigation delay | **Confirmed** | `main.dart:372` `await Future.delayed(const Duration(milliseconds: 50));` before `pushReplacement` | S3 |
| N | 450 ms fallback snap-back timer | **Confirmed** | `main.dart:763-765` `Future.delayed(const Duration(milliseconds: 450), () { if (mounted) _snapBack(); });` after a navigated swipe — leaves the page translated by the drag offset for 450 ms (route transition is 300 ms) and relies on timer rather than route/gesture state | S3 |
| O | Repeated timetable grouping during widget builds | **Confirmed** | `TimetableScreen.build` calls `_groupTimetable()` on every rebuild (`timetable_screen.dart:264`); `_groupTimetable` (`:99-145`) allocates the day map, compiles 3 `RegExp`s per row, parses `Description`, and calls `_mergeMakeupClasses` (`:150-172`) with date parsing every time. Dashboard similarly rebuilds today's timetable inside `_buildTimetable()` (`dashboard_screen.dart:555-660`, called from `build` at `:432`) | S2 |
| P | Nested `shrinkWrap` grids | **Confirmed** | `DashboardScreen` body is `SingleChildScrollView` (`:188`) containing `GridView.builder(shrinkWrap: true)` for Quick Access (`:462`) and Today's Timetable (`:654`), plus the skeleton grid (`:892`). All grids are laid out eagerly during every outer scroll build | S2 |
| Q | Hardcoded colors outside the design system | **Confirmed** | 582 `Colors.*` references + 51 `Color(0x…)` literals across `lib/screens`, `lib/widgets`, `lib/core`. Examples: `dashboard_screen.dart:172` `const Color(0xFFF2F2F2)`; `timetable_screen.dart:204,213` `Color(0xFF111111)`; `main.dart:458,472-474` literal black/white alphas; `design_tokens.dart:50-51,56,73` deprecated `withOpacity`. Tokens exist but are not the single source in practice | S3 |
| R | Unblurred inset strokes in lightweight neumorphic painter | **Confirmed** | `neumorphic_surface.dart:309-322`: lite painter draws `canvas.drawRRect(rrect.shift(±1.5), stroke..color=…)` with `PaintingStyle.stroke`, `strokeWidth 1.5`, no `MaskFilter`; only the cast shadow (`:293-297`) and light spill (`:299-303`) are blurred. This is the deliberate performance trade-off of the `lite` default (`:144-152`) | S4 (by design; visual fidelity) |
| S | Debug signing for release builds | **Confirmed** | `android/app/build.gradle.kts:42-46`: `release { signingConfig = signingConfigs.getByName("debug") }`; `apksigner verify --print-certs build/.../app-release.apk` → `CN=Android Debug`. Not store-ready | S1 (production) |
| T | Inconsistent application version information | **Confirmed** | `pubspec.yaml:4` `version: 1.0.0+1`; Android build from `flutter.versionName/Code` (`build.gradle.kts:30-31`) → installed APK reports `versionName 1.0.0`, `versionCode 1`; `settings_screen.dart:201` displays `'LPU ReTouch v2.0'`; manifest label is `lpu_touch` (`AndroidManifest.xml:7`); `main.dart:108` title `LPU ReTouch`; package name `lpu_touch`; README's app version wording differs | S3 |

Summary: **18 Confirmed, 2 Partially resolved (B, G), 0 Incorrect assumption, 0 Already resolved, 0
Requires runtime verification** for the prior list. (All items are source-verifiable; only their
user-visible impact needs runtime confirmation.)

---

## 2. Static analysis diagnostics (recorded, not fixed)

`flutter analyze` → **0 errors, 25 warnings, 324 info (349 total)**. No diagnostic is introduced by
Phase 01 (no source edited).

### 2.1 Warnings (25)

| Rule | Count | Locations |
|---|---|---|
| `unused_import` | 20 | `main.dart:3,11`; `back_to_basics_screen.dart:11`; `dashboard_screen.dart:4,12`; `fee_undertaking_screen.dart:7`; `login_screen.dart:2,8,14`; `profile_screen.dart:10`; `rms_screen.dart:6`; `sample_papers_screen.dart:5`; `timetable_screen.dart:3,7`; `auth_service.dart:9`; `notification_service.dart:1`; `quick_access_service.dart:1`; `test_dex.dart:3`; `success_checkmark.dart:3`; `test/class_card_preview_test.dart:8` |
| `unused_field` | 2 | `login_screen.dart:45` `_glowOpacity`; `quick_access_settings_screen.dart:26` `_menuIcons` |
| `unused_local_variable` | 1 | `app_theme.dart:15` `isLight` |
| `unreachable_switch_case` | 2 | `menu_router.dart:293,338` (duplicate cases covered by earlier cases) |

No `unused_local_variable` for imports beyond the above. There are **no** compile errors.

### 2.2 Info diagnostics (324) by category

- **Const/immutability performance hints (139)**: `prefer_const_constructors` 127,
  `prefer_const_literals_to_create_immutables` 8, `prefer_const_declarations` 4.
- **Logging (87)**: `avoid_print` across `auth_service.dart`, `login_screen.dart`,
  `timetable_screen.dart`, `message_body.dart`, `biometric_service.dart`, dev probes. Important
  because `print` output survives in release logcat (see G and new issue N-01).
- **Deprecated API (75)**: `deprecated_member_use` — `Color.withOpacity` (74) including
  `design_tokens.dart:50,51,56,73,143,148,157,162,171`; `Switch.activeColor`
  (`settings_screen.dart:398`).
- **Unused/imprecise imports (9+20 above)**: `unnecessary_import` 9.
- **Style (22)**: interpolation 6, underscore locals 3, string interpolation 2, curly braces 2,
  `prefer_final_fields` 1, etc.

### 2.3 Asynchronous lifecycle / unused dependency checks

- Analyzer reports **0** `use_build_context_synchronously` hits, but manual inspection finds
  `BuildContext`/navigator use after awaits guarded inconsistently; see new issues N-07/N-08 and
  `01_ARCHITECTURE_INVENTORY.md` §14 for delayed callbacks. Needs runtime verification after fixes.
- **Unused dependencies (7 direct)**: `provider`, `go_router`, `shimmer`,
  `cached_network_image`, `flutter_riverpod`, `device_info_plus`, `cupertino_icons` (see
  `00_PROJECT_BASELINE.md` §4). `cupertino_icons` is still bundled as a 257 KB font asset.
- **Unused cache/helper code**: `CacheService.isExpired` has no callers in `lib/`;
  `NotificationService.clearAll` has no callers; `AttendanceService` constructor parameter
  `_authService` is unused (`attendance_service.dart:10`); `GlobalLayout.isAppReady` public static.

---

## 3. Newly discovered issues (Phase 01)

| ID | Issue | Evidence | Severity |
|---|---|---|---|
| N-01 | `print` logging is active in release builds; session-expiry path prints full response body (overlaps G) and login/profile prints user metadata | `auth_service.dart:67,271,279,437-439`; 87 `avoid_print` diagnostics | S2 |
| N-02 | `sessionRefreshes` is incremented after silent re-login but **never listened to**; screens keep showing stale/error state after a refresh | `auth_service.dart:47,70,98`; grep shows no consumer in `lib/` | S2 |
| N-03 | Session-expired HTTP 200 responses reject the original request with synthetic `DioException` instead of replaying it; `ApiClient._execute` then surfaces "Server error" to screens | `auth_service.dart:69-78`; `api_client.dart:232-262` | S2 |
| N-04 | `validateSession()` returns `false` on network failure, so launching offline with a valid stored session routes straight to `LoginScreen` (no offline/cache-first session restore) | `auth_service.dart:619-656` (return false at `:653`); `main.dart:130-146` | S2 |
| N-05 | `_cachedList` has no stale-on-error fallback: `get()` miss/failure throws even when `getStale()` would have data; combined with C this removes offline/degraded operation | `student_service.dart:31-48`; `cache_service.dart:65-84` | S2 (**resolved, Phase 04B; hardened Phase 04C**; `_cachedListWithMeta` falls back only on non-forced eligible transient failures and only to `CacheState.stale` retained account-matched valid schedule data; auth/session/403/401/cancellation/validation/cache-write failures never fall back; fresh result survives cache persistence failure; screens label saved data with timestamp notice; forced refresh still bypasses cache) |
| N-06 | `NotificationService.refresh()` triggers full `fetchAnnouncements()` + `fetchMyMessages()` on **every** Dashboard creation (each return to Home recreates Dashboard via `pushReplacement`), and `seen_*` lists are never account-scoped; `clearAll()` unused | `dashboard_screen.dart:92, 110-113`; `notification_service.dart:23-58,99-105`; `main.dart:373` | S2 |
| N-07 | No app lifecycle observer anywhere: no `WidgetsBindingObserver`/`didChangeAppLifecycleState`; timers (`quiz_screen.dart:354`, `back_to_basics_screen.dart:633`) and animations keep running while backgrounded; no foreground resume refresh | grep across `lib/` returns nothing | S3 |
| N-08 | `CacheService.set` writes data/ts/ttl in three separate Hive operations, no atomicity and no size cap/LRU; a crash between writes leaves orphaned data or metadata; `invalidateAll()` clears all users' caches only on logout/settings | `cache_service.dart:55-59,101-104` | S3 (**partially resolved, Phase 04A**; one versioned record per key = single Hive `put` in `lpu_cache_records`; legacy read in place and removed on rewrite/invalidate; failed serialization/null leaves old data intact; no size cap/LRU yet — Phase 11; Hive durability only, no app-level transaction claimed) |
| N-09 | `main()` destroys credentials/cache on every Linux launch (`if (Platform.isLinux) await AuthService().logout()`), making desktop runs always signed out and hiding desktop session bugs | `main.dart:80-83` | S3 (dev) |
| N-10 | `GlobalLayout._handleForceLogout` navigates to `/login` and shows SnackBar using `context` inside an async-triggered listener; active index is not reset on forced logout path unless notifier chain fires | `main.dart:305-321` | S3 |
| N-11 | `_DockObserver` depth accounting is fragile: `didPush`/`didPop`/`didRemove` use different predicates and a plain int with `.clamp`, so any route push/pop mismatch (e.g. `pushReplacement` from hidden tab, nested navigators, dialogs) permanently offsets dock visibility | `main.dart:26-61`, `:431-440` | S3 |
| N-12 | `AuthService.fetchTimetable/fetchMakeups/fetchAnnouncements/fetchMyMessages/...` legacy wrappers swallow errors with `print` + `return null`, so callers cannot distinguish "no data" from "network/auth failure" | `auth_service.dart:444-506` | S3 |
| N-13 | Unused / dead font and duplicate assets inside the repo: `assets/fonts/SF-Pro/` duplicates `assets/fonts/sf_pro/` (6.6 MB, 3 identical SHA-1s); `assets/fonts/Virgo.ttf` is an empty 0-byte file while `virgo.ttf` is the real 20 KB font. Not registered in `pubspec.yaml`, so not packaged, but inflate checkout size and confuse maintenance | `md5sum`/`ls -l` evidence; `pubspec.yaml:57-77` | S4 |
| N-14 | No app-level `darkTheme`; scattered brightness checks pick `NeumorphicLighting.appDark` but `theme_module.AppTheme.light` is the only theme, and many hardcoded `Colors.white/black` ignore dark mode | `main.dart:110`; `app_theme.dart`; `design_tokens.dart` | S4 |
| N-15 | `android:label="lpu_touch"` (launcher label) differs from in-app name "LPU ReTouch" / Android applicationId `com.lputouch.lpu_touch`; no explicit `android:allowBackup`/`dataExtractionRules` checked | `AndroidManifest.xml:7`; `build.gradle.kts:14,22` | S4 |
| N-16 | `_reloginInFlight` is returned as `false` to callers rather than a shared `Future<bool>`; with the 15 s cooldown a legitimate second refresh is refused, and `login()` fires `fetchProfile()` unawaited during relogin (another request through the interceptor) | `auth_service.dart:118-149,337-338` | S1 (covered by E) |
| N-17 | `MenuRouter.open` pushes sub-pages with unnamed `MaterialPageRoute`, which the dock observer treats as "hide" (`name == null`); any future route naming change silently toggles dock visibility | `menu_router.dart:362-370`; `main.dart:33-40` | S4 |
| N-18 | `DashboardScreen` defers `_load()` by a fixed `AppDurations.medium` (300 ms) after first frame in addition to the route transition, adding a structural delay before first useful content | `dashboard_screen.dart:96-100` | S3 |
| N-19 | `TimetableScreen`/`DashboardScreen`/`ProfileScreen`/`AttendanceScreen` are recreated on each dock switch, so scroll position, selected day, expanded cards, timers and in-flight loads are lost; no shared repository/state | `main.dart:360-375`; `timetable_screen.dart:51-57` (selected day init each creation) | S2 (architecture, Phase 12) |

---

## 4. Regression coverage gaps (details in `04_TEST_BASELINE.md`)

No existing test covers: authentication lifecycle, concurrent session expiry, logout/device id,
cache expiry/stale read, force refresh, network failure, POST retry safety, account switching,
timetable screen rendering, empty schedule, dock navigation, state preservation. Only model
parsers, router maps, message-body rendering, two widget goldens (`TimetableClassCard`, Quick
Access preview) and one smoke test exist. **Do not add tests in Phase 01**; Phase 02+ should add
them alongside fixes.

---

## 5. Reference — files most relevant to Phase 02+

- Session/auth: `lib/services/auth_service.dart`, `lib/services/api_client.dart`
- Cache: `lib/services/cache_service.dart`, `lib/services/student_service.dart`
- Navigation/shell/swipe: `lib/main.dart`
- Rendering: `lib/widgets/neumorphic_surface.dart`, `lib/screens/dashboard_screen.dart`,
  `lib/screens/timetable_screen.dart`
- Theme: `lib/core/theme/design_tokens.dart`, `app_theme.dart`, `app_text_styles.dart`
- Build: `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`,
  `pubspec.yaml`
