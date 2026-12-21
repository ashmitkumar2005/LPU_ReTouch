# 07 — HTTP Retry Policy (Phase 05A)

Status: **Phase 05A complete** (implementation, automated verification and physical-device
verification on 2026-12-21). Base commit: `39d77fe0c4a0f7440a849fdd15a54f9e61d53` (branch `main`;
Phase 05A changes are uncommitted on top of that base).

Scope: make automatic HTTP retries safe by classifying operations explicitly. Only verified
side-effect-free reads may retry, and only on genuine transient transport failures. No Phase 05B
UI work, Phase 06 auth-concurrency redesign, Phase 07 credential isolation, Phase 08 deduplication,
repository/queue, dependency, UI, theme, navigation or golden change is included.

---

## 1. Previous implementation and defect

Before Phase 05A, `ApiClient.get()` and `ApiClient.post()` both called the same
`ApiClient._execute()` loop. That loop treated a `DioException` with no HTTP status and type
`connectionTimeout`, `sendTimeout`, `receiveTimeout`, `connectionError` or `unknown` as transient
and replayed the request up to `ApiConfig.maxRetries = 2` times (3 attempts total) with
`400 ms` / `800 ms` backoff.

The request closure did not know whether it was a GET or POST, and no caller supplied a retry
classification. Therefore any POST could be sent up to three times after a timeout, connection
error or unclassified transport error. This is finding **D (S1)** in `02_ISSUE_REGISTER.md`.

## 2. Duplicate-submission risk

If a server received a mutation but the response was lost (connection drop, receive timeout,
`DioExceptionType.unknown`, etc.), the old loop sent the same mutation again. Examples included
attendance rectification, quick-quiz submission, fee consent/undertaking/extension, leave
application, appointment, visitor pass, laundry save/cancel, mess scan, RMS creation/rating,
feedback/DSR, BackToBasics read/submit and SDC feedback. A retried side-effecting GET
(`GenerateLeaveOTP`, `ValidateLeaveOTP`, `GetDEPaymentLink`, `ValidateTestKey`) could also create
an extra OTP/payment link or consume/validate an OTP more than once.

Phase 05A makes the retry decision explicit at the call site and hardens `ApiClient` so unknown
operations and all POSTs cannot retry accidentally.

## 3. Explicit request policy

`lib/services/api_client.dart` defines:

```dart
enum RequestPolicy {
  safeRead,       // verified side-effect-free GET; retry-eligible
  authentication, // auth/session endpoint; never retried by ApiClient
  mutation,       // non-idempotent create/update/delete/submit/etc.; never retried
  noRetry,        // unknown, unclassified or side-effecting GET; never retried
}
```

Defaults and safeguards:

- `ApiClient.get(..., policy: RequestPolicy.noRetry)` — callers must opt in to `safeRead`
  explicitly. An unknown/unclassified GET therefore never retries.
- `ApiClient.post(..., policy: RequestPolicy.noRetry)` — `post()` hard-codes
  `allowAutomaticRetry: false`; a POST is never replayed even if a caller passes `safeRead` by
  mistake.
- `_mobileGet` helpers in Academic/Fee/Campus/Engagement services default to
  `RequestPolicy.noRetry`; each verified read passes `RequestPolicy.safeRead` explicitly.
- `_mobilePost` helpers always pass `RequestPolicy.mutation`.
- `RequestPolicy` is passed explicitly into `_execute()` alongside the request closure; there is
  no hidden default retry path.

## 4. Retry eligibility matrix

| Operation class | Example | Automatic retry? | Maximum attempts |
|---|---|---|---|
| `safeRead` GET, transient connection/timeout with no HTTP status | timetable, attendance, announcements, receipts, library, quiz questions, etc. | **Yes**, if policy is `safeRead` and transport failure is transient | 3 (1 initial + 2 retries) |
| `safeRead` GET, HTTP response (including 500/502/503/504) | any HTTP status | **No** | 1 |
| `safeRead` GET, `DioExceptionType.unknown` | unknown transport error with null status | **No** | 1 |
| `safeRead` GET, certificate failure | bad TLS certificate | **No** | 1 |
| `safeRead` GET, cancellation | `CancelToken` / `DioExceptionType.cancel` | **No** | 1 (or 0 if pre-cancelled) |
| `safeRead` GET, malformed/JSON decode failure | non-JSON body | **No** | 1 |
| `safeRead` GET, business rejection payload | HTTP 200 with rejection message/flag | **No** (no retry loop is entered) | 1 |
| `safeRead` GET, programming exception | thrown exception from transport/handler | **No** | 1 |
| `mutation` POST | all create/update/delete/submit/cancel/scan endpoints | **No** | 1 |
| `authentication` | auth/session endpoints | **No** | 1 |
| `noRetry` GET (side-effecting GET) | `GenerateLeaveOTP`, `ValidateLeaveOTP`, `GetDEPaymentLink`, `ValidateTestKey` | **No** | 1 |
| `noRetry` POST (read-shaped POST) | `GetMyMessagesHistory`, `GetDEContinueFee` | **No** | 1 |
| Unknown/unclassified call | any future/default GET or POST | **No** | 1 |

