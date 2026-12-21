# 08 — Submission Safety (Phases 05B.1 + 05B.2A; Phase 05B.2B eligibility note)

Status: **Phase 05B.1 complete and committed** at
`fb501b97f6b2e8314be58b3d0b5b715786ebf6c6` (`fix: add submission safety guards for hostel OTP
and leave`). **Phase 05B.2A (quiz submission safety + shared foundation corrections) complete**
for implementation/automated verification and physical-device preview verification on
2026-12-21, and **committed at `7d3c5dd`** (`fix: add quiz submission safety guards`) on top of
`fb501b9`.
**Phase 05B.2B (student eligibility, feature audit and menu visibility corrections)** is committed
at `9addb80` on top of `7d3c5dd` and complete for automated verification; physical-device
verification is **PENDING** (no device attached at verification time). Phase 05B.2B is **not**
another submission-safety migration: it audits role eligibility, adds the pure visibility policy
and hides confirmed employee/other-role workflows from students. **Attendance rectification
submission migration is excluded** from 05B.2B: its source and service code are preserved, the
student attendance edit-calendar entry/aliases are hidden/blocked for students, and browsing
student attendance makes zero rectification calls. Details:
`09_STUDENT_FEATURE_ELIGIBILITY.md`.
Phase 05B.2C (BackToBasics), 05B.3 (financial), 05B.4 (remaining submission screens) and later
phases are **NOT STARTED**.

Scope executed: reusable per-operation submission guard/outcome foundation (Phase 05B.1) applied
to `HostelScreen` OTP generation and leave application submission; then Phase 05B.2A hardening of
shared outcome classification/sanitization (HTTP 408/409 ambiguity and safe server-text
filtering) and application to `QuizDetailScreen` quiz feedback/answers submission. No other
screen, authentication/session concurrency, HTTP retry engine, cache format, navigation, theme,
dependency, API contract or golden change was made. Phase 05B.2B was a separate authorized
eligibility/visibility correction phase (no submission handler changes): see
`09_STUDENT_FEATURE_ELIGIBILITY.md`. No real OTP, leave application, quiz
submission or rectification request was sent; all verification used synthetic fixtures and fake
transports.

---

## 1. Problem and safety invariants

Before Phase 05B.1 the hostel/OTP handlers could be entered repeatedly while a request was in
flight, exposed raw exception/response text, and treated an unverified leave response as success:

- `_generateOtp()` had no in-flight guard or disabled button; the raw response value could be
  displayed in a SnackBar, and `e.toString()` was shown on failure.
- `_submitLeave()` relied on a UI flag set only after some work, had no handler-level re-entry
  guard, displayed raw `e.toString()` errors, and converted an empty/unknown response into
  `response?.toString() ?? 'Submitted'` or `first.toString()` as success.
- There was no distinction between a confirmed server result, an explicit rejection, an outcome
  that could not be verified after dispatch, and a failure before dispatch; there was no
  deliberate duplicate-risk warning and no read-only recovery path from an uncertain outcome.

The Phase 05B.1 invariants are:

1. **One request per logical operation:** the guard is acquired synchronously in the handler
   before the first `await`, dialog or request; extra taps/re-entrant calls no-op until the
   operation settles. There is no global queue or process-wide submission lock.
2. **No false success:** confirmed success requires an explicit success signal in the response.
   Null/empty/list/malformed/unknown/message-only bodies are uncertain, not success.
3. **No automatic retries:** submission operations are `RequestPolicy.mutation` or
   `RequestPolicy.noRetry`; timeout, lost/ambiguous response, server error and decode errors are
   classified uncertain and never replayed. A user-initiated retry is always deliberate.
4. **Input preservation:** confirmed rejection, uncertain outcome and pre-dispatch failure keep
   the form inputs intact for correction or deliberate retry. Only confirmed success clears the
   leave form.
5. **No duplicate-risk surprise:** resubmitting after an uncertain outcome shows a duplicate-risk
   dialog with Cancel, Check leave history, and Submit anyway. Cancel and history check never
   dispatch a submission.
6. **Safe recovery:** Check leave history is a fresh read-only retrieval of the existing leave
   records; it adds no endpoint, polling, auto-matching or automatic resubmission and never
   permanently locks the form.
7. **Lifecycle/privacy safety:** no `setState`/SnackBar/navigation after dispose, no duplicate or
   stale SnackBars, no raw OTP/payload logs, and no raw exception strings exposed to students.

---

## 2. Architecture (`lib/core/submission/`)

| File | Responsibility |
|---|---|
| `submission_state.dart` | `SubmissionStatus` enum: `idle`, `validating`, `submitting`, `succeeded`, `rejected`, `uncertain`. |
| `submission_controller.dart` | Per-operation `SubmissionController` (`ChangeNotifier`) owning status, settled outcome and a synchronous busy guard; safe disposal/reset/safety release. |
| `submission_outcome.dart` | Immutable `SubmissionOutcome` (`confirmedSuccess`, `confirmedRejection`, `uncertain`, `preDispatchFailure`), student-facing messages, `classifySubmissionResponse()`, `classifySubmissionError()` and the strict quiz-pair helper `classifyQuizSubmissionResponse()`. |

Phase 05B.2A shared foundation corrections:

- `classifySubmissionError()` classifies HTTP **408** and **409** as `uncertain` (no documented
  endpoint evidence proves rejection; the server may already have processed the mutation). Other
  4xx statuses remain confirmed rejections when the body carries only a safe message or fall back
  to the caller's local rejection message. Pre-dispatch authorization/token failures remain
  `preDispatchFailure`; verified 4xx rejections and 5xx/transport ambiguity remain distinct.
