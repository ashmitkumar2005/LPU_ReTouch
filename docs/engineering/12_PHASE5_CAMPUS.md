# 12 — Phase 05B.4 Campus Service Submission Safety

Status: **Phase 05B.4 implementation and automated verification COMPLETE** on branch
`phase5-campus`, starting commit `89c8b9d8f92c8ad4619f7bfa6acc412c591a6854` (`docs: record
Phase 05B.2B commit status`); physical-device verification **NOT PERFORMED**. Committed as
`fix: harden campus bookings cancellations and mess submissions` on top of the starting
commit. Not pushed or merged.

Source state at start: clean tracked tree at `89c8b9d8f92c8ad4619f7bfa6acc412c591a6854`;
baseline `flutter test` **397 passed / 0 failed / 0 skipped** across **25 files**;
`flutter analyze` **0 errors / 23 warnings / 323 info = 346**.

## 1. Scope and files

Owned application/config files changed:

- `lib/screens/doctor_screen.dart` — appointment booking, slot loading, appointment history.
- `lib/screens/visitor_pass_screen.dart` — visitor gate-pass creation/cancellation, pass list.
- `lib/screens/mess_laundry_screen.dart` — manual mess/QR scan submission, laundry save/cancel,
  mess/laundry history and lists.
- `lib/core/submission/campus/campus_submission_support.dart` (**new**) — narrow campus-specific
  messages, strict response classifiers, error-mapping wrapper, record-id helpers, laundry
  payload builder and scan fingerprint helper.

New tests/helpers:

- `test/phase5_campus_harness.dart` — shared fake transport/cache/credential/UI harness.
- `test/phase5_campus_support_test.dart` — 14 unit tests.
- `test/phase5_campus_doctor_test.dart` — 10 widget tests.
- `test/phase5_campus_visitor_test.dart` — 9 widget tests.
- `test/phase5_campus_laundry_test.dart` — 8 widget tests.
- `test/phase5_campus_mess_test.dart` — 6 widget tests.

Read-only and untouched: `lib/services/campus_service.dart` (existing contracts reused without
modification), `lib/core/submission/submission_controller.dart`,
`lib/core/submission/submission_outcome.dart`, API clients/auth/cache/menu routing, shared
theme/widgets, other existing tests and docs, `pubspec.*` (no new dependencies). No raw server
payload, QR value, token, student credential or identifier is logged or persisted by the new
logic.

## 2. Mutation inventory

| Flow | Existing request contract | Request payload |
|---|---|---|
| Book appointment | `POST /SaveAppointment` | Existing `CampusService.saveAppointment`: `{AccessToken, deviceId, LoginName, Name, DoctorName, SelectedDate (M-D-YYYY), DoctorId, SelectedSlot, Description}` |
| Create visitor pass | `POST /SaveVisitorGatePassRequest` | Existing visitor body map including `{AccessToken, deviceId, LoginID, ScheduledDate (yyyy-MM-dd), ScheduledTime (HH:mm), ValidUpTo (yyyy-MM-dd), SubCategoryId, VisitorName, ... UserType: "S"}` |
| Cancel visitor pass | `POST /UpdateVisitorPass` | Existing `{AccessToken, deviceId, LoginName, VisitorID, Action: "C"}` |
| Save laundry | `POST /api/Vendor/SaveLaundry` | Existing `{deviceId, items: [{itemId, itemCount}]}` |
| Cancel laundry | `POST /api/Vendor/CancelLaundry` | Existing `{Id, Remarks: "Cancelled from LPU ReTouch"}` |
| Mess scan | `POST /api/Mess/MessResponseQR` | Existing `{MealName, MessName, DeviceId}` |

Read-only verification/lookup calls remain existing endpoints: `/GetDoctorData`,
`/GetScheduleAppointment` (via `AcademicService.fetchScheduleAppointments`), `/GetVisitorPassListing`,
`/api/Mess/Log`, `/api/Vendor/StudentLaundryList`, `/GetDoctors`, `/GetVisitorPassCategory`,
`/GetVisitorPassSubCategory`, `/api/Vendor/GetLaundryItem`, `/api/Mess/GetMeals`. No endpoint,
field, query format or date format was invented or changed. No production network calls are
made by tests.

## 3. Shared campus support (`campus_submission_support.dart`)

- **Controlled local messages:** `CampusSubmissionMessages` supplies sanitized success,
  rejection, uncertain, sign-in and refresh messages per workflow; server text/exception text is
  never rendered directly.