Phase 04C stale schedule fallback remains a **separate** decision after the request fails. It
does not cause retries and does not convert retry-exhausted failures into success:
- connection/timeout on a normal schedule fetch can retry as a `safeRead` (3 attempts) and then,
  if still failing and cache eligibility matches, serve retained stale schedule data;
- HTTP 500/502/503/504 is **not retried** (1 attempt) but can still serve eligible stale schedule
  data under Phase 04C rules;
- HTTP 401/403, session expiry/revocation, cancellation, decode/validation failure and
  cache-persistence failure never trigger stale fallback.

## 5. Failure classification

`ApiException.failureKind` remains the normalized failure origin:

| Condition | `ApiFailureKind` | Retry-eligible for `safeRead`? |
|---|---|---|
| `connectionTimeout`, `sendTimeout`, `receiveTimeout` (status null) | `timeout` | Yes |
| `connectionError` (status null) | `connection` | Yes |
| HTTP non-2xx response | `http` (or `unauthorized` for 401) | No |
| HTTP 401 / missing credentials | `unauthorized` | No |
| `DioExceptionType.cancel` / `CancelToken` cancelled | `cancelled` | No |
| Non-JSON response | `decode` | No |
| `DioExceptionType.unknown`, bad certificate, other unexpected | `unknown` (or existing mapping) | No |

`_isTransientTransportFailure()` requires `status == null` and one of the four explicit
connection/timeout types. `DioExceptionType.unknown` with null status is deliberately excluded.
Retry-loop conditions are all checked before replay:
`allowAutomaticRetry && policy == RequestPolicy.safeRead && transient && attempt < maxRetries`.

Backoff budget is unchanged from the existing configuration:
`ApiConfig.maxRetries = 2`, `ApiConfig.retryBackoff = 400 ms`, exponential delay
`backoff * attempt` = 400 ms then 800 ms, yielding at most 3 transport attempts for a safe read.
No new dependency, idempotency key, header or API field was introduced.

## 6. Operation inventory (165 service API call sites)

Audited all `ApiClient.get/post`, `_mobileGet` and `_mobilePost` call sites in the five service
classes (plus `AuthService` direct Dio calls and screen references). Counts:

| Service | safeRead GET | mutation POST | noRetry GET | noRetry POST | Total |
|---|---:|---:|---:|---:|---:|
| `student_service.dart` | 11 | 1 | 0 | 1 | 13 |
| `academic_service.dart` | 21 | 2 | 0 | 0 | 23 |
| `fee_service.dart` | 11 | 4 | 1 | 1 | 17 |
| `campus_service.dart` | 37 | 7 | 2 | 0 | 46 |
| `engagement_service.dart` | 54 | 11 | 1 | 0 | 66 |
| **Total** | **134** | **25** | **4** | **2** | **165** |

The four `_edurevList` calls are counted as their four distinct endpoints, not as the helper.

### StudentService (13)

- **safeRead GET (11):** `/StudentAttendanceForServiceNew`,
  `/StudentAttendanceDetailForService`, `/CheckLeaveAuthorityExists`,
  `/GetAttendanceRectificationReasons`, `/GetMyAttendanceRectificationRequest`,
  `/GetCurrentDateTime`, `/StudentTimeTableForService`, `/GetMakeupandAdjustmentforStudents`,
  `/GetAnnouncementsForServiceNew`, `https://mobileapi.lpu.in/api/Announcement/GetAnnouncementDetails`,
  `/StudentMyMessagesForService`.
- **mutation POST (1):** `/SaveAttendanceRectification`.
- **noRetry POST (1):** `/GetMyMessagesHistory` (read-shaped POST; never retried).

### AcademicService (23)