- `_safeServerMessage()` now rejects structured JSON/XML/HTML fragments, multiline/control text,
  URLs, emails, sensitive labels (`OTP`, tokens, passwords, bearer/authorization, registration
  number/RegNo, student/user identifiers, mobile/phone, device id, raw payloads, card data),
  long digit runs/phone-like numbers, mixed opaque token strings and technical exception/stack
  diagnostics. Only short, single-line student-safe scalar validation text is retained; otherwise
  callers show their locally controlled fallback/success message. Hostel validation text such as
  `"Invalid leave dates"` is retained, while sensitive/technical server text is never displayed.
- `classifyQuizSubmissionResponse()` treats the documented `{ReturnValue, ReturnValue2}` pair
  conservatively: only explicit success tokens/phrases in `ReturnValue` (or explicit failure
  markers in either field) are classified; empty, message-only, malformed, unknown or arbitrary
  text stays `uncertain`. Success always displays the local quiz message. (The generic
  `classifySubmissionResponse()` keeps its Phase 05B.1 legacy `ReturnValue` compatibility for
  hostel OTP fixtures so existing behavior is preserved.)

Design properties:

- **Per-operation instances.** `HostelScreen` has two independent controllers:
  `_otpController` and `_leaveController`. They do not share state and do not block each other
  (an OTP request does not block leave submission and vice versa).
- **No new dependencies or state framework.** The foundation uses Flutter's
  `ChangeNotifier`/`ValueNotifier`-style class and hand-written controller logic; no provider,
  bloc, riverpod, queue, repository or database was added.
- **Synchronous guard before the first async step.**
  - `beginSubmission()` switches `idle`/settled states to `submitting`, clearing the previous
    outcome, and returns `false` if busy or disposed.
  - `beginValidation()` enters `validating` synchronously while preserving the previous settled
    outcome so validation failure/cancel can restore an uncertain outcome context.
  - `startSubmission()` transitions `validating` -> `submitting` and clears the previous outcome
    only when a new request is actually about to be dispatched.
  - `complete(outcome)` maps the outcome to the final state and releases the guard.
  - `cancelValidation()` restores the pre-validation status/outcome; `release()` is a safety
    release for an unexpectedly still-busy guard; `reset()` returns to `idle`.
  - `run(operation)` is the convenience wrapper for a single guard + operation; unexpected
    exceptions become uncertain and release the guard.
- **Disposal safety.** `dispose()` marks the controller disposed, clears resume state, and
  prevents any later notification or new guard acquisition. `complete()`/`cancelValidation()`/
  `release()`/`reset()` are safe no-ops after disposal. `finally` blocks call `complete()` with an
  uncertain outcome if a guard is unexpectedly still active, so a guard cannot remain permanently
  held.
- **No sensitive persistence/logging.** Controllers store only status/outcome messages in memory;
  no OTP, token, payload or response body is persisted or logged by the foundation.

---

## 3. State transitions

```
idle ──beginValidation()──► validating ──startSubmission()──► submitting
  ▲                             │                                  │
  │ cancelValidation()          │ complete(...)                    │ complete(...)
  └─────────────────────────────┼──────────────────────────────────┤
                                │                                  ├─► succeeded (confirmedSuccess)
                                │                                  ├─► rejected  (confirmedRejection /
                                │                                  │              preDispatchFailure)
                                │                                  └─► uncertain (uncertain)
                                │
idle/succeeded/rejected/uncertain ──beginSubmission()──► submitting (clears prior outcome)
any non-disposed state ──release()/reset()──► idle (their documented semantics)
disposed: all state-changing/notifying methods are safe no-ops; new guards return false
```

Notes:

- `validating` -> `validating` is guarded by `isBusy`; a second `beginValidation()` returns
  `false`.
- `validating` -> `submitting` preserves the validation guard; `startSubmission()` returns
  `false` only if disposed or unexpectedly busy in a non-validating state.