- **Strict response classification:** every classifier delegates rejection detection to the
  existing shared `classifySubmissionResponse`/`classifySubmissionError` semantics and requires
  documented evidence before confirming success. HTTP 200 alone, a non-empty message, a non-null
  object, an unknown/default result or an empty body is **never** success.
  - Appointment (`SaveAppointmentResult.ReturnValue`) and visitor cancellation
    (`UpdateVisitorPassResult.ReturnValue`): only explicit boolean/number/success-token/phrase
    values confirm; arbitrary strings/message-only/unknown wrappers remain uncertain.
  - Visitor creation (undocumented response shape): only explicit strict success markers
    (`success`/`IsSuccess` true, `status`/`Result` explicit success token or phrase) confirm.
  - Laundry save (`item1` rows): confirmed only by at least one row with non-empty documented
    `qrCodeString`; message-only rows or empty/unknown bodies remain uncertain; explicit row
    rejection still wins.
  - Laundry cancel (undocumented shape): only explicit strict success markers confirm.
  - Mess scan (`item1` rows): confirmed only by at least one row carrying the documented
    `mealDate` or `mealTime`; message-only/empty/unknown bodies remain uncertain; explicit row
    rejection wins.
- **Error mapping:** `classifyCampusSubmissionError` preserves shared pre-dispatch vs confirmed
  rejection vs uncertain distinctions (timeout/connection/5xx/408/409/unknown/auth-recovery
  ambiguity -> uncertain; local missing credentials/token -> pre-dispatch; verified 4xx ->
  rejection) and local fallback messages.
- **Identity helpers:** `visitorPassRecordId` and `laundryRecordId` preserve existing key
  lookup order; `isVisitorPassCancelled` treats only a definite cancelled value as evidence.
- **Laundry input builder:** `buildLaundryItems` trims item IDs/quantities, preserves existing
  skipping of empty/`0`, rejects non-integer/negative/non-positive explicit quantities, and
  returns an immutable list/map snapshot; it enforces the existing "Please provide quantity."
  / per-item valid-quantity rules without dispatching a request.
- **Scan fingerprint:** `messScanFingerprint` is a stable in-memory FNV-style fingerprint plus
  length; the raw QR/scanner string is not stored in fingerprint state.

## 4. Screen safeguards

Common protections reused from `SubmissionController` across all flows:

- Synchronous `beginValidation()` guard before validation, dialogs and any async work; direct
  handler re-entry, rapid/double taps and callback re-entry cannot dispatch duplicates.
- Immutable payload/selection snapshots captured before async boundaries; editing pending UI
  fields cannot change the in-flight request.
- `startSubmission()` before dispatch; pending submit/action controls are disabled and show
  progress via `ListenableBuilder`; `complete(outcome)` records the settled outcome.
- Disposal-safe `mounted` checks and controller disposal; in-flight completions after widget
  disposal or screen rebuild do not navigate, show dialogs/SnackBars or replay requests.
- No automatic retry/replay on timeout, connection loss, uncertain response, auth/session
  recovery, rebuild or resume. Existing HTTP policy already forbids retrying mutations.
- Sanitized/local messages only; `clearSnackBars()` avoids stacked duplicate SnackBars where
  used; dialogs are shown once and cancelled safely.
- Form values/selections are preserved on rejection and uncertainty; mutations clear state only
  after documented confirmed success.

### Doctor (`doctor_screen.dart`)

- Per-screen booking `SubmissionController`; slot responsiveness is scoped to the sheet keyed by
  doctor ID (`ValueKey('doctor-sheet-$doctorId')`) and a per-sheet slot request generation
  ignores delayed/stale slot responses when the date changes.
- Booking validates doctor ID/name/date/slot before dialog/dispatch; missing credentials/token
  fails pre-dispatch with zero requests and a local sign-in message.
- Captures doctor/date/slot/description into the confirmed dialog and immutable request snapshot;
  repeated dialog submit taps are blocked while pending; description controller is disposed.
- Duplicate-risk handling after an uncertain prior outcome shows **"Previous booking
  unconfirmed"** (Cancel / Check appointments / Book anyway). Cancel sends nothing; Check
  appointments performs read-only `AcademicService().fetchScheduleAppointments` and never
  auto-books a replacement slot.
- Confirmed success refreshes doctor availability (`_reloadSlots`); confirmed rejection or
  uncertainty shows a controlled local message and preserves the sheet.