- **safeRead GET (21):** `/StudentResultForService`, `/StudentResultMarksForService`,
  `/StudentReappearResultForService`, `/GetODLStudentAllMarks`,
  `/GetStudentAcademicTaskMarks`, `/api/Student/GetStudentMarks`,
  `/api/Student/GetStudentResult`, `/GetStudentAdmitCard`, `/api/Student/SeatingPlan`,
  `/api/Student/DisplayExamAttendance`, `/api/Student/GetSamplePaper`,
  `/GetEventsListingForService/...`, `/GetQuizCount`, `/GetLectureQuizCount`,
  `/GetQuickQuizCompletedQuizs`, `/GetQuickQuizQuestions`, `/GetExminationTasks`,
  `/GetExminationData`, `/GetScheduleAppointment`, `/GetPhoneDirectory`,
  `/api/StudentReportCard/...`.
- **mutation POST (2):** `/SaveQuickQuizResponse`, `/InsertQuickQuizResponse`.

### FeeService (17)

- **safeRead GET (11):** `/GetFinYearReceipt`, `/StudentAccountStatmentForServiceNew`,
  `/StudentAccountStatmentHeadWise`, `/GetFeeReceipt`, `/api/Student/GetFeeBalance`,
  `/api/FeeExt/GetFeeExtensionCategory`, `/api/FeeExt/GetFeeBalance/...`,
  `/api/FeeExt/GetFeeSchedule/...`, `/api/FeeExt/GetFeeDateExtensionRecord/...`,
  `/api/FeeExt/GetFeeExtensionStudentDetails/...`, `/api/FeeExt/GetFeeDateExtensionPopup`.
- **mutation POST (4):** `/api/Student/SaveFeeConsent`, `/api/Student/FeeUndertaking`,
  `/api/FeeExt/SaveStudentFeeExtension`, `/api/FeeExt/UpdateStudentFeeExtensionConsent`.
- **noRetry GET (1):** `.../DEApp/GetDEPaymentLink` (generates/returns a payment link).
- **noRetry POST (1):** `.../DEApp/GetDEContinueFee` (read-shaped POST).

### CampusService (46)

- **safeRead GET (37):** `/GetLibraryLocation`, `/GetLibraryBookSearch`,
  `/GetLibraryBookDetail`, `/GetUserLibraryBook`, `/api/Student/GetLibraryData`,
  `/api/HL/GetLeaveBalance/...`, `/api/HL/GetLeaveRecord`, `/api/HL/GetLeaveType`,
  `/api/HL/GetReasonType/...`, `/api/HL/GetLeaveTypeDates/...`,
  `/api/HL/GetLeaveGateStatus`, `/api/HL/GetStudentInfo`, `/api/Student/GetHostelAtt`,
  `/GetPlacementDetails`, `/GetDrivesandRounds`, `/GetRecentDrives`, `/GetDriveResult`,
  `/GetPlacementSelectionStatus`, `/GetPreviousRounds`, `/api/Student/GetDriveSummaryAll`,
  `/api/Student/GetDriveSummaryTotal`, `/api/Student/GetBusRoutes`,
  `/api/Student/GetPickUpPoint/...`, `/api/Student/GetTransportSession`, `/GetDoctors`,
  `/GetDoctorData`, `/GetVisitorPassCategory`, `/GetVisitorPassSubCategory`,
  `/GetVisitorPassListing`, `/GetStudentNoDues`, `/GetStudentNoDueDetails`,
  `/GetInventoryReport`, `/GetCertificateRequest`, `/api/Mess/GetMeals`, `/api/Mess/Log`,
  `/api/Vendor/GetLaundryItem`, `/api/Vendor/StudentLaundryList`.
- **mutation POST (7):** `/api/HL/InsertLeaveApplication`, `/SaveAppointment`,
  `/SaveVisitorGatePassRequest`, `/UpdateVisitorPass`, `/api/Vendor/SaveLaundry`,
  `/api/Vendor/CancelLaundry`, `/api/Mess/MessResponseQR`.
- **noRetry GET (2):** `/api/HL/GenerateLeaveOTP`,
  `/api/HL/ValidateLeaveOTP/{otp}`.

### EngagementService (66)

