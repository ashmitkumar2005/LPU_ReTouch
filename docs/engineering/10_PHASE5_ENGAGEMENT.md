# 10 — Phase 05 Engagement, RMS, Feedback and timed-assessment submission safety

Status: **implemented and verified with automated tests and isolated physical-device preview
verification (2026-12-21).** Starting commit: `89c8b9d8f92c8ad4619f7bfa6acc412c591a6854` on
branch `phase5-engagement` (`docs: record Phase 05B.2B commit status`). No dependencies,
endpoints, payload formats, cache schemas, or unrelated files were changed.

## 1. Scope and changed files

Owned production files:

- `lib/services/engagement_service.dart`
- `lib/screens/back_to_basics_screen.dart`
- `lib/screens/rms_screen.dart`
- `lib/screens/feedback_screen.dart`
- `lib/core/submission/engagement/engagement_submission.dart` (new, pure helpers)
- `lib/core/submission/engagement/timed_assessment.dart` (new, pure deadline helpers)

New tests (synthetic fixtures and fake Dio transports over the real screens/services):

- `test/phase5_engagement_service_test.dart` — 13 tests
- `test/phase5_basics_submission_test.dart` — 12 tests
- `test/phase5_rms_submission_test.dart` — 4 tests
- `test/phase5_feedback_submission_test.dart` — 7 tests

New documentation:

- `docs/engineering/10_PHASE5_ENGAGEMENT.md` (this file)

`docs/engineering/PROJECT_PROGRESS.md`, `02_ISSUE_REGISTER.md` and `04_TEST_BASELINE.md` were
not edited here because the Phase 05 scope limited new documentation to this file; the
integrator should record the final commit SHA and this report there.

All existing `RequestPolicy` behavior, endpoint URLs, payload field names/casing and the
Phase 05B.2B role-visibility policy were preserved. A URL audit against `HEAD` found **67 URL
strings before and 67 after, with no removed or added URLs**. No university API contract,
response field, or endpoint was invented.

## 2. Mutation inventory