- An exception escaping `run()` (or the screen's `finally` safety path if a guard remains active)
  produces `uncertain`, never success.
- `preDispatchFailure` releases the guard with status `rejected` (retryable) but remains a
  distinct outcome kind from `confirmedRejection`; the leave UI uses this distinction to avoid
  showing the duplicate-risk dialog when no request could have been dispatched.

---

## 4. Outcome classification

### 4.1 Success / rejection / uncertainty from responses

`classifySubmissionResponse(response, successMessage, rejectionFallback, uncertainMessage)`:

| Input shape | Classification | Notes |
|---|---|---|
| `null`, non-`Map`, empty `Map`, empty/unknown list-shaped body | `uncertain` | Lists are only inspected through the legacy `item1` wrapper below when it contains a map. |
| Map (or `item1.first` map) with explicit rejection markers | `confirmedRejection` | See rejection markers below; optional safe scalar message, otherwise `rejectionFallback`. |
| Map (or `item1.first` map) with explicit success markers | `confirmedSuccess` | Uses `successMessage` only; raw values are never displayed. |
| Map with only a message/other unknown fields | `uncertain` | A message-only response (e.g. `{"message":"Request received"}`) is **not** success, including for OTP. |
| Raw scalar response such as `"OK"` or a list of arbitrary values | `uncertain` | No `response?.toString() ?? 'Submitted'` fallback remains. |

Explicit markers accepted by `_hasExplicitSuccess` / `_failureInfo`:

- Success booleans/strings: `success`, `Success`, `IsSuccess`, `isSuccess` equal to `true` or
  string `true`/`1`/`yes`; `status`, `Status`, `Result`, `result` equal to `true` or string
  success token/phrase (`true`, `1`, `yes`, `success`, `successful`, `successfully`,
  `succeeded`, `ok`, `submitted`, `saved`, `accepted`, `done`, `completed`, `applied`, or a
  phrase containing `success`/`submitted successfully`/etc.).
- Legacy `ReturnValue`/`returnValue`: `true`, positive number, or non-empty string that is not a
  failure token/phrase. This accommodates the existing hostel mobileapi response wrapper shape
  while never displaying the value. The quiz-specific helper (Phase 05B.2A) deliberately does
  **not** accept arbitrary non-empty `ReturnValue` strings; it requires an explicit success token
  or success phrase.
- Rejection: non-empty `Error`/`error`/`ErrorMessage`/`errorMessage`/`Fault`/`fault`, false
  success flags, failure `status`/`Result`/`result` tokens/phrases, `ReturnValue` false/`0`/
  failure token/phrase, or a message field containing a failure phrase
  (`fail`, `error`, `invalid`, `reject`, `denied`, `unauthorized`, `expired`, `cannot`,
  `could not`, `unable`, `not allowed`, `already applied`, `already submitted`, `duplicate`,
  `insufficient`).
- Optional rejection message extraction accepts only safe scalar strings/numbers (short,
  non-JSON, non-technical terms filtered); otherwise falls back to the caller's generic
  rejection message.
- `item1` wrapping is preserved for compatibility when its first entry is a map; an uncertain
  nested result does not become success at the outer level.

### 4.2 Transport / exception classification

`classifySubmissionError(error, ...)` maps normalized `ApiException` failures as follows:

| Error condition | Outcome | Student-facing message behavior |
|---|---|---|
| `ApiFailureKind.unauthorized` with local `Not logged in` message, or any failure whose message is `Not logged in` / `Could not obtain mobile API token` | `preDispatchFailure` | Generic "could not request/submit" message; safe retry is allowed (the request was not dispatched). |
| `ApiFailureKind.http` with 4xx status | `confirmedRejection`, except **408/409** which are `uncertain` | Safe scalar message from response body when sanitizer accepts it, otherwise caller fallback; 401 unauthorized/session expiry uses the caller's session-expired message; 408/409 use the caller uncertain message. |
| `ApiFailureKind.http` with 5xx status | `uncertain` | Caller uncertain message; request may have reached the server. |
| `ApiFailureKind.timeout`, `connection`, `unknown`, `cancelled`, `decode` | `uncertain` | Caller uncertain message; no automatic retry. |
| Any non-`ApiException`/unexpected error | `uncertain` | Caller uncertain message; raw exception text never shown. |

`CampusService.generateLeaveOTP()` remains `RequestPolicy.noRetry` (single attempt), and
`CampusService.insertLeaveApplication()` uses the mutation policy (single attempt, POST never
retried). Thus transport retries cannot turn an uncertain outcome into a hidden duplicate.

### 4.3 Documented response-contract limitation

`docs/OFFICIAL_API_INVENTORY.md` documents the leave-application request body
(`POST /api/HL/InsertLeaveApplication`: `fromDate`, `leaveType`, `relativeNo`,
`resonOfLeaving`, `toDate`, `visitPlace`, `address`, `OTP`; dates `yyyy-MM-dd HH:mm`) and lists
`GET /api/HL/GenerateLeaveOTP`, but **does not document verified response shapes for either
endpoint**. No API fields or responses were invented. Classification therefore accepts only
explicit generic success/rejection markers and conservatively marks everything else uncertain.
A real server response that is valid in practice but uses a message-only/unknown shape will show
the uncertain message rather than false success. Before relaxing classification in a future
phase, confirm the response contract from an authoritative source and add tests/fixtures; do
not probe with live student submissions or real OTPs.

For quick quizzes, `docs/OFFICIAL_API_INVENTORY.md` documents only the result wrappers
`{SaveQuickQuizResponseResult: {ReturnValue, ReturnValue2}}` and
`{InsertQuickQuizResponseResult: {ReturnValue, ReturnValue2}}`; the meanings of specific
`ReturnValue`/`ReturnValue2` values and any answers-only continuation semantics are **not
verified**. Phase 05B.2A therefore invents no endpoint, idempotency key or value semantics:
`ReturnValue` requires an explicit success token/phrase, explicit failure markers reject with a
sanitized safe message or local fallback, and everything else (HTTP 200/empty/malformed/unknown/
message-only) is uncertain. A combined attempt sends ratings first and dispatches answers only
after verified rating success. If ratings succeed and the answers stage is rejected, times out or
is otherwise uncertain, the local attempt stage is retained conservatively: selections stay
visible and locked, no automatic resubmission occurs, confirmed ratings are never replayed, and
no unverified answers-only continuation is attempted. Tapping Submit in that partial state only
shows an explicit limitation notice with an existing read-only quiz-status check (and Close).

---

## 5. HostelScreen integration

### 5.1 OTP generation (`_generateOtp`)

- Handler checks `mounted` and calls `_otpController.beginSubmission()` synchronously before the
  request; re-entrant/rapid taps return immediately.
- The OTP `TextButton` is disabled (`onPressed: null`) while busy and shows a compact inline
  progress indicator; it is restored on completion/rejection/uncertainty/disposal safety path.
- `CampusService.generateLeaveOTP()` uses `RequestPolicy.noRetry`; timeout/ambiguous failures
  produce the generic uncertain message:
  `"We couldn't confirm the OTP request. Please check your messages before requesting another OTP."`
  and never auto-retry.
- Success and failure messages are sanitized and generic; raw response values, OTPs, payloads
  and exception strings are never displayed or logged by the screen.

### 5.2 Leave submission (`_submitLeave`)

- Handler captures the previous outcome, checks `mounted`, and calls
  `_leaveController.beginValidation()` synchronously before validation/dialogs/request. The submit
  button is disabled while busy and shows an inline spinner.
- Validation errors release the validation guard and show existing validation SnackBars.
- Validated values are snapshotted into the existing payload contract exactly as before:
  `fromDate`, `leaveType`, `relativeNo`, `resonOfLeaving`, `toDate`, `visitPlace`, `address`,
  `OTP`; dates use the existing `yyyy-MM-dd HH:mm` formatting. Later form edits cannot mutate
  the in-flight payload.
- If the previous settled outcome was uncertain, a deliberate resubmission first opens the
  **"Previous submission unconfirmed"** dialog warning that submitting again may create a
  duplicate, with:
  - **Cancel** — releases the guard, preserves input, makes no request;
  - **Check leave history** — releases validation, preserves input, runs `_checkLeaveHistory()`
    and makes no submission;
  - **Submit anyway** — proceeds with a single deliberate request using the snapshotted form.
  The guard remains held while the dialog is open, so extra Submit taps cannot queue requests.
- `_checkLeaveHistory()` calls the existing read-only
  `_service.fetchLeaveRecords(forceRefresh: true)` (no new endpoint/polling/auto-matching), shows
  the existing Records tab using the tab controller obtained from `_tabsKey` context, and leaves
  the form/outcome intact for returning to Apply. On history-fetch failure it shows a generic
  retry message and does not resubmit.
- Confirmed success clears address/mobile/reason/OTP and date/time selection (preserving the
  selected leave type) and performs a best-effort forced history refresh. Confirmed rejection,
  uncertain outcome and pre-dispatch failure preserve all input and allow correction/retry.
- `_snack()` clears current SnackBars before showing a new one, preventing stale/duplicate
  outcome SnackBars after rapid taps or a later outcome.
- All post-await UI work is guarded by `mounted`; controllers and text controllers are disposed
  in `dispose()`. `_historyChecking` guards repeated Check leave history taps.

### 5.3 QuizDetailScreen integration (Phase 05B.2A)

- `_submit()` reuses a per-screen `SubmissionController` (`beginValidation()` synchronously
  before validation, dialogs or the first `await`); direct re-entry and rapid taps return
  immediately and every path settles `cancelValidation()`/`complete()` (with a `finally`
  uncertain-safety fallback). Submit shows an inline spinner and is disabled while busy; option
  taps are locked while validation/submission/status-check is active or after the attempt
  becomes partial/completed.
- Validation still requires every rating and question to be answered; validation failures show
  the existing local SnackBars, release the guard and make zero requests. Before dispatch the
  handler snapshots the quiz identity fields, selected option ids and per-question
  `timeRemaining` (`> 0 ? value : '0'`, ratings `'0'`) into unmodifiable maps/lists so rebuilds or
  conflicting edits cannot mutate an in-flight payload. Existing request payload contracts in
  `AcademicService.submitQuizRatings`/`submitQuizAnswers` are unchanged; response result fields
  are treated as scalars only (map/list values become empty/uncertain, never success text).
  `_quizCredentials()` resolves `userId`/`token` (and `deviceId`) before building either request
  body and throws the local pre-dispatch `Not logged in` error when credentials are missing, so
  no mutation is dispatched with empty auth fields and the retryable pre-dispatch path is
  preserved end-to-end.
- Ratings-only, questions-only and combined quiz data are supported. Combined sends
  `POST /SaveQuickQuizResponse` first and only sends `POST /InsertQuickQuizResponse` after
  verified rating success; a confirmed rating rejection or uncertain rating outcome stops answer
  dispatch. Request counts remain exactly one per stage per deliberate attempt.
- Local per-attempt stage: `idle` -> `ratingsConfirmed` after verified rating success when
  questions remain -> `completed` on final verified success. Rating success followed by answer
  rejection/timeout/pre-dispatch failure keeps `ratingsConfirmed`, preserves selections and shows
  a sanitized partial-submission message explaining that automatic resubmission is disabled for
  this attempt and a status check is available. Ratings-only confirmed success goes directly to
  `completed`. Completed attempts disable Submit and ignore handler re-entry; partial attempts
  dispatch no mutation when Submit is tapped and show the **"Submission partially completed"**
  notice with Close / Check quiz status. No confirmed rating stage is replayed and no
  answers-only continuation is attempted without verified API semantics.
- First-stage confirmed rejection preserves selections and allows a corrected deliberate retry
  without a duplicate warning. First-stage uncertainty/connection loss/timeout/HTTP 408/409
  preserves selections and shows a local uncertain message; the next Submit opens the
  **"Previous submission unconfirmed"** dialog with Cancel, Check quiz status and Submit anyway.
  Cancel/status-check dispatch no mutation; Submit anyway performs one deliberate snapshotted
  request. Pre-dispatch credential/token failures remain safely retryable without the duplicate
  warning. No automatic retry, replay on auth recovery, or restart on rebuild/navigation occurs.
- Read-only verification uses existing `fetchPendingQuizzes(subject, forceRefresh: true)` and
  `fetchCompletedQuizzes(subject, forceRefresh: true)` (`GetLectureQuizCount` /
  `GetQuickQuizCompletedQuizs`), matched conservatively by quiz id and lecture type. A completed
  list match locks the screen as completed; a pending-only/unknown result states that submission
  is not confirmed and leaves state unchanged; failures show only a local retry message. No new
  endpoint, polling or auto-matching is added.
- Per-question countdown behavior is preserved: timers decrement the first unanswered timed
  question, selection freezes that question's remaining time, and `TimeAllowedInSeconds` parsing
  and `timeRemaining` payloads are unchanged. The timer is cancelled on completion/partial
  settlement, identity change and disposal; it does not tick in non-idle stages.
- Quiz identity is included in load/attempt guards (`didUpdateWidget`/generation checks), so
  replacing the widget with another quiz resets attempts/controllers/timer and ignores stale
  responses. All post-await work is `mounted`/generation-guarded; SnackBars clear stale messages
  before showing a new one. Student-facing errors are local sanitized messages; raw
  `ReturnValue`/`ReturnValue2`, `e.toString()`, sensitive server text and the old
  empty-`Submitted` fallbacks are never displayed. Stage state is in memory per screen instance
  only (no disk persistence, global registry or auto-resume).

---

## 6. Limitations and deferred work

- Phase 05B.1 integrated only `HostelScreen` OTP/leave flows; Phase 05B.2A integrated only
  `QuizDetailScreen`. Attendance rectification, fees, visitor pass, laundry/mess, RMS, feedback,
  BackToBasics and all other screens remain unchanged for explicitly authorized future phases;
  this work does not establish a global submission queue or cross-screen coordinator.
- Response shapes for `GenerateLeaveOTP` and `InsertLeaveApplication` are undocumented in the
  repository's API inventory; conservative classification can label a genuinely successful
  message-only/unknown response as uncertain. No live API probing was performed. Quick-quiz
  result value semantics (`ReturnValue`/`ReturnValue2`) are likewise unverified, so unknown/
  message-only responses remain uncertain.
- Quiz partial recovery is intentionally conservative because answers-only continuation has no
  verified API semantics: after verified rating success plus answer failure, the attempt remains
  locked for further mutations and the user can only run the existing read-only status check.
  Full recovery of an unconfirmed answers stage would require verified server semantics or a
  change confirmed by an authoritative contract; no endpoint or idempotency key was invented.
- Quiz stage/outcome state is held in memory per `QuizDetailScreen` instance (no disk
  persistence, global registry or background queue). Popping the screen or app restart loses the
  local partial/uncertain context; returning to a fresh screen does not automatically resubmit
  and has no retained stage. Automatic resubmission/replay never occurs.
- No explicit idempotency key, server-side duplicate detection, repository or offline queue is
  added (later architecture phases). Uncertain recovery is user-driven only.
- `SubmissionOutcome`/controller state is in-memory only; it is not persisted across screen
  destruction/app restarts. Backgrounding/navigation does not auto-resubmit, and returning to a
  fresh screen has no previous uncertain context.
- Pre-dispatch classification is limited to known local credential/token failures. Other
  programming/unexpected exceptions are conservatively uncertain rather than assumed pre-dispatch.
- HTTP 5xx and post-dispatch cancellation are uncertain at the submission layer; no automatic
  retry or stale-submission fallback is introduced.
- Phase 05B.1 physical-device verification used a debug synthetic preview package, not a
  production release build or live university backend; automated tests cover the deterministic
  classification matrix. Phase 05B.2A's isolated preview APK was also verified on the Xiaomi
  device with fake transport/synthetic quiz scenarios (see §8); no live network call, real
  credential, real quiz, real student data, or production app/data was touched.

---

## 7. Automated test evidence (2026-12-21)

New files:

- `test/submission_controller_test.dart` — 10 unit tests (scenarios 01–10, group A): idle state,
  success transition, validation release, rapid duplicate calls, duplicate before first async
  completion, exception guard release, independent operations, deliberate resubmission after
  rejection, disposal safety, rebuild does not reset in-flight guard.
- `test/hostel_submission_test.dart` — 25 widget tests (scenarios 11–35, groups B–D) using real
  `HostelScreen`/`CampusService`/`AuthService`/`ApiClient`/`CacheService` with a fake Dio
  transport, synthetic credentials/rows, isolated temporary Hive storage and
  `CacheService().debugWriteFault = CacheWriteFault.returnFalse` after cache seeding to keep
  widget-test fake async deterministic:
  - **B. OTP generation (11–16):** ten rapid OTP taps -> one request; button disabled/spinner
    pending; timeout -> uncertain message and single request with no auto-retry; success
    restores button; deliberate subsequent OTP request allowed; raw payload/OTP not rendered.
  - **C. leave application submission (17–26):** double-tap Submit -> one request; direct handler
    re-entry -> one request; validation errors make zero requests; success message shown once
    with form cleared and history refresh; confirmed rejection preserves input and allows
    correction/subsequent request; ambiguous timeout uncertain; lost connection no auto
    resubmit; empty response uncertain; malformed response uncertain; unknown message-only
    response uncertain.
  - **D. recovery, lifecycle and privacy (27–35):** Check leave history makes only a read-only
    record request; failed history lookup never resubmits; navigating away during pending
    submission is lifecycle-safe; rebuild during pending submission does not duplicate; uncertain
    resubmission warns of duplicate risk and Cancel preserves input; deliberate Submit anyway
    sends one resubmission; pre-dispatch failure allows safe retry without duplicate warning;
    Check leave history from duplicate dialog never resubmits; raw server/exception details are
    never exposed or logged.

Test commands and results:

```text
flutter test test/submission_controller_test.dart test/hostel_submission_test.dart
  -> 35 passed / 0 failed / 0 skipped (exit 0)
flutter test
  -> 321 passed / 0 failed / 0 skipped, 21 files (exit 0)
flutter analyze
  -> 348 issues: 0 errors / 25 warnings / 323 info (exit 1 due pre-existing diagnostics)
Targeted existing suites:
  http_retry_policy_test.dart (51) + production_schedule_cache_test.dart (7) +
  offline_schedule_fallback_test.dart (46) -> 104 passed / 0 failed / 0 skipped
```

Baseline before changes: 286 passed / 0 failed / 0 skipped across 19 files; analyzer 0 errors /
25 warnings / 323 info = 348. Both goldens pass unchanged; no golden file was regenerated.

### Phase 05B.2A automated evidence (2026-12-21)

Starting baseline verified at `fb501b97f6b2e8314be58b3d0b5b715786ebf6c6`: tracked tree clean except
existing untracked `LPU+Touch_23.53_APKPure.xapk`, `ai-essay.md`, `prototype/`,
`test/failures/`; `flutter test` **321 passed / 0 failed / 0 skipped** (21 files); `flutter
analyze` **0 errors / 25 warnings / 323 info = 348**.

New/updated tests (+39 total):

- `test/submission_safety_regression_test.dart` — **8 unit tests** (group E): HTTP 408/409
  uncertain not rejection; verified 400/403/404/422 rejection retained; pre-dispatch failures
  distinct/retryable; arbitrary/sensitive server text sanitized/fallback; safe validation text
  retained; failure tokens not displayed; quiz explicit-success/failure/unknown pairs; guard
  release for deliberate retry.
- `test/quiz_submission_test.dart` — **28 widget tests** (groups A–D) using real
  `QuizDetailScreen`/`AcademicService`/`AuthService`/`ApiClient`/`CacheService` with a fake Dio
  transport, synthetic quiz data/credentials and temporary Hive storage:
  - **A (01–05):** ten rapid Submit taps -> exactly one Save and one Insert in order with pending
    controls/options disabled and one SnackBar; direct handler re-entry once; validation zero
    requests and released guard; immutable identity/selections snapshot and timeRemaining
    payload; separate quiz identity/widget replacement ignores stale responses.
  - **B (06–12):** ratings-only (Save only); questions-only (Insert only); combined order/counts;
    confirmed rating rejection stops answers and allows corrected retry; uncertain rating timeout
    stops answers and duplicate-risk dialog Cancel dispatches nothing; rating success then answer
    timeout retains partial stage, preserves selections, shows limitation and never replays
    ratings; answer rejection preserves selections and partial state with no resubmission.
  - **C (13–23):** empty response uncertain; malformed plain response uncertain; message-only
    uncertain; malformed nested result value uncertain; HTTP 409 on ratings uncertain/stops
    answers; HTTP 408 on questions uncertain/single-attempt; connection loss no auto-resubmit;
    401 auth recovery no mutation replay; deliberate Submit anyway sends exactly one new request;
    read-only status check makes no mutations and completed-list match locks completion;
    sensitive raw server text never rendered (also success carries only local message).
  - **D (24–28):** disposal during pending submission safe; navigating away during pending
    submission safe with no second stage; rebuild while pending preserves guard/no duplicate;
    timer countdown freezes on selection, sends per-question remaining time and stops/locks after
    completion; missing stored credentials fail pre-dispatch with zero requests, safe retry and
    no duplicate warning.
- `test/hostel_submission_test.dart` — **3 added widget tests** (36–38): HTTP 409/408 on leave
  submission uncertain/no retry; sensitive rejection text falls back to local message.

Commands/results after changes:

```text
flutter test test/submission_safety_regression_test.dart test/submission_controller_test.dart
  -> 18 passed / 0 failed / 0 skipped (exit 0)
flutter test test/quiz_submission_test.dart
  -> 28 passed / 0 failed / 0 skipped (exit 0)
flutter test test/hostel_submission_test.dart
  -> 28 passed / 0 failed / 0 skipped (exit 0)
flutter test
  -> 360 passed / 0 failed / 0 skipped, 23 files (exit 0)
flutter analyze
  -> 348 issues: 0 errors / 25 warnings / 323 info (exit 1 due pre-existing diagnostics; no new)
git diff --check
  -> exit 0
```

Goldens remain unchanged and pass. Unit tests 234 (+8), widget tests 126 (+31), total 360.
Physical-device preview verification was completed on the unlocked Xiaomi `23027RAD4I` with
isolated package `com.lputouch.lpu_touch_p05b2a`, fake transport and synthetic scenarios; no
Flutter/FATAL exceptions occurred, and preview artifacts were cleaned up (see §8).

### Phase 05B.2B automated evidence (2026-12-21; no submission-handler changes)

Starting baseline at `7d3c5dd`: 360 passed / 0 failed / 0 skipped, 23 files; analyzer 0 errors /
25 warnings / 323 info = 348. Phase 05B.2B added 37 synthetic tests (no live API calls): 28 pure
policy/routing/Quick Access/persisted-prefs tests in `test/feature_eligibility_test.dart` and 9
widget tests in `test/feature_eligibility_widget_test.dart` covering attendance view-only/no
rectification entry or calls, attendance details, feedback ODL absence/no category request,
dashboard/filtered search/Quick Access settings sanitization and cap, router hidden no-ops and
visible route regression. Results:

```text
flutter test
  -> 397 passed / 0 failed / 0 skipped, 25 files (exit 0)
flutter analyze
  -> 346 issues: 0 errors / 23 warnings / 323 info (exit 1 due pre-existing diagnostics; no new)
git diff --check
  -> exit 0
```

The 2 removed warnings are pre-existing `unreachable_switch_case` diagnostics in
`lib/utils/menu_router.dart` eliminated by removing the duplicate `sittingplan` and
`studentedurevolution` alias cases. Existing goldens unchanged and passing. Physical-device
verification is pending; details/rollback are in `09_STUDENT_FEATURE_ELIGIBILITY.md`.

---

## 8. Physical-device verification

### Phase 05B.1 (2026-12-21) — complete

Device: Xiaomi `23027RAD4I` (Android 15 / API 35, serial `ca4e432b`, 1080×2400), unlocked.
Preview package: isolated `com.lputouch.lpu_touch_p05b1` with separate application label/id,
real screens/controllers/services/`ApiClient`/`AuthService`/`CacheService` path, an in-process
fake Dio transport and synthetic credentials/cache rows. **No live network calls, real OTP, real
student data, or real leave submission occurred.** All synthetic inputs are clearly labeled
(`SYN-USER`, synthetic host/phone/address/reason); fake transport logs contain only method/path
and request counters.

Checks performed via adb input + UI hierarchy/screenshot/log inspection:

1. **Bootstrap classification/controller checks:** `P05B1_CONTROLLER_GUARD ok=true executions=1`,
   `P05B1_CONTROLLER_DISPOSE_SAFE ok=true`, and `P05B1_CLASSIFY ok=true` (empty/malformed ->
   uncertain, verified -> success, error -> rejection, timeout -> uncertain, pre-dispatch ->
   preDispatchFailure).
2. **OTP rapid taps:** six rapid Submit OTP taps with a 2.5 s delayed fake response produced
   exactly one `GET /api/HL/GenerateLeaveOTP` (`P05B1_OTP_REQUEST_COUNT=1`); button showed pending
   spinner and the successful OTP message appeared without raw OTP payload.
3. **OTP timeout/uncertain:** a subsequent tap against a synthetic `receiveTimeout` made exactly
   one additional request (`P05B1_OTP_REQUEST_COUNT=2` total), displayed
   `"We couldn't confirm the OTP request. Please check your messages before requesting another OTP."`,
   restored the button, and made no automatic retry.
4. **Leave rapid taps:** with a fully filled synthetic leave form (leave type, from/to dates,
   mobile, address, reason) and a 2.5 s delayed fake `receiveTimeout`, six rapid taps on Submit
   produced exactly one `POST /api/HL/InsertLeaveApplication`
   (`P05B1_LEAVE_REQUEST_COUNT=1`); the uncertain inline/SnackBar message appeared, all form
   fields and dates were preserved, and the button returned to enabled.
5. **Read-only history check:** tapping Check leave history issued only
   `GET /api/HL/GetLeaveRecord` (`P05B1_RECORD_REQUEST_COUNT=1`), switched to Records and showed
   the synthetic Pending record; no leave POST was made. Returning to Apply preserved the form
   and uncertain outcome.
6. **Duplicate-risk and deliberate resubmission:** tapping Submit again opened the
   **"Previous submission unconfirmed"** dialog with Cancel / Check leave history / Submit anyway;
   no request was made while the dialog was open. Cancel made no request and preserved input.
   Repeating and choosing Submit anyway sent exactly one deliberate second fake POST
   (`P05B1_LEAVE_REQUEST_COUNT=2`), showed success, cleared fields/dates, and refreshed history
   (`P05B1_RECORD_REQUEST_COUNT=2`).
7. **Cleanup:** preview package uninstalled (`pm list packages` shows only the real
   `com.lputouch.lpu_touch`), temporary preview directory/artifacts removed, `/sdcard` UI dumps
   removed, and the device's temporary "Install via USB" toggle restored to its original off
   state. The real `com.lputouch.lpu_touch` package/data and real app were never opened or
   submitted. No Flutter/FATAL errors were observed in the checked preview logs.

Evidence notes/screenshots are kept outside the repository under `/tmp/opencode/`
(`p05b1_*.png`, `/tmp/opencode/install_p05b1*.out`); no credentials, tokens, student records or
sensitive screenshots are included in repository documentation.

### Phase 05B.2A (2026-12-21) — complete

Device: Xiaomi `23027RAD4I` (Android 15 / API 35, serial `ca4e432b`, 1080×2400), unlocked by
the owner. Preview package: isolated `com.lputouch.lpu_touch_p05b2a` with separate application
label/id, a fake Dio transport, synthetic credentials and synthetic quiz data with scenario
counters (G=GetQuickQuizQuestions, S=SaveQuickQuizResponse, I=InsertQuickQuizResponse,
L=GetLectureQuizCount, C=GetQuickQuizCompletedQuizs). **No live network call, real credential,
real quiz, or real student data occurred.** Direct `adb install` was still blocked by MIUI
(`INSTALL_FAILED_USER_RESTRICTED`); the preview was installed through the on-device Package
Installer after the owner-authorized MIUI confirmation. No developer/security setting toggles,
credentials, production app or production app data were touched.

Checks performed via adb input + UI hierarchy + logcat:

1. **Combined (QZ1):** one Get request; selecting one rating and one answer then five rapid
   Submit taps produced exactly **G1 S1 I1** — one Save followed by one Insert, in order; the
   pending Submit was disabled/spinner and success showed `Quiz submitted successfully.`.
2. **Ratings-only (QZ2):** `Questions (0)`; a double Submit tap produced exactly **G1 S1 I0** —
   one Save, no Insert; `Quiz feedback submitted successfully.` shown.
3. **Partial uncertainty (QZ3, Save success then synthetic Insert timeout):** **G1 S1 I1**;
   selections were preserved, the partial notice was shown, and Submit opened **"Submission
   partially completed"** (`Close` / `Check quiz status`) with no additional Save/Insert.
   Tapping `Check quiz status` issued only the existing read-only pending and completed list
   reads (**L1 C1**) with no mutation replay; repeating Submit showed the same partial dialog
   and counts remained **G1 S1 I1 L1 C1**.
4. **Pending navigation (QZ4, 3 s delayed Save):** pending Submit had no text/desc and
   `enabled=false` with spinner; pressing back during the pending request returned to the hub
   with **G1 S1 I0**, so Save settled after disposal without dispatching the second-stage Insert
   and without post-dispose errors. No Flutter/FATAL exceptions appeared in logcat.
5. **Cleanup:** preview package uninstalled (`pm list packages` shows only the real
   `com.lputouch.lpu_touch`), preview APK/UI dumps removed from `/sdcard`, and
   `/tmp/opencode/p05b2a_preview` removed. The real app/data was never opened and remains
   untouched. Synthetic verification notes are kept outside the repository at
   `/tmp/opencode/p05b2a_device_verified.txt`; no credentials, tokens, student records or
   sensitive screenshots are included in repository documentation.

### Phase 05B.2B (2026-12-21) — PENDING

`adb devices -l` returned no attached devices at verification time, so no Phase 05B.2B preview
was installed or run. Production `com.lputouch.lpu_touch` and its data were not touched; no
preview package remains installed. Verification checklist for when the Xiaomi `23027RAD4I`
(`ca4e432b`) is attached is in `09_STUDENT_FEATURE_ELIGIBILITY.md` §5 (isolated package, fake
transport, synthetic fixtures, cleanup, no real data/network).

---

## 9. Rollback

Phase 05B.1 is committed at `fb501b97f6b2e8314be58b3d0b5b715786ebf6c6` (on top of Phase 05A
commit `4435c5a99f90ffd2c0f8b4ba582fad7a27eac69a`). Phase 05B.2A is committed at `7d3c5dd`
(`fix: add quiz submission safety guards`) on top of `fb501b9`. Phase 05B.2B is committed at
`9addb80` on top of `7d3c5dd`.

Phase 05B.2A rollback (no dependency, schema, cache format, API contract, navigation, theme or
golden change; no data migration or device cleanup beyond the preview already removed):

- Restore `lib/core/submission/submission_outcome.dart` to `fb501b9` (or reverse its sanitizer,
  408/409 uncertainty and quiz-pair helper diff).
- Restore `lib/screens/quiz_screen.dart` and `lib/services/academic_service.dart` to `fb501b9`.
- Delete `test/quiz_submission_test.dart` and `test/submission_safety_regression_test.dart`;
  restore `test/hostel_submission_test.dart` to `fb501b9` (removing tests 36–38).
- Revert the Phase 05B.2A documentation sections; preserve unrelated untracked files in the
  working tree. Do not reset/clean the branch.

Historical Phase 05B.1 rollback (if reverting the committed phase itself): restore
`lib/screens/hostel_screen.dart` from `4435c5a`, delete `lib/core/submission/`,
`test/submission_controller_test.dart`, `test/hostel_submission_test.dart` and revert its doc
sections.

Phase 05B.2B rollback (eligibility/visibility only, no submission foundation touched): reverting
commit `9addb80` (on top of `7d3c5dd`), restore `lib/utils/menu_router.dart`, `lib/screens/attendance_screen.dart`,
`lib/screens/feedback_screen.dart`, `lib/services/quick_access_service.dart`,
`lib/widgets/liquid_search_overlay.dart`, `test/menu_router_test.dart` and
`test/menu_router_phase_g_test.dart`; delete `lib/utils/feature_eligibility.dart`,
`test/feature_eligibility_test.dart`, `test/feature_eligibility_widget_test.dart` and
`09_STUDENT_FEATURE_ELIGIBILITY.md`; revert the Phase 05B.2B doc sections. Preserve unrelated
untracked files; do not reset/clean.

---

## 10. Migration checklist for remaining Phase 05B.2C–05B.4

Status: **05B.2A (QuizDetailScreen) COMPLETE for implementation/automated + physical-device
preview verification and committed at `7d3c5dd` · 05B.2B complete for eligibility/visibility
automated verification (physical-device verification pending; not a submission migration;
attendance rectification migration excluded with source/service preserved and hidden from
students) · remaining 05B.2C (BackToBasics), 05B.3 (financial) and 05B.4 NOT STARTED.**
Do not begin any remaining subphase without explicit instruction; use the same checklist
independently for each assigned screen/operation. Do not infer screen assignments from this
document.

Per-operation migration steps:

- [ ] Audit the target screen handler and service method; confirm the HTTP layer already uses
      the Phase 05A policy (`mutation` for POST/side effects, `noRetry` for side-effecting GET;
      never `safeRead` for a mutation). Do not change HTTP retry/caching/auth engine behavior in
      05B follow-ups.
- [ ] Identify the exact user-triggered operation(s), validation boundary, payload snapshot and
      date/number formatting; preserve existing request fields and contract.
- [ ] Add one `SubmissionController` per operation (no global queue); acquire the guard
      synchronously in the handler **before** validation/dialogs/first `await`. Remove reliance
      on UI-only flags as the sole guard.
- [ ] Disable the action button (or otherwise prevent re-entry) while busy, show a compact
      loading indicator, and restore state on success/rejection/uncertain/pre-dispatch failure.
- [ ] Snapshot validated inputs before dispatch so edits during flight cannot mutate the payload.
- [ ] Classify responses with `classifySubmissionResponse`: explicit verified success only;
      explicit rejection with safe/generic message; empty/malformed/unknown/message-only ->
      uncertain. Never fall back to `response.toString()` / `'Submitted'` / raw payloads.
- [ ] Classify errors with `classifySubmissionError`: pre-dispatch failures allow safe retry;
      ambiguous timeout/connection/unknown/5xx/decode/cancellation -> uncertain with no automatic
      retry; rejections preserve editable input.
- [ ] Preserve form input on rejection/uncertain/pre-dispatch failure; clear only on confirmed
      success if that matches the flow. Show generic sanitized messages and never raw exception,
      token, OTP, payload or student data.
- [ ] For uncertain outcomes, add a deliberate duplicate-risk confirmation before any
      resubmission, plus a read-only check/recovery action only if an existing read endpoint is
      available (no new endpoint/polling/auto-matching/permanent lockout).
- [ ] Use `mounted`/disposal guards after every `await`; dispose controllers; prevent duplicate/
      stale SnackBars and navigation after disposal; never auto-resubmit on navigation, rebuild,
      lifecycle resume or auth recovery.
- [ ] Add synthetic tests (controller/unit + widget/real production path where practical) for
      rapid consecutive taps without rebuild, disabled/loading state, validation no-request,
      success/rejection/uncertain/pre-dispatch outcomes, no auto-retry, resubmission warning,
      read-only recovery, disposal/rebuild/navigation and privacy/log hygiene. Keep goldens
      unchanged unless intentionally authorized.
- [ ] Run targeted tests, full `flutter test`, `flutter analyze`, compare against the recorded
      baseline and update `PROJECT_PROGRESS.md`, `02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`
      and this document. If a physical Android device is available, verify with an isolated
      temporary preview package + fake transport + synthetic data and clean up completely.

Known untouched submission areas for future authorized auditing (not an assignment): fee
extension/undertaking, mess/laundry, RMS, visitor pass, BackToBasics, feedback and other
form/action screens. Quiz (`QuizDetailScreen`) was addressed in Phase 05B.2A. Attendance
rectification submission migration is **excluded** by the authorized Phase 05B.2B scope:
`AttendanceRectificationScreen`/its service remain preserved in code, are hidden from student
navigation/search/Quick Access/routing, and student attendance browsing issues zero rectification
requests; no rectification payload or endpoint contract was changed.