- **safeRead GET (54):** `/GetRMSViewResponseForService`, `/api/RMS/GetRMSByUserId`,
  `/api/RMS/GetRMSHistory`, `/api/RMSTouch/GetRMSCategories`,
  `/api/RMSTouch/RMSMasterCategory`, `/api/RMSTouch/RMSSubCategoryAll`,
  `/api/RMSTouch/RMSGetCatSubCat`, `/api/RMSTouch/RMSGetRooms`,
  `/api/RMSTouch/LowRatingReasons`, `/api/Student/OnLeaveFaculty`,
  `/api/OpenMinorEngineeringMinor/EMTimings` / `OMTimings`,
  `/api/OpenMinorEngineeringMinor/GetEmAreaCount/{EM|OM}`,
  `/api/OpenMinorEngineeringMinor/GetEngineeringMinorsPreferenceSelection/{EM|OM}`,
  `/api/OpenMinorEngineeringMinor/GetSelectedEngineeringMinorCourse/{EM|OM}`,
  `/api/OpenMinorEngineeringMinor/GetEngineeringMinorsDetailInfoOfSeats/{EM|OM}`,
  `/api/OpenMinorEngineeringMinor/GetEngineeringMinorsAreaName/{id}`,
  `/api/OpenMinorEngineeringMinor/LandingPage/{EM|OM}`, `/api/EduRev/Categories`,
  `/api/EduRev/CategoryNotes`, `/api/EduRev/EduRevCoreCourses`,
  `/api/EduRev/EduRevNonCoreCourses`, `/api/EduRev/EduRevExtraOptions`,
  `/api/EduRev/GetAppliedData`, `/api/EduRev/SavedData`, `/api/EduRev/CartData`,
  `/api/EduRev/AchievementTypes`, `/api/EduRev/Search/{query}`,
  `/api/Gamification/GetSchoolList`, `/api/Gamification/GetGamificationParameterList`,
  `/api/Gamification/GamificationGetMonthYear`, `/api/Gamification/GetGamificationLeaderBoard`,
  `/api/Gamification/GetGamificationSchoolCurrentStatus`,
  `/api/Gamification/GetGamificationSchoolPointsParameterWise`,
  `/api/Gamification/GetSchoolPointsDetailsParameterWise`,
  `/api/TenToThrive/GetTenToThriveDialogue`,
  `/api/TenToThrive/GetTodaysDialogueForStudent`,
  `/api/TenToThrive/GetPreviousDialoguesForStudent`,
  `/api/TenToThrive/GetDialogueForStudent`, `/api/Student/SelectfeedbackCategory`,
  `/api/Student/SelectFeedbackQuestions/{categoryId}`, `/api/Student/GetGLFeedbackQues`,
  `/api/LTFeedback/ListQuestions`, `/GetStudentFeedbackData`,
  `/api/Student/GetQuestionCluesByReg`, `/api/Student/GetStudentRefDsr`,
  `/api/Student/GetStudentrefDetailsDsr`,
  `/api/BackToBasics/GetArchievedTopicsListByLoginUser`,
  `/api/BackToBasics/GetBackToBasicsGetTestDtails`,
  `/api/BackToBasics/GetBackToBasicsGetTestQuestions?TestID={testId}`,
  `/api/BackToBasics/GetBackToBasicsTopicQuestions?TopicID={topicId}`,
  `/api/BackToBasics/GetBackToBasicsGetTopicQuestionAttemptSummary?TopicID={topicId}`,
  `/api/Student/Holidays`, `/api/Student/GetSDCCourses`, `/api/Student/GetQuestion`.
- **mutation POST (11):** `/api/RMSTouch/RMSMtsInsertMessage`, `/api/RMSTouch/SaveRating`,
  `/api/Student/SaveGLFeedbackResponse`, `/SaveStudentFeedback`, `/api/Student/SaveTdresult`,
  `/api/Student/AddOdlFeedbackResponse`, `/api/Student/UpdateFileRefdetailsDsr`,
  `/api/BackToBasics/MarkTopicAsRead?TopicId={topicId}`,
  `/api/BackToBasics/BackToBasicsSubmitTestResponse`,
  `/api/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt`,
  `/api/Student/SaveSDCFeedBack`.
- **noRetry GET (1):** `/api/BackToBasics/GetBackToBasicsValidateTestKey?TestKey={key}`.

### AuthService direct calls (no ApiClient retry loop)

`AuthService` uses its own `_dio` / `_probeDio` directly, not `ApiClient._execute`:
`POST PVR` (login), `GET StudentBasicInfoForService` (profile), `POST createToken` (bearer),
`GET GetProfile` (student QR), `POST GetDEx` (generic UMS request) and
`GET StudentBasicInfoForService` on `_probeDio` (session probe). None has an automatic retry
loop; the auth interceptor review below confirms it does not replay requests. `RequestPolicy.
authentication` is available for any future `ApiClient` auth call and is never retry-eligible.