| User action / screen | Service entry (outcome method) | Endpoint and policy | Payload (preserved) | Response contract and classification |
|---|---|---|---|---|
| RMS new request (`RmsScreen` → `_NewRmsSheet`) | `createRmsRequestOutcome` | `POST /api/RMSTouch/RMSMtsInsertMessage`, Bearer, `RequestPolicy.mutation` | Full documented `maintenance` object; required `messagetype`, `contactno`, `subject`, `description`, `categoryid`, `catsubcatId`, optional block/room/priority | No verified success field documented. Explicit success/status markers confirm success; explicit failure markers confirm rejection; message-only, empty, malformed, arbitrary text or HTTP 200 alone stays **uncertain**. |
| RMS rating (`_RateRmsSheet`) | `saveRmsFeedbackOutcome` | `POST /api/RMSTouch/SaveRating`, Bearer, `RequestPolicy.mutation` | `{messageId, rating: String, lowReason, remarks}` | Documented `{message}`. Message-only stays uncertain; explicit status/success/failure markers classify; low-rating `Other` requires non-empty text; no-server-reasons fallback uses the free-text field. |
| Student feedback (`FeedbackScreen`) | `submitStudentFeedbackOutcome` | `POST /SaveStudentFeedback`, UMS, `ParamOrder.none`, `RequestPolicy.mutation` | JSON string: `ScheduleId`, `QId1..3`, `Rating1..3`, `Remarks`, `RegNo`, `AccessToken`, `DeviceId` | Documented `{ReturnValue}` (> 0 saved). Strict integer parsing: `> 0` success, `<= 0` rejection, missing/non-integral/malformed uncertain; explicit failure markers can reject; message-only or arbitrary non-numeric text never succeeds. |
| GL feedback | `submitGlFeedbackOutcome` | `POST /api/Student/SaveGLFeedbackResponse`, Bearer, `RequestPolicy.mutation` | `{masterId, glFeedbackResponses: [{qId, response}]}` | Documented `{message}`. Explicit markers only; message-only/HTTP 200 stays uncertain. |
| ODL feedback | `submitOdlFeedbackOutcome` | `POST /api/Student/AddOdlFeedbackResponse`, Bearer, `RequestPolicy.mutation` | `{odlFeedbackResponsesDetail: [{questionId, response, remarks, deviceType}]}` | Documented `{message, status}`. Explicit `status` true/false classifies; missing/unknown status stays uncertain. ODL UI and category fetch remain hidden for regular students; optional `FeedbackScreen.role` only supports policy-based widget verification. No LT submit UI was added. |
| SDC / skill feedback | `submitSdcFeedbackOutcome` | `POST /api/Student/SaveSDCFeedBack`, Bearer, `RequestPolicy.mutation` | `{CourseCode, ClassDate, XmlData: [{QId, Response}]}`; special pids `1305` and `100000` | Documented `{message, status}`; same strict status semantics as ODL. |
| Reference / DSR feedback | `submitRefFeedbackOutcome` | `POST /api/Student/UpdateFileRefdetailsDsr`, Bearer, `RequestPolicy.mutation` | `{rating: String, help, studentRemarks, refNo}` | Documented `{message}`; explicit markers only, message-only stays uncertain. |
| TD clue answer | `submitTdAnswerOutcome` | `POST /api/Student/SaveTdresult`, Bearer, `RequestPolicy.mutation` | `{clueID, answer}` | Documented `{message}`; explicit markers only, message-only stays uncertain. Per-clue guards preserve other clues. |
| Mark topic read (`BackToBasicsScreen` topic sheet) | `markBasicsTopicReadOutcome` | `POST /api/BackToBasics/MarkTopicAsRead?TopicId={id}`, Bearer, `RequestPolicy.mutation` | `{}` | Generic strict classifier; supplementary call is deduplicated and rejection/failure never blocks opening the topic. |
| Validate test key (`_startTest`) | `validateBasicsTestKeyOutcome` | `GET /api/BackToBasics/GetBackToBasicsValidateTestKey?TestKey={key}`, Bearer, `RequestPolicy.noRetry` (side-effecting GET, never retried) | Query-encoded key | Response fields are not fully documented. Explicit key/status success markers confirm; explicit false/zero/rejection markers reject; arbitrary `ReturnValue` strings, message-only, malformed/empty responses stay uncertain and prevent test start. |
| Submit timed test (`_TestRunScreen`) | `submitBasicsTestOutcome` | `POST /api/BackToBasics/BackToBasicsSubmitTestResponse`, Bearer, `RequestPolicy.mutation` | `{TestID, TimeRemaiing, QuestionList: [{questionId, optionId}]}` (official spelling preserved) | Documented `{item1: [{returnMessage, isSubmitted}]}`. Success requires explicit `isSubmitted == true`; explicit `false` rejects; missing/malformed/unknown stays uncertain. `returnMessage` alone never implies success and is not surfaced raw. |
| Submit topic attempt (`_TopicSheet`) | `submitBasicsTopicAttemptOutcome` | `POST /api/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt`, Bearer, `RequestPolicy.mutation` | `{topicID, questionList: [{QuestionId, OptionId}]}` | Same explicit `isSubmitted` contract as timed tests. |

Legacy service accessors remain for compatibility but no longer invent success defaults:
`saveRmsFeedback`, `submitGlFeedback`, `submitTdAnswer` and `submitRefFeedback` return `''`
when no message is present; `submitStudentFeedback` returns `int?` (missing malformed
`ReturnValue` → `null`); `submitBasicsTest`/`submitBasicsTopicAttempt` return
`({String message, bool? submitted})`; `submitOdlFeedback`/`submitSdcFeedback` return
`({String message, bool? ok})`.

## 3. Response semantics and evidence

Pure helpers live in `lib/core/submission/engagement/engagement_submission.dart` and reuse the
shared `SubmissionController` / `SubmissionOutcome` / `SubmissionStatus` foundation in
`lib/core/submission/`. Student-facing messages are locally controlled constants or pass the
shared sanitizer; raw exceptions, tokens, student IDs, descriptions and payloads are never
shown or logged.

- `parseExplicitFlag` / `parseStatusFlag`: explicit booleans/strings/numbers only; missing or
  unrecognised values stay `null` (never collapsed to `false`).
- `parseStrictInt`: missing, empty, non-integral, non-finite or malformed values stay `null`
  (never collapsed to `0`).
- `classifyNumericSuccessResponse`: present numeric value is authoritative (`> 0` success,
  `<= 0` rejection); missing stays uncertain unless an explicit failure marker proves
  rejection.
- `classifyEngagementResponse`: strictly conservative for generic/message-only endpoints;
  explicit success fields (`success`/`status`/`Result`/numeric `ReturnValue`) are required;
  arbitrary strings, message-only bodies, empty maps/lists, malformed and unknown payloads
  stay uncertain. Nested `item1` rows are inspected without trusting unknown shapes.
- `classifyBasicsAttemptResponse` → `classifyBasicsFlagResponse`: only explicit
  `isSubmitted` true/false; otherwise uncertain.