- Appointment history load ignores stale generations and uses only mounted-safe updates.

### Visitor gate pass (`visitor_pass_screen.dart`)

- Creation sheet has its own `SubmissionController`; cancellation uses per-record controllers
  keyed by resolved record ID (`Map<String, SubmissionController>`), created on demand and all
  disposed with the screen. A missing record ID or already-cancelled record sends nothing.
- Creation validates required name/phone, selected category/sub-category and purpose before
  dispatch; preserves all form fields/date/time/selections on rejection and uncertainty.
- Cancellation always requires explicit confirmation (**"Cancel gate pass?"** No/Yes); choosing
  No sends zero requests. Cancellation captures the record ID before async work and re-checks
  `ApiClient().token`/`userId` after confirmation so missing credentials fail pre-dispatch with
  zero requests. Other record cancel buttons remain independently guarded.
- Uncertain creation triggers **"Previous gate pass unconfirmed"** (Cancel / Check gate passes /
  Submit anyway); uncertain cancellation triggers **"Previous cancellation unconfirmed"**
  (No / Check gate passes / Cancel anyway). "Check" performs only read-only
  `fetchVisitorPasses(forceRefresh: true)` and never mutates; no cancellation is declared without
  verified `IsCancelled` evidence from refreshed history.
- Confirmed success closes the creation sheet and refreshes lists; cancellation success reloads
  the pass list. Stale list/subcategory responses are ignored via generation/request counters;
  failed partial loads preserve existing loaded lists.

### Laundry (`mess_laundry_screen.dart`)

- Create sheet uses a dedicated `SubmissionController`; cancellation uses per-record controllers
  keyed by resolved laundry record ID, all disposed with the screen; temp quantity
  `TextEditingController`s are disposed with the sheet.
- `saveLaundry` snapshot is built from trimmed quantities before dialog/dispatch using
  `buildLaundryItems` (empty/`0` skipped, invalid/negative/non-integer rejected locally, all
  empty/zero -> `"Please provide quantity."` with zero requests). Pending quantity edits cannot
  mutate the in-flight payload; selections/quantities are preserved on rejection and
  uncertainty.
- Confirmed success closes the sheet and force-refreshes laundry history/lists via the parent;
  only confirmed success clears/closes. Failed refresh after a confirmed success/cancel shows a
  local refresh message and never re-sends the mutation.
- Cancellation keeps the existing confirmation dialog (**"Cancel laundry?"** No/Yes, zero
  requests on No). Uncertain save uses **"Previous laundry request unconfirmed"** (Cancel / Check
  laundry history / Submit anyway); uncertain cancel uses **"Previous cancellation
  unconfirmed"** (No / Check laundry / Cancel anyway). "Check" is read-only
  `fetchLaundryRecords(forceRefresh: true)` and never declares cancellation.
- Stale load generations ignored; failed refresh preserves current lists.

### Mess scan (`mess_laundry_screen.dart`)

- The existing screen is a manual text input (`Mess name / QR value`), not a camera scanner;
  no scanner/permission/camera dependency was added.
- `_messController` synchronously guards submission; empty input and missing meal validate
  locally with zero requests; existing meal default/options and payload remain unchanged.
  Scan and meal selection are snapshotted before async work; pending edits cannot change the
  in-flight payload.
- The field value is preserved on rejection/uncertainty. Raw QR/meal IDs/student data from the
  response are never placed in UI or logs; only the local success/rejection/uncertain message
  is shown.
- Uncertain outcome shows **"Previous scan unconfirmed"** when the same scan fingerprint is
  attempted again after uncertainty (Cancel / Check mess history / Scan anyway). Cancel sends
  nothing; Check mess history is read-only `fetchMessHistory(forceRefresh: true)` and keeps the
  input; Scan anyway is a deliberate new request. A different scan is not blocked as a
  duplicate; after confirmed success or rejection the same scan is allowed again (no permanent
  suppression, no arbitrary debounce). No automatic resend occurs on timeout/connection loss,
  auth recovery, rebuild, resume or failed history refresh.
- Confirmed success refreshes mess history read-only as a best-effort follow-up; failure of that
  refresh never re-sends the scan. Controller is disposed with the screen.

## 5. Tests and verification

Commands executed after final edits (offline; fake Dio transport and synthetic fixtures only,
no production API access, no device testing):