Side-effecting GETs are deliberately excluded from `safeRead`: OTP generation/validation,
payment-link generation and test-key validation. Read-shaped POSTs are also `noRetry`. Any new
GET or POST defaults to `noRetry`/`mutation` until explicitly classified as a verified
side-effect-free read.

## 7. Authentication interceptor review

`lib/services/auth_service.dart` was reviewed for automatic replay:

- `onResponse` detects session-expired response bodies. If `_silentRelogin()` succeeds it
  increments `sessionRefreshes` and rejects the **original** request with a synthetic
  `DioException(type: badResponse)`; it never calls the original request again. If re-login fails
  it force-logs-out and rejects the original request.
- `onError` on HTTP 401 attempts silent re-login and then passes the original 401 error through;
  it does not replay the failed request. This preserves auth recovery for mutations and
  side-effecting GETs without causing duplicate submissions.
- Phase 05A added explanatory comments documenting the non-replay invariant and the existing
  `_reloginInFlight` caveat. `_reloginInFlight` is still a process-wide boolean: while a re-login
  is running, concurrent requests bypass recovery handling and the 15-second cooldown can refuse
  a genuinely new expiry. That is existing finding **E/N-16**, intentionally left to Phase 06;
  no single-flight refresh, request queue/replay or session generation was added here.

## 8. Cancellation, logout and session invalidation

- `ApiClient.get()` and `post()` accept an optional `CancelToken` (additive, backward
  compatible). A pre-cancelled token makes **0** transport attempts and surfaces
  `ApiException(failureKind: cancelled)`.
- Cancellation during the request (`DioExceptionType.cancel`) maps to `cancelled` and is never
  retried or treated as a stale-fallback success.
- Cancellation during backoff aborts the delay immediately (cancellable timer/listener) and
  throws `cancelled`; no further attempt is made.
- Before each retry and after backoff, `_hasStoredSession()` checks the stored `lpu_token`. If
  logout or forced invalidation cleared the session during the request/backoff, the loop stops
  and throws `Not logged in` (`unauthorized`, 401) instead of replaying. This is a local
  per-request check, not a global listener or Phase 06 session-generation redesign.
- Session expiry/revocation (`QuitApp: Yes`) forces logout and maps to `unauthorized`; it is
  never retried and never eligible for Phase 04C stale fallback.

## 9. Automated verification

Commands and results after Phase 05A (and after the final auth comments):

- Targeted suites:
  `flutter test test/http_retry_policy_test.dart test/production_schedule_cache_test.dart test/offline_schedule_fallback_test.dart test/cache_lifecycle_test.dart`
  → **149 passed** (51 new + 7 production cache + 46 offline fallback + 45 cache lifecycle).
- Full suite: `flutter test` → **286 passed / 0 failed / 0 skipped**, **19 test files**
  (baseline 235 passed / 18 files; +51 tests in the new file).
- Analyzer: `flutter analyze` → **0 errors / 25 warnings / 323 info = 348** — unchanged from the
  Phase 04C baseline; no new warnings or errors.
- Goldens: both existing golden tests pass unchanged; no golden files regenerated.

`test/http_retry_policy_test.dart` (51 tests) covers:

- **A. safe-read retry policy:** connection error retry success on attempt 3; connection/send/
  receive timeouts retried; max 2 retries then stop; first-attempt success makes 1 request;
  `unknown` null-status is not transient; no retry on HTTP 500/502/503/504 or
  400/403/404/409/422; default GET and `authentication`/`mutation`/`noRetry` GET policies do not
  retry.
- **B. mutation safety:** POST no retry on connection timeout, send timeout, connection error,
  unknown null-status, HTTP 500, HTTP 401, lost response, HTTP 400/403/404/409/422; POST default
  no-retry; POST never retried even with `safeRead`; programming exception and business rejection
  not retried; mutation 401 and session-expired body trigger auth recovery without replay.
- **C. side-effecting GET / read-shaped POST:** actual `CampusService.generateLeaveOTP()` wrapper,
  `validateLeaveOTP`, `fetchContinueFeePaymentLink`, `validateBasicsTestKey`,
  `GetMyMessagesHistory` POST and `GetDEContinueFee` POST each make exactly 1 attempt on
  transient failure.
- **D. permanent/special failures:** safeRead 401/session-expired/QuitApp revocation/certificate
  failure/malformed non-JSON/programming exception/business rejection not retried; cancellation
  during backoff stops retries and maps `cancelled`; pre-cancelled request makes 0 attempts;
  cancelled request never becomes stale fallback; logout during backoff prevents retry.