- `classifyBasicsTestKeyResponse`: explicit rejection markers reject; success requires
  explicit key/status success markers (e.g. `isValid`/`canStart` true, positive numeric
  `ReturnValue`, or explicit status success); message-only, malformed and arbitrary
  `ReturnValue` text stay uncertain.

Guards, snapshots and preservation are exercised by the new tests:

- Every submit handler acquires a synchronous guard (`beginValidation`, `beginSubmission`,
  `startSubmission`) before validation, dialogs, awaits or dispatch; duplicate rapid taps and
  direct handler re-entry are ignored. Unexpected exits settle any active guard to an
  uncertain outcome (`finally`).
- Payloads are captured as immutable snapshots before any confirmation await; controls are
  disabled while busy; inputs remain intact after rejection/uncertainty and clear only after
  confirmed success.
- One guard per form/clue allows independent forms while preventing concurrent duplicate
  submissions of the same form. Per-clue TD submissions use per-index controllers and
  preserve other clues.
- Rejection and uncertainty never auto-retry or replay a mutation. Resubmission after an
  uncertain mutation requires a deliberate dialog confirmation. RMS offers Cancel / Check
  history / Submit anyway; Check history forces a read-only history fetch and returns to the
  same confirmation (history is explicitly not treated as proof of acceptance). BackToBasics
  topic/test and Feedback actions require explicit “Submit anyway”.
- Confirmed-success refreshes only: BackToBasics refreshes the topic summary after confirmed
  topic success (summary failure is best effort and never replays the accepted attempt); RMS
  reloads the parent list after a successful sheet result; Feedback reloads after confirmed
  student/ODL/reference/TD success, matching original behavior. Refresh failure cannot replay
  a mutation.
- Generation counters discard stale category, subcategory and reference-detail fetches.
  Partial read failures use local generic error states only.
- Duplicate SnackBars are cleared before showing a new one; success dialogs/pops are guarded
  once; controllers, timers, observers, text controllers and notifiers are disposed; async
  callbacks check `mounted`.

Service/widget test evidence (all synthetic, fake transports, temporary Hive, no live calls):

- `test/phase5_engagement_service_test.dart` (13): flag/integer parsing, strict generic/numeric/
  key classifiers, timeout/uncertain classification, exact RMS create/rating, GL, ODL, SDC,
  reference, TD, BackToBasics key/topic/test/mark-read endpoint/policy/payload contracts,
  legacy accessors not fabricating defaults, timer deadline math.
- `test/phase5_basics_submission_test.dart` (12): manual snapshot/duplicate/partial timeout
  submission, pending manual at expiry no second request, rejection at expiry allows one
  timeout submission, uncertain manual never auto-replayed, resume after background expiry
  dispatches once with no extra time, near-deadline rejection preserves time, key uncertain
  blocks start, topic rejection/summary-success/summary-failure/uncertain confirmation,
  deduplicated mark-read.
- `test/phase5_rms_submission_test.dart` (4): create validation/uncertain draft preservation
  and history confirmation flow, rating low-rating `Other` validation/delayed duplicate taps/
  preserved draft/confirmed retry, stale subcategory response, sheet-open deduplication.
- `test/phase5_feedback_submission_test.dart` (7): student snapshot/duplicates/uncertainty/
  clear only success, GL uncertainty/confirmed retry, ODL hidden for regular students/no LT
  submit UI, stale category response, ODL uncertainty/preserved answers, SDC special QIds and
  XML casing, reference casing/uncertainty, per-clue TD guards/uncertainty.

## 4. Timed-assessment timer behavior

Implemented by pure `TimedAssessmentDeadline` / `TimedAssessmentSnapshot` in
`lib/core/submission/engagement/timed_assessment.dart` and used by `_TestRunScreen`.

- A fixed deadline is anchored once at test-run creation from the official duration
  (`testTime` minutes; non-positive durations clamp to zero) and the injected wall clock
  (production `DateTime.now`, deterministic `now` injection in tests). The deadline is never
  reset by timer ticks, rejection, uncertainty, prompts, or lifecycle changes.
- Remaining seconds are computed from wall-clock elapsed time, clamped to `[0, duration]`, and
  rounded up to whole seconds. The timer can never add time, grant background time, or show
  negative time; moving the clock backwards cannot extend beyond the original duration.
- Ticks only update an isolated `ValueNotifier<TimedAssessmentSnapshot>` consumed by the
  scaffold subtitle (`ValueListenableBuilder`). The question body is built once and updated
  through separate selection/UI notifiers, avoiding full-screen countdown rebuilds.
