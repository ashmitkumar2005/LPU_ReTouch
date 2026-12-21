# 08 — Submission Safety (Phase 05B.1)

Status: **Phase 05B.1 complete** (submission safety foundation + hostel/OTP integration;
automated verification and physical-device preview verification completed 2026-12-21).
Uncommitted on branch `main` on top of commit
`4435c5a99f90ffd2c0f8b4ba582fad7a27eac69a` (Phase 05A). Phase 05B.2–05B.4 are **NOT STARTED**.

Scope executed: reusable per-operation submission guard/outcome foundation and its application
to `HostelScreen` OTP generation and leave application submission. No other screen, quiz,
attendance, fee, authentication/session concurrency, HTTP retry engine, cache format, navigation,
theme, dependency, API contract or golden change was made. No real OTP or leave application was
sent; all verification used synthetic fixtures and fake transports.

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
| `submission_outcome.dart` | Immutable `SubmissionOutcome` (`confirmedSuccess`, `confirmedRejection`, `uncertain`, `preDispatchFailure`), student-facing messages, `classifySubmissionResponse()` and `classifySubmissionError()`. |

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
  failure token/phrase. This accommodates the existing mobileapi response wrapper shape while
  never displaying the value.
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
| `ApiFailureKind.http` with 4xx status | `confirmedRejection` | Safe scalar message from response body when available, otherwise caller fallback; 401 unauthorized/session expiry uses the caller's session-expired message. |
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

---

## 6. Limitations and deferred work

- Only `HostelScreen` OTP/leave flows are integrated. Quiz, attendance rectification, fees,
  visitor pass, laundry/mess, RMS, feedback, BackToBasics and all other screens are unchanged and
  remain for explicitly authorized future phases; this phase does not establish a global
  submission queue or cross-screen coordinator.
- Response shapes for `GenerateLeaveOTP` and `InsertLeaveApplication` are undocumented in the
  repository's API inventory; conservative classification can label a genuinely successful
  message-only/unknown response as uncertain. No live API probing was performed.
- No explicit idempotency key, server-side duplicate detection, repository or offline queue is
  added (later architecture phases). Uncertain recovery is user-driven only.
- `SubmissionOutcome`/controller state is in-memory only; it is not persisted across screen
  destruction/app restarts. Backgrounding/navigation does not auto-resubmit, and returning to a
  fresh screen has no previous uncertain context.
- Pre-dispatch classification is limited to known local credential/token failures. Other
  programming/unexpected exceptions are conservatively uncertain rather than assumed pre-dispatch.
- HTTP 5xx and post-dispatch cancellation are uncertain at the submission layer; no automatic
  retry or stale-submission fallback is introduced.
- Physical-device verification used a debug synthetic preview package, not a production release
  build or live university backend; automated tests cover the deterministic classification
  matrix.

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

---

## 8. Physical-device verification (2026-12-21) — complete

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

---

## 9. Rollback

All Phase 05B.1 changes are uncommitted on top of `4435c5a99f90ffd2c0f8b4ba582fad7a27eac69a`:

- Restore `lib/screens/hostel_screen.dart` to `HEAD` (or reverse its Phase 05B.1 diff).
- Delete `lib/core/submission/` (`submission_state.dart`, `submission_controller.dart`,
  `submission_outcome.dart`).
- Delete `test/submission_controller_test.dart` and `test/hostel_submission_test.dart`.
- Revert the Phase 05B.1 doc sections or delete `docs/engineering/08_SUBMISSION_SAFETY.md`.

No dependency, schema, cache format, API contract, navigation, theme or golden change is
involved; rollback requires no data migration or device cleanup beyond the preview package
(already uninstalled). Preserve unrelated untracked files in the working tree.

---

## 10. Migration checklist for Phase 05B.2 / 05B.3 / 05B.4

Status: **05B.2 NOT STARTED · 05B.3 NOT STARTED · 05B.4 NOT STARTED.** Do not begin any
subphase without explicit instruction; use the same checklist independently for each assigned
screen/operation. Do not infer screen assignments from this document.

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

Known untouched submission areas for future authorized auditing (not an assignment): quiz,
attendance rectification, fee extension/undertaking, mess/laundry, RMS, visitor pass,
BackToBasics, feedback and other form/action screens.
