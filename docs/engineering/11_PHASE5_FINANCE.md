# 11 — Financial Submission Safety and Fee Workflow Reliability (Phase 05B.3)

Status: **Phase 05B.3 complete for implementation + automated verification; physical-device
verification pending (no Android device attached at verification time).**
Branch `phase5-finance`, starting commit
`89c8b9d8f92c8ad4619f7bfa6acc412c591a6854` (`docs: record Phase 05B.2B commit status`).
Local commit message requested: `fix: prevent duplicate financial submissions and unsafe payment
retries`.

Scope is limited to the owned finance files and new finance safety helpers/tests:

- `lib/core/submission/finance/finance_safety.dart` (new)
- `lib/services/fee_service.dart`
- `lib/screens/fees_screen.dart`
- `lib/screens/fee_extension_screen.dart`
- `lib/screens/fee_undertaking_screen.dart`
- `lib/screens/continue_fee_screen.dart`
- `test/phase5_finance_safety_test.dart` (new)
- `test/phase5_finance_undertaking_test.dart` (new)
- `test/phase5_finance_extension_test.dart` (new)
- `test/phase5_finance_continue_fee_test.dart` (new)
- `test/phase5_finance_fees_screen_test.dart` (new)
- `docs/engineering/11_PHASE5_FINANCE.md` (this file)

Shared submission infrastructure (`lib/core/submission/*`, except the new finance helper
directory), API clients, auth, routing, other agents' screens, dependencies, and existing tests
were not modified.

---

## 1. Baseline and contract preservation

Verified before implementation:

- Branch `phase5-finance`, clean tree at `89c8b9d`.
- `test/http_retry_policy_test.dart` already asserted `RequestPolicy.noRetry` for financial
  mutations and the side-effecting `GetDEPaymentLink` GET.
- ODL-only Continue Fee routing was already enforced by Phase 05B.2B and remains untouched
  (`Continue Fee` / `ContinueFee` resolve to `null` for regular students and to
  `ContinueFeeScreen` for `feeRole == FeatureRole.odl`).

Preserved API contracts:

- `POST /api/Student/SaveFeeConsent` body `{feePayDate, feeBalance}`.
- `POST /api/Student/FeeUndertaking` body `{FeeBalance, Remarks}`.
- `POST /api/FeeExt/SaveStudentFeeExtension` body
  `{RegNo, FeeExtDate, FeeAccountCode, TermID, Reason, Category}` (exact keys and insertion
  order).
- `POST /api/FeeExt/UpdateStudentFeeExtensionConsent` body `{FeeExtensionID}`.
- `POST https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee` body `{regno}`.
- `GET .../DEApp/GetDEPaymentLink` query order
  `RegistrationNumber, StudentName, Email, Mobile, caTotalFee, frmcontinuefee_Session`.
- Existing amount calculation/formatting (`computedTotalFee.toString()` continues to yield
  `'1250.0'` for 1000+200+50), dates, registration identifiers, consent/undertaking wording,
  eligibility checks, and legacy parsing behavior are unchanged.

Legacy service compatibility:

- `FeeService.saveFeeConsent()` and `FeeService.submitFeeUndertaking()` remain `Future<String>`
  wrappers returning the existing `message`/`'Submitted'` behavior for existing callers/tests.
- New `saveFeeConsentRaw()` and `submitFeeUndertakingRaw()` expose the raw response to the
  safety-classified screen flows so an undocumented message-only response can never be mistaken
  for verified success.
- `saveFeeConsentRaw()` triggers best-effort fee-balance cache invalidation after the mutation;
  invalidation runs without blocking the classified result and failures cannot change the
  outcome.

---

## 2. Shared finance safety helpers

`lib/core/submission/finance/finance_safety.dart` centralizes:

- Local, sanitized student-facing messages for consent, undertaking, fee extension, extension
  consent, auth/pre-dispatch failure and payment-link outcomes. No server message, exception,
  URL, token, registration number or payload is interpolated into these strings.
- Wrappers over the existing `classifySubmissionResponse` / `classifySubmissionError`
  classifiers (no new submission framework, no new outcome semantics).
- `PaymentLinkLauncher` typedef and default `launchExternalPaymentLink` using
  `launchUrl(uri, mode: LaunchMode.externalApplication)`.
- `parseSafePaymentLinkUri()`: accepts only absolute `http`/`https` URLs with a non-empty host,
  length <= 4096, and no whitespace/control characters, user-info/embedded credentials, relative
  paths or dangerous/custom schemes (`javascript:`, `data:`, `file:`, `intent:`, etc.). No
  arbitrary host allowlist is invented.
- `classifyPaymentLinkResponse()`: explicit rejection markers reject first (including nested
  `feeDetails` markers), then a valid `paymentLink`/`PaymentLink` is treated only as
  link-generation evidence. A returned link never indicates payment success. Missing/empty/
  invalid links, message-only, empty, malformed or unknown responses stay uncertain.