- **E. existing behavior and real call-site policy:** Phase 03 safe-read timetable retry still
  makes 3 attempts; Phase 04C stale fallback on connection failure (3 attempts) and HTTP 503
  (1 attempt) remains separate; HTTP 401 never returns stale data; real service safe-read GET
  retries; real domain mutations (attendance rectification, quiz submission, fee consent,
  laundry save, RMS create, BackToBasics mark-read) are single-attempt.

## 10. Physical-device verification

**Complete (2026-12-21)** on the connected Xiaomi `23027RAD4I` (Android 15 / API 35, serial
`ca4e432b`, 1080×2400), using an isolated temporary preview copy with separate applicationId
`com.lputouch.lpu_touch_p05a`, label `LPU P05A Preview`, and the real
`ApiClient`/`AuthService`/service/`CacheService` path with a fake Dio transport, synthetic
credentials/responses and no live API, OTP, payment or submission. All 11 device checks passed:

1. Safe-read retry succeeds on attempt 3 (`safe_read_retry_success=true attempts=3`).
2. Safe-read stops at max 3 attempts (`safe_read_max_attempts=3 failure_kind=connection`).
3. Mutation POST connection failure single-attempt (`mutation_no_retry_connection=true attempts=1`).
4. Mutation POST timeout single-attempt (`mutation_no_retry_timeout=true attempts=1`).
5. Actual OTP generation wrapper single-attempt with matching URL (`otp_generation_no_retry=true attempts=1 url_matches=true`).
6. Unknown/default policy single-attempt (`unknown_default_no_retry=true attempts=1`).
7. Cancellation during backoff stops at 1 attempt (`cancellation_during_backoff=true attempts=1 failure_kind=cancelled`).
8. Logout during backoff stops at 1 attempt (`logout_during_backoff=true attempts=1 failure_kind=unauthorized status=401`).
9. HTTP 500 is single-attempt (`http_500_no_retry=true attempts=1 failure_kind=http status=500`).
10. Read-shaped POST is single-attempt (`read_shaped_post_no_retry=true attempts=1`).
11. Mutation 401 auth recovery does not replay (`mutation_401_no_replay=true attempts=1 failure_kind=unauthorized status=401`).

`P05A_ALL_DONE` was logged; no `FATAL EXCEPTION`, `E/flutter` or unhandled Flutter exception
appeared in the checked logcat. The preview package was uninstalled and the temporary preview
copy/build artifacts were removed; the real `com.lputouch.lpu_touch` package and its data were
untouched. Evidence log: `/tmp/opencode/phase05a_device_log.txt`.

## 11. Remaining limitations and deferred work

- Phase 06 authentication concurrency/single-flight refresh and deliberate queued replay are not
  redesigned; `_reloginInFlight` remains process-wide and the 15 s cooldown can refuse a new
  expiry. Auth recovery rejects rather than replays the original request.
- Phase 05B UI double-tap prevention is not implemented; callers that do not yet pass a
  `CancelToken` still cannot cancel an in-flight safe read from the UI.
- No idempotency keys, request queues, repositories or global deduplication were added (Phases
  08/09). Retry safety relies on explicit operation classification and the server API contracts.
- HTTP 5xx responses are deliberately not retried by the HTTP layer (Phase 04C may still serve
  eligible stale schedule data as a separate fallback decision).
- `DioExceptionType.unknown` and certificate failures are not retried; they remain `unknown`
  failures for callers.
- Side-effect classification is based on the documented API inventory and call-site semantics,
  not live production API probing; no live credentials or real submissions were used.
- Broad legacy `AuthService` wrapper logging/`return null` behavior (N-12/G) and Phase 07
  account-scoped auth globals are unchanged.

## 12. Rollback

Revert the Phase 05A changes in `lib/services/api_client.dart`,
`lib/services/auth_service.dart`, `lib/services/student_service.dart`,
`lib/services/academic_service.dart`, `lib/services/fee_service.dart`,
`lib/services/campus_service.dart` and `lib/services/engagement_service.dart` to base commit
`39d77fe0c4a0f7440a849fdd15a54f9e61d53`; delete `test/http_retry_policy_test.dart`; remove this
document and revert the Phase 05A sections in `PROJECT_PROGRESS.md`,
`02_ISSUE_REGISTER.md` and `04_TEST_BASELINE.md`. Preserve unrelated untracked files. No
dependency, database/cache format, golden or API-contract change is involved, so rollback does
not require clearing device data.