- `flutter test` — **444 passed / 0 failed / 0 skipped**, **30 test files** (+47 tests, +5 test
  files; new harness helper file additional). Both existing goldens unchanged and passing.
- Targeted files run individually:
  - `test/phase5_campus_support_test.dart`: 14 passed (classifier success/rejection/unknown/
    message-only/error mapping, record ID order, cancelled evidence, laundry quantity rules,
    fingerprint stability/privacy).
  - `test/phase5_campus_doctor_test.dart`: 10 passed (rapid/direct re-entry, documented payload/
    date/slot refresh, invalid zero-request input, pending disabled/immutable snapshot,
    confirmed rejection retry, uncertain warning/read-only appointment check/Book anyway,
    timeout/connection no retry, pre-dispatch missing auth zero requests, stale slot response,
    disposal safety).
  - `test/phase5_campus_visitor_test.dart`: 9 passed (creation payload/formats/success,
    validation zero requests, duplicate taps/pending/confirmed rejection, uncertain create
    warning/Cancel/read-only Check/Submit anyway, missing `lpu_userId`, cancel confirmation/
    per-record isolation/payload, cancel uncertainty/read-only verified evidence/No/Cancel
    anyway, already-cancelled no-op, cancel missing credentials and disposal).
  - `test/phase5_campus_laundry_test.dart`: 8 passed (snapshot/trim/skip/confirmed success,
    existing quantity validation rules, duplicate taps/confirmed rejection/pending snapshot,
    uncertain no auto-retry/warning/Cancel/read-only Check/Submit anyway, cancel confirmation/
    per-record guards/payload, cancel uncertainty/read-only check/failed refresh after
    confirmed cancel, missing-token pre-dispatch/safe retry, disposal safety).
  - `test/phase5_campus_mess_test.dart`: 6 passed (payload/non-empty evidence/private response
    never rendered/failed refresh no resend, empty local validation, duplicate callbacks and
    pending snapshot/confirmed rejection, uncertain same-scan warning/Cancel/read-only Check/
    Scan anyway/different scan allowed/after-success not suppressed, missing-token pre-dispatch
    and safe retry, rebuild/disposal safety).
- `flutter analyze` — **0 errors / 23 warnings / 307 info = 330** (baseline 346: warnings
  unchanged; 16 fewer info diagnostics from cleanup; no new diagnostics in changed/added files).
- `git diff --check` — clean.

Prior regression suites (hostel OTP/leave, HTTP retry policy, quiz submission, cache and
eligibility tests) remain passing in the full suite. No real student data, credentials, tokens
or network traffic were used.

## 6. Limitations and integration notes

- Safety state (`SubmissionController` outcomes and uncertain context) is in-memory per mounted
  screen/sheet instance. Popping/reopening a screen or app restart loses local uncertain/duplicate
  context; no request is auto-replayed, but the app cannot prove a prior ambiguous server-side
  result without the read-only history check/backend idempotency.
- Server response shapes for `/SaveVisitorGatePassRequest`, `/api/Vendor/CancelLaundry` and the
  exact `ReturnValue` semantics for appointment/visitor cancellation are not fully documented;
  conservative classification marks ambiguous/message-only/default responses uncertain rather
  than success. History verification is read-only evidence only (presence/`IsCancelled`); it does
  not itself cancel/rebook or guarantee server state beyond returned rows.
- Mess scanning remains manual text input; no camera/QR scanner was added or invented.
- No server payload/contract changes, idempotency keys, global deduplication registry, timers,
  polling, local persistence of scan codes or new dependencies were introduced.
- Physical-device verification remains pending (not performed for this phase). AGENTS asks
  for `PROJECT_PROGRESS.md`, issue register and test baseline updates on completion; this phase's
  explicit file scope limits documentation to this new file, so those shared docs remain
  unmodified and can be updated in a follow-up if authorized.

## 7. Rollback

On top of commit `89c8b9d8f92c8ad4619f7bfa6acc412c591a6854`, revert the Phase 05B.4 commit (or
manually restore `lib/screens/doctor_screen.dart`,
`lib/screens/visitor_pass_screen.dart`, `lib/screens/mess_laundry_screen.dart` to the starting
commit, delete `lib/core/submission/campus/campus_submission_support.dart`, the six
`test/phase5_campus_*.dart` files and this document). `lib/services/campus_service.dart` and all
shared submission/API/auth/cache infrastructure were untouched and need no rollback. Preserve
unrelated untracked files; do not reset/clean.