---

## 3. Operation-by-operation behavior

### 3.1 Fee undertaking reservation

- Continues to use the existing undertaking wording and requires explicit agreement
  (checkbox default unchecked); no auto-accept. Missing reason/agreement short-circuits before
  any request.
- `SubmissionController` is per-operation and synchronous before validation/dialogs/async work.
  Rapid taps and direct re-entry produce at most one request.
- Submitted payload `{FeeBalance, Remarks}` is snapshotted before dispatch and cannot change
  while pending.
- Local rejection messages are sanitized fallbacks, with explicit server rejection messages
  rendered only when they pass the shared sanitization policy. Timeout, connection loss, HTTP
  transport errors, empty/malformed/unknown and message-only responses are classified
  conservatively. **Limitation:** the mobileapi consent/undertaking response shape is message-only
  / undocumented; per policy those responses remain uncertain rather than confirmed success.
- After an uncertain outcome, submitting the identical payload opens a duplicate-risk dialog
  (`Cancel`, `Check fee status` read-only refresh, or deliberate `Submit anyway`). The dialog and
  refresh make zero mutation requests.
- Once a consent/undertaking mutation is confirmed, its screen instance locks that identical
  payload key so repeated taps cannot replay it. Read-only status refresh starts only after an
  appropriate outcome, errors are reported honestly without marking the submission as failed, and
  stale refresh responses cannot overwrite newer account data.
- `fee_undertaking_screen.dart` uses independent consent and undertaking controllers; one pending
  financial operation never blocks the other.

### 3.2 Fee date extension + extension consent

- `fee_extension_screen.dart` uses independent `_submitController` (Save request) and
  `_consentController` (Consent update). Validation failures (missing registration, category,
  fee head, reason, invalid fee head) make zero mutation requests.
- Save payload is snapshotted before dispatch with exact key order above. Successful Save locks
  the identical snapshot key, refreshes fee-extension records read-only, and never auto-chains
  the consent stage. If record refresh fails after Save succeeded, the completed Save is
  preserved, reported as a submission-success-with-refresh-failure state, the duplicate lock
  stays in place, and no automatic retry or restart occurs.
- The extension request ID for consent is derived only from existing read-only records; no ID is
  fabricated. Before consent dispatch the screen re-checks that the selected record still exists
  and is eligible/awaiting confirmation. A stale callback on a now-approved/removed record makes
  zero consent requests and explains that the request is no longer awaiting confirmation.
- Consent payload is exactly `{'FeeExtensionID': ...}`. Successful consent locks the ID.
- Search results are generation-guarded: a slow earlier search can never overwrite newer
  registration results. Disposal while Save/Consent is pending is safe; rebuild while pending
  keeps the controller guard and sends no duplicate.
- Partial-stage behavior: if a previous stage succeeded and the later stage fails or is
  uncertain, the completed stage is preserved and never automatically restarted/duplicated. The
  uncertain consent flow offers read-only refresh or a deliberate continuation only. **Limitation:**
  `SaveStudentFeeExtension` and `UpdateStudentFeeExtensionConsent` responses have undocumented/
  message-only shapes; message-only, empty, malformed, unknown or non-explicit responses remain
  uncertain and are documented rather than treated as success.

### 3.3 Continue Fee payment link (ODL only)

- Visibility/routing restrictions from Phase 05B.2B are unchanged; no hidden feature is exposed
  to regular students. Initial screen load performs only the read-shaped `GetDEContinueFee` POST
  with `{'regno': ...}`. It never generates a link, copies to clipboard, launches a browser, or
  initiates payment on init, resume, lifecycle change, or widget rebuild.
- Payment link generation is guarded by a `SubmissionController` per action: rapid taps/direct
  re-entry allow one active `GetDEPaymentLink` request and one clipboard write/launcher call per
  completed action. `RequestPolicy.noRetry` remains intact; timeout/connection loss/empty/
  malformed/unknown/message-only responses stay uncertain with no automatic retry and no launch.
- Invalid/dangerous destinations are rejected by `parseSafePaymentLinkUri` before any clipboard
  write or launcher call. After an uncertain/invalid outcome the duplicate-risk dialog offers
  Cancel, read-only `Check fee status` (refreshes `GetDEContinueFee`; zero link request), or a
  deliberate retry.
- Fee data is generation-guarded: if fee details change while a link request is pending, the
  returned link is discarded and never copied/launched, with an honest stale-data message.
- Launching or copying a link is reported as link generation/opening only, explicitly **not**
  payment confirmation. The raw payment URL and PII (email/mobile/session query values, student
  name/registration) are never rendered in UI or logged; failures of clipboard/launcher map to
  honest messages and never imply payment. No auto-reopen on app resume.