- Backgrounding marks the timer paused; resume recomputes from wall clock, locks edits if the
  deadline passed, and performs at most one timeout submission. Repeated lifecycle callbacks
  are idempotent.
- At expiry the timer stops, edits/selection and Submit are disabled, and any already answered
  questions are snapshotted for the automatic timeout submission (partial answers preserved;
  `TimeRemaiing` uses the current clock, `00:00` at expiry). The manual and automatic paths
  share one `SubmissionController`, `_completed` and `_autoDispatched` flags.
- If a manual request is in flight at expiry, no second timeout request is dispatched. A
  confirmed rejection/pre-dispatch failure allows the single automatic timeout attempt; an
  uncertain request is never auto-replayed. Manual resubmission after uncertainty requires
  deliberate confirmation and re-checks expiry. Success shows one dialog, cancels the timer,
  and pops the screen once; all timer/lifecycle/listener resources are disposed.

## 5. Verification results

Starting baseline recorded in `docs/engineering/04_TEST_BASELINE.md`: **397 passed / 0 failed /
0 skipped across 25 files**, analyzer **0 errors / 23 warnings / 323 info = 346**, both
existing goldens unchanged and passing.

After Phase 05 changes:

- `flutter test` (full suite): **433 passed / 0 failed / 0 skipped across 29 files** (baseline
  plus 36 new Phase 05 tests and 4 new test files). Both existing goldens were unchanged and
  passed.
- Targeted run: the 4 new Phase 05 files plus existing
  `submission_controller_test.dart`, `submission_safety_regression_test.dart`,
  `hostel_submission_test.dart`, `quiz_submission_test.dart`,
  `feature_eligibility_widget_test.dart` and `http_retry_policy_test.dart`:
  **170 passed / 0 failed**.
- `flutter analyze`: **352 issues total — 0 errors / 21 warnings / 331 info**; no errors or
  warnings in owned files (owned files contain only info-level `prefer_const_constructors`
  lints). The 21 warnings are outside owned files.
- `git diff --check`: clean (exit 0).

### Physical-device preview verification (2026-12-21)

Verified on the connected Xiaomi `23027RAD4I` (`ca4e432b`, Android 15/API 35), unlocked by the
owner, using an isolated preview copy at `/tmp/opencode` with `applicationId`
`com.lputouch.lpu_touch_p05`, label `LPU Preview 05 Engagement`, a fake Dio transport and
synthetic credentials/fixtures. No live network calls or production data were used; the
production package `com.lputouch.lpu_touch` and its data were untouched. Direct `adb install`
returned `INSTALL_FAILED_USER_RESTRICTED`, so the APK was installed through the on-device
Package Installer with owner-authorized MIUI confirmation; no developer/security settings were
toggled. Checks used adb input, UI hierarchy dumps and logcat:

- **BackToBasics timed test (manual):** answered both questions; two rapid `Submit Test` taps
  produced exactly one `POST BackToBasicsSubmitTestResponse` with snapshot
  `{"TestID":"TEST1","TimeRemaiing":"04:36","QuestionList":[Q1/O1,Q2/O1]}`; one success dialog;
  dismissing returned to the test list.
- **BackToBasics timed test (1-minute expiry):** answered only Q1 and waited to expiry; one
  automatic submission fired with partial answers
  `{"TestID":"TEST1","TimeRemaiing":"00:00","QuestionList":[Q1/O1]}`; one success dialog; total
  test-submit POSTs across both scenarios = 2 (one per scenario).
- **RMS create:** double `Submit Request` tap produced exactly one `POST
  RMSMtsInsertMessage` with the full synthetic payload; a message-only HTTP 200 response was
  classified uncertain and all fields were preserved. Retry opened the deliberate
  `Previous submission unconfirmed` dialog (`Cancel` / `Check history` / `Submit anyway`) with
  no POST. `Check history` made one read-only `GET GetRMSByUserId` and returned to the same
  confirmation; `Cancel` made no POST and preserved the form; `Submit anyway` made a deliberate
  second identical POST and showed success/sheet close.
- **RMS rating:** selected rating 4; double `Submit Rating` tap produced exactly one `POST
  SaveRating`; message-only HTTP 200 stayed uncertain with selection/snapshot preserved;
  retry confirmation and `Submit anyway` produced an identical second POST and success close.