- Disposal while pending is safe with no launch. Rebuild while pending preserves the guard and
  launches at most once.

### 3.4 Fee hub (`fees_screen.dart`)

- Raw exception/server text and debug prints are replaced with fixed local sanitized messages;
  SnackBars are cleared before showing new ones to avoid stacked duplicate errors.
- Fee statement requests are generation-guarded so a stale year response cannot overwrite a newer
  selection. No mutation behavior was added to the fee hub.

---

## 4. Automated verification

Commands run on 2026-12-21:

- New targeted suites:
  - `test/phase5_finance_safety_test.dart` — 8 tests (classifier, URL validation, payment-link
    response classification).
  - `test/phase5_finance_undertaking_test.dart` — 19 widget tests.
  - `test/phase5_finance_extension_test.dart` — 17 widget tests.
  - `test/phase5_finance_continue_fee_test.dart` — 11 tests.
  - `test/phase5_finance_fees_screen_test.dart` — 3 widget tests.
  - Total new: **58 tests**.
- Existing relevant suites passed:
  `test/http_retry_policy_test.dart`, `test/feature_eligibility_test.dart`,
  `test/feature_eligibility_widget_test.dart`, `test/menu_router_test.dart` (65 tests).
- Full suite: `flutter test` → **455 tests passed** across all test files (baseline 397 + 58 new),
  no failures. Tests use fake transports, synthetic data and injected/mocked launchers and
  clipboard only; no real submissions, payments, credentials or student data.
- `flutter analyze`: **0 errors**; 22 warnings (baseline 23; one pre-existing unused import removed
  from an owned file) and 323 info (total 345 vs baseline 346). No new diagnostics were introduced
  in the new finance helper/tests, and remaining `prefer_const_constructors` /
  `deprecated_member_use` infos in touched screens are pre-existing patterns.
- `git diff --check`: clean.

Coverage highlights from the new suites:

- Rapid taps, direct callback re-entry, validation failure, missing explicit agreement/consent,
  cancelled confirmation, pending state and immutable payload snapshots with exact request counts,
  methods, payload keys/order and query order.
- Confirmed rejection preserves inputs and allows a deliberate retry; confirmed success/rejection,
  timeout, connection loss, empty/malformed/unknown/message-only responses classified
  conservatively; auth pre-dispatch sends nothing and requires deliberate replay after session
  recovery.
- Partial extension Save success + refresh failure, consent success + refresh failure, stale
  eligibility blocking consent, completed Save preserved through consent uncertainty, check-only
  recovery and no automatic Save→Consent chain.
- One active payment-link request, one launch/copy per action, launch/copy failure mapping,
  launch ≠ payment messaging, invalid/dangerous URL rejection, stale link discard, resume/rebuild
  cannot initiate payment, disposal safety, sensitive text/raw URL/PII never rendered, ODL
  visibility intact.

---

## 5. Limitations and known boundaries

- No physical Android device verification was performed in this phase; automated tests only.
- No live university endpoint calls were made. Response-shape assumptions follow
  `docs/OFFICIAL_API_INVENTORY.md`; undocumented/message-only consent, undertaking and
  extension responses intentionally remain **uncertain** rather than verified success. Users are
  directed to read-only fee/request status before retrying.
- There is no server-side idempotency key, rollback or reconciliation invented by the client.
  Duplicate locks are per live screen instance; remounting a screen after a confirmed response
  relies on read-only status/records checks rather than persistent local deduplication (per scope,
  no global lock or persistent payment queue was added).
- Payment URL validation rejects malformed/dangerous destinations but does not impose an invented
  host allowlist; the backend remains authoritative for returned payment links.
- Payment navigation cannot verify that a user completed payment; confirmation remains via
  existing read-only fee status.
- `GetDEContinueFee` and `GetDEPaymentLink` remain single-attempt (`RequestPolicy.noRetry`) per the
  HTTP retry policy; uncertain outcomes require deliberate user action after checking status.

---

## 6. Integration and rollback

- Changes are self-contained in the owned finance screens/service plus the new
  `lib/core/submission/finance/` helper and new `test/phase5_finance_*` tests. They build on the
  existing `SubmissionController`/`SubmissionOutcome` foundation from Phase 05B.1/05B.2A without
  modifying shared code.
- The new raw consent/undertaking service methods are additive; legacy wrappers and all existing
  service method signatures are preserved, so unrelated callers/tests are unaffected.
- Rollback: revert the Phase 05B.3 commit (or remove the new helper/tests and restore the five
  owned finance files to `89c8b9d`). No configuration, dependency, routing or database migration
  changes need reversal. Re-run `flutter test` and `flutter analyze` after rollback; baseline was
  397 passing tests and 346 analyzer issues (0 errors / 23 warnings / 323 info).