- **Feedback student (regular role):** no ODL section/category UI appeared and no category
  fetch (`SelectfeedbackCategory` / `SelectFeedbackQuestions`) was requested. Selected a
  schedule, rated Q1=5/Q2=4 with remark `SYN_REMARK`; double `Submit Feedback` tap produced
  exactly one `POST SaveStudentFeedback` with the expected snapshot (including `RegNo`,
  `AccessToken`, `DeviceId`); message-only HTTP 200 stayed uncertain with inputs preserved.
  `Cancel` in the confirmation dialog made no POST and preserved inputs; `Submit anyway`
  produced an identical second POST, `ReturnValue` 1 success, cleared ratings/remarks and
  refreshed feedback data with no ODL fetches.
- **Runtime cleanliness:** no Flutter errors, exceptions or `FATAL EXCEPTION` lines in logcat.
- **Cleanup:** preview package uninstalled; device `/sdcard` temp APK/UI files and
  `/tmp/opencode` preview source/build removed; `pm list packages` shows only
  `com.lputouch.lpu_touch`. Evidence summary/log kept outside the repo at
  `/tmp/opencode/p05_device_verified.txt` and `/tmp/opencode/p05_device_evidence.log`.

## 6. Remaining uncertainties and limitations

- Several engagement endpoints are documented only as returning `{message}` (RMS create,
  RMS rating, GL, TD, reference feedback, mark topic read). Their servers may not provide a
  machine-verifiable success marker; strict classification therefore leaves message-only
  HTTP 200 responses **uncertain** and requires deliberate resubmission, which may show
  “unconfirmed” even when the backend accepted the first request. A verified response
  contract or backend idempotency key is needed to remove that ambiguity.
- `GetBackToBasicsValidateTestKey` response fields are not field-by-field documented. The
  conservative classifier blocks start on message-only/arbitrary text; a real successful
  contract using only unstructured text would need verified mapping.
- `TimeRemaiing` semantics are preserved as previously implemented (remaining clock string,
  including `00:00` at timeout); the server’s exact interpretation was not live-verified.
- Timed assessment uses the device wall clock, not a server-authoritative timer; clock changes
  are clamped to official duration so they cannot add extra time, but forward clock changes
  can expire early. Backend duplicate prevention is not available, so protection relies on
  client guards and deliberate confirmation.
- RMS “Check history” is a read-only convenience fetch and does not update the parent history
  cache or prove acceptance.
- Feedback role visibility remains policy-based; the optional `FeedbackScreen.role` parameter
  exists only to exercise the existing policy and does not read or persist a role.
- No performance profiling on a physical low-end device was performed; countdown rendering is
  isolated with `ValueNotifier`/`ValueListenableBuilder` as a low-cost design choice.

## 7. Required shared integration changes

- No shared foundation changes are required for this phase; the existing
  `SubmissionController`, `SubmissionOutcome`, `SubmissionStatus`, `classifySubmissionError`
  and sanitizer APIs were reused unchanged.
- Follow-up outside this phase’s file ownership: update `PROJECT_PROGRESS.md`,
  `02_ISSUE_REGISTER.md` and `04_TEST_BASELINE.md` with this phase’s final commit SHA and
  results; physical-device preview verification itself has been completed (see §5).
- Optional shared follow-up (requires auditing other screens first): the shared
  `classifySubmissionResponse` helper still treats legacy non-failure `ReturnValue` strings as
  success for non-Phase-05 callers. Phase 05 avoids relying on that path, but a separate phase
  should tighten it globally only after reviewing all legacy quiz/hostel consumers.
- Other screens should migrate to the structured `*Outcome` service methods rather than the
  retained legacy accessors when their own phases are in scope.

## 8. Rollback instructions

The Phase 05 implementation is committed as
`d4724366031d47561cef48603e5cdfec4e969acf` on `phase5-engagement` on top of
`89c8b9d8f92c8ad4619f7bfa6acc412c591a6854`, followed by a documentation-only commit recording
the physical-device preview verification; nothing was pushed or merged. To roll back without
rewriting history:

1. `git revert <phase-05-commit-sha>` from a clean branch, or inspect the exact change with
   `git diff 89c8b9d8f92c8ad4619f7bfa6acc412c591a6854..HEAD -- lib/services/engagement_service.dart lib/screens/back_to_basics_screen.dart lib/screens/rms_screen.dart lib/screens/feedback_screen.dart lib/core/submission/engagement test/phase5_*_test.dart docs/engineering/10_PHASE5_ENGAGEMENT.md`.
2. Resolve only conflicts in the owned files above; the revert removes the new helper, test
   and doc files and restores the pre-Phase-05 service/screen behavior.
3. Run `flutter test`, `flutter analyze` and `git diff --check` after reverting.

There are no cache schema changes, migrations or server-side changes to roll back. Prefer
`git revert`; do not force-reset a working tree containing unrelated user changes.
