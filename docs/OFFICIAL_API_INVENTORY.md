# LPU Touch (official v23.53) — API & feature inventory

## Provenance

| | |
|---|---|
| Artifact | `LPU+Touch_23.53_APKPure.xapk` |
| Inner APK | `ums.lovely.university.apk` |
| APK SHA-256 | `002cbce322359d08c60cdc3a431d7e051c532254b58ebfa5676d0028fd8a4975` |
| App type | **Capacitor (Ionic / Angular) WebView app** — not Flutter, not native |
| Evidence | REA `analyze_javascript_application` on `assets/public` (parent evidence `ev_ede9da0c252a444424ff4aba083e34c22e91f87338313972e0b93617995402af`) + string extraction from `main.2d4c13c5b41943fc.js` |
| Confidence | observed, static only — no endpoint was executed |

Because the official app is a bundled web app, every endpoint it can call is a literal in the JS bundle. This is the complete static surface, not a sample.

## Base URLs

```js
// main.2d4c13c5b41943fc.js — Angular module 2340
{ production: true,
  API:          "https://ums.lpu.in/umswebservice/umswebservice.svc",
  PVR:          "https://ums.lpu.in/umswebservice/umswebservice.svc/PVR",
  ACCESSDENIED: "https://mobileapi.lpu.in/api" }
```

Version constants: `AndroidVersion = "23.53"`, `iPhoneVersion = "21.50"`

## Request protocol

| Item | Value |
|---|---|
| Client | Angular `HttpClient` |
| Content-Type | `application/json` |
| Auth (path form) | Token in the path, but **the segment order is NOT uniform** — see "Path parameter order" below before copying any URL |
| Auth (header form) | `Authorization: <token>` on `*WithToken` helpers |
| Helpers | `getData`, `getDataWithToken`, `getDataWithTokenText`, `postData`, `postDataWithToken` |

### Path parameter order — verified per endpoint (do not generalise)

The bundle's minified param names (`l`, `c`, `p`, `O`, …) do not tell you what is passed. Read the call site, because two orders exist:

| Order | Example endpoints | Evidence |
|---|---|---|
| **`{userId}/{token}/{deviceId}`** (most student endpoints) | `StudentTimeTableForService`, `StudentAttendanceForServiceNew`, `GetAnnouncementsForServiceNew/{…}/S`, `StudentMyMessagesForService` | `getStudentTimetable(userId, token, deviceId)` → `${l}/${c}/${p}`; call site `getStudentTimetable(i,l,o)` = `(getUserId(), getTokenId(), getDeviceId())` (`1143.…js`) |
| **`{token}/{deviceId}/{userId}`** | **`GetMakeupandAdjustmentforStudents`**, `GetStaffMakeupAdjustment`, **`Profile`**, `GetAttendanceRectificationReasons`, `CheckLeaveAuthorityExists`, `GetMyAttendanceRectificationRequest` | `getMakeupAdjustmentData(userId, token, deviceId)` → `${c}/${p}/${l}`; `getuserProfiledetail(userid, deviceid, token)` → `/Profile/${p}/${c}/${l}` |
| **`{userId}/{token}/{deviceId}/{CourseCode}`** | `StudentAttendanceDetailForService` | `getStudetAttendanceDetails(CourseCode, userid, token, deviceid)` → `${c}/${p}/${O}/${l}` (`8333.…js`) |

Live control test (2026-12-19, account `12505327`):
`GET /GetMakeupandAdjustmentforStudents/{token}/{deviceId}/{userId}` → **HTTP 200, `[]`**;
the same call with `{userId}/{token}/{deviceId}` → non-JSON error response. The reversed order is therefore the correct one.

### Auth flows (observed call shapes)

```js
getMenuList(userId, deviceId, accessToken, password, identity)
   POST {API}/MenuList               {AccessToken, deviceId, UserId, password, Identity}
setCounts(...)
   GET  {API}/StudentBasicInfoForService/{userId}/{token}/{deviceId}/{x}/{y}
   GET  {API}/StaffBasicInfoForService/{userId}/{token}/{deviceId}/{x}/{y}
encpritedvalue(body)          POST {API}/OPVR                       // AES-256-CBC envelope (PVR)
createToken(body)             POST mobileapi.lpu.in/security/createToken
commonToken(body)             POST mobileapi.lpu.in/security/createappToken
createodlToken(body)          POST mobileapi.lpu.in/security/createodlToken
postForgotpassword(body)      POST mobileapi.lpu.in/security/FP
postForgotValidateOTP(body)   POST mobileapi.lpu.in/security/Validate
postUpdatepassword(body,tok)  POST mobileapi.lpu.in/api/Menu/UPS     (Authorization: token)
postGetMyMessagesHistory()    POST {API}/GetMyMessagesHistory         {AccessToken, deviceId, LoginName, Subject, Description}
```

## Makeup / adjustment endpoints — resolved

Replaces the earlier "unknown response fields / date format / param meaning" gap. Static evidence from the shipped bundle plus one live call.

### Endpoint

```
GET https://ums.lpu.in/umswebservice/umswebservice.svc/GetMakeupandAdjustmentforStudents/{token}/{deviceId}/{userId}
GET https://ums.lpu.in/umswebservice/umswebservice.svc/GetStaffMakeupAdjustment/{token}/{deviceId}/{userId}
```

- Official wrapper: `getMakeupAdjustmentData(l, c, p)` → `` `${BASE_URL}/GetMakeupandAdjustmentforStudents/${c}/${p}/${l}` `` (`main.2d4c13c5b41943fc.js` @ ~209300)
- Call site: `getMakeupAdjustmentData(userId, tokenId, deviceId)` → so `l=userId, c=tokenId, p=deviceId` → **`{token}/{deviceId}/{userId}`** (`7372.cfaa371be31419cd.js`)
- Student vs staff chosen by `getUserType()` (`"Student"` / `"eStudent"` → student; `"Staff"` → staff). ODL users go through `odl-tabs`, not this screen.
- Plain `GET`, no `Authorization` header, `Content-Type: application/json`.

### Response shape

- **JSON array** (not a wrapper object). Empty result is `[]` — the component checks `"" == data || null == data || data == []` and renders *"No make-up adjustments assigned"*.
- Each item is an object; the UI reads exactly **9 fields** (verbatim from the template, including the app's `Attendence` typo on the label):

| Field | UI label | Type (observed/inferred) |
|---|---|---|
| `CourseCode` | `Course Code :` | string, e.g. `CSE320` |
| `GroupNo` | `Group :` | string/number |
| `AttendanceType` | `Attendence Type :` | string (e.g. `Lecture`, `Tutorial`, `Practical`) |
| `Category` | `Category :` | string |
| `LectureTime` | `Lecture Time :` | string, printed verbatim (same field family as timetable `AttendanceTime`) |
| `RoomNo` | `Room No :` | string |
| `SectionNo` | `Section :` | string/number |
| `MakeupAdjustmentBy` | `Makeup Adjustment By :` | string (faculty/staff name or code) |
| `MakeupAdjustmentDate` | `Date :` | string, printed verbatim — **no client-side parsing** |

Inferred item shape (field names observed; values illustrative):

```json
[
  {
    "CourseCode": "CSE320",
    "GroupNo": "G1",
    "AttendanceType": "Lecture",
    "Category": "Makeup",
    "LectureTime": "02:00 PM - 03:00 PM",
    "RoomNo": "14-305",
    "SectionNo": "K20",
    "MakeupAdjustmentBy": "Some Faculty",
    "MakeupAdjustmentDate": "<server-formatted date string>"
  }
]
```

### Date / day format — what is and isn't known

- **There is no weekday field.** The list is flat; the screen does not group by day. Makeups are **date-specific one-offs**, not weekly-recurring entries.
- `MakeupAdjustmentDate` and `LectureTime` are rendered raw (`"Date : " + n.MakeupAdjustmentDate`), so the client never parses them and the literal format is not declared anywhere in the bundle.
- **Live observation (2026-12-19, account `12505327`)**: `GET /GetMakeupandAdjustmentforStudents/{token}/{deviceId}/{userId}` → `HTTP 200 []` — no makeup records exist on this account right now, so no literal value could be captured. A control call with the other parameter order failed (non-JSON), confirming the order above.
- Sibling endpoints on the same UMS backend use **mixed** date formats, so any parser must be tolerant:
  - `StudentAttendanceForServiceNew` → `12/10/2026`, `12/9/2026` (`M/D/YYYY`)
  - `GetAnnouncementsForServiceNew` → `12/19/2026` (`M/D/YYYY`)
  - `StudentMyMessagesForService` → `15-12-2026` (`DD-MM-YYYY`), `31 December 2026`, `31.12.2026`
- Recommended handling until a real record is seen: parse `MakeupAdjustmentDate` with a list of formats (`M/D/YYYY`, `DD-MM-YYYY`, ISO-8601, `DD Month YYYY`, `DD.MM.YYYY`); if none parses, fall back to showing the raw string. Do **not** assume the timetable's `AttendanceDay` weekday field exists here — it does not.

### Integration note for ReTouch's Weekly Schedule

- Fetch the makeup list alongside `StudentTimeTableForService` and merge: regular classes are keyed by weekday (`AttendanceDay`), makeup entries are keyed by `MakeupAdjustmentDate` → resolve to its weekday/date.
- **The current ReTouch grouping reads `WeekDay`/`Day`, but the official timetable groups by `AttendanceDay`** (`1143.…js`: `this.FilteredData.push(a.AttendanceDay)`, grouped as `o[a.AttendanceDay]`; items render `AttendanceTime` + `Description`). ReTouch should read `AttendanceDay` first, falling back to the numeric `Day` (1–7) only when absent.
- Live timetable probe for account `12505327` returned the placeholder row `{"AttendanceDay":"NA","AttendanceTime":"","Day":0,"Description":"Dear Student, Your Timetable Will be available Shortly"}` — filter rows with `Day == 0` / `AttendanceDay == "NA"` so the placeholder is not drawn as a class.
- Makeup cards carry no `Description` string; use the 9 fields directly (`CourseCode`, `RoomNo`, `LectureTime`, `AttendanceType`, `SectionNo`, `GroupNo`, `Category`, `MakeupAdjustmentBy`, `MakeupAdjustmentDate`).

## Coverage of this repo (LPU ReTouch) today

ReTouch currently calls **11 endpoints**, all inside `lib/services/auth_service.dart` and `lib/services/attendance_service.dart`:

| Endpoint | Where |
|---|---|
| `POST {API}/PVR` | `auth_service.dart` |
| `GET {API}/GetDEx` | `auth_service.dart` |
| `GET {API}/StudentBasicInfoForService/{userId}/{token}/{deviceId}/null/null` | `auth_service.dart` |
| `GET {API}/StudentTimeTableForService/{userId}/{token}/{deviceId}` | `auth_service.dart` |
| `GET {API}/GetAnnouncementsForServiceNew/{userId}/{token}/{deviceId}/S` | `auth_service.dart` |
| `GET {API}/StudentMyMessagesForService/{userId}/{token}/{deviceId}` | `auth_service.dart` |
| `GET {API}/EmployeeMyMessagesForService/{userId}/{token}/{deviceId}` | `auth_service.dart` |
| `GET {API}/StudentAttendanceForServiceNew/{userId}/{token}/{deviceId}` | `attendance_service.dart` |
| `POST mobileapi.lpu.in/security/createToken` | `auth_service.dart` |
| `GET mobileapi.lpu.in/api/Student/GetProfile` | `auth_service.dart` |
| `GET mobileapi.lpu.in/api/Announcement/GetAnnouncementDetails?AId=` | `auth_service.dart` |

That is **~2.4% of the observable surface** (11 of 461 UMS endpoints; plus 3 of the non-UMS ones). Everything else — results, fees, hostel, library, placement, seating plan, RMS, mess/laundry, minor polling, gamification — is defined in the table below and unused.

## Main UMS service — 461 endpoints

### Auth / session (18)
- `POST` `/CheckPIN`
- `POST` `/DeleteTiles`
- `GET` `/GetPasswordLength/${l}/${c}/${p}`
- `GET` `/GetPopUpMessage/${l}/${c}/${p}`
- `GET` `/GetTiles/${l}/${p}/${c}`
- `GET` `/GetVersionControlSettings/${l}/${c}/${p}`
- `POST` `/MenuList`
- `POST` `/OPVR`
- `GET` `/Profile/${p}/${c}/${l}` — resolved: `{token}/{deviceId}/{userId}`
- `POST` `/SavePIN`
- `POST` `/SaveTiles`
- `GET` `/StaffBasicInfoForService/${O}/${ee}/${Z}/${l}/${c}`
- `GET` `/Student/Email`
- `GET` `/Student/PinExists`
- `GET` `/Student/Reset`
- `GET` `/StudentBasicInfoForService/${O}/${ee}/${Z}/${l}/${c}`
- `POST` `/Token`
- `POST` `/ValidateOTP`

### Attendance (22)
- `GET` `/DisplayAttendanceTime/${l}/${c}/${p}`
- `GET` `/DisplaySectionForAttendance/${O}/${c}/${p}/${l}`
- `GET` `/EmployeeAttendanceSheetForService/${p}/${O}/${Z}/${l}/${c}`
- `GET` `/GetActionablePoints/${c}/${p}/${l}`
- `GET` `/GetAllottedPoints/${c}/${p}/${l}/${O}`
- `GET` `/GetAttendanceRectificationReasons/${c}/${p}/${l}`
- `GET` `/GetAuthorityList/${c}/${p}/${l}/${O}`
- `GET` `/GetAuthoritySlots/${c}/${p}/${l}/${O}`
- `GET` `/GetBookedSlots/${c}/${p}/${l}/${O}/${Z}/${ee}`
- `GET` `/GetMyAttendanceRectificationRequest/${c}/${p}/${l}`
- `GET` `/GetOddPunchCountDashboard/${c}/${p}/${l}`
- `GET` `/GetStaffRFIDLogs/${c}/${p}/${l}/${O}/${Z}`
- `GET` `/GetStudentAttendanceList`
- `GET` `/GetStudentsWithAttendance/${l}/${c}/${p}/${O}/${Z}/${ee}`
- `POST` `/InsertStudentAttendanceFromXML`
- `POST` `/LMSAttendance/GetSectionToMarkAttendance`
- `POST` `/LMSAttendance/GetStudentAttendanceMarkedDetails`
- `POST` `/LMSAttendance/GetStudentListToMarksAttendance`
- `POST` `/LMSAttendance/SaveStudentAttendanceMarkedDetails?AttId=${O}&IPDetails=${p}&IpAddress=172.19.2.23&AttendanceDate=${Z}`
- `POST` `/SaveAttendanceRectification`
- `GET` `/StudentAttendanceDetailForService/${c}/${p}/${O}/${l}`
- `GET` `/StudentAttendanceForServiceNew/${l}/${c}/${p}`

### Timetable (3)
- `GET` `/FacultyTodayTimeTableForService/${l}/${c}/${p}`
- `GET` `/Parent/GetTodayTimeTable`
- `GET` `/StudentTimeTableForService/${l}/${c}/${p}`

### Results / marks (25)
- `GET` `/GetExminationData/${p}/${O}/${c}/${l}`
- `GET` `/GetExminationTasks/${c}/${p}/${l}`
- `GET` `/GetODLStudentAllMarks/${c}/${p}/${l}`
- `GET` `/GetStudentAcademicTaskMarks/${p}/${c}/${l}`
- `GET` `/Student/GetStudentMarks`
- `GET` `/Student/GetStudentRefDsr`
- `GET` `/Student/GetStudentResult`
- `GET` `/Student/GetStudentrefDetailsDsr?RefNo=${l}`
- `GET` `/Student/RPLResult`
- `GET` `/StudentReappearResultForService/${l}/${c}/${p}`
- `GET` `/StudentReportCard/GetStuCurrentTermCASummary?Reg=${c}`
- `GET` `/StudentReportCard/GetStuCurrentTermMarksSummary?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentCallingDetails?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentContactDetails?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentCountMentorMeeting?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentCourseSummary?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentDetails?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentIndisciplineCaseDetails?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentMentorMeetingDetails?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentResultSummary?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentSemWiseSummary?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentUMCSummary?Reg=${c}`
- `GET` `/StudentReportCard/GetStudentUpcomingExams?Reg=${c}`
- `GET` `/StudentResultForService/${l}/${p}/${c}`
- `GET` `/StudentResultMarksForService/${l}/${c}/${p}`

### Fees (13)
- `GET` `/FeeExt/GetFeeBalance/${c}`
- `GET` `/FeeExt/GetFeeDateExtensionPopup`
- `GET` `/FeeExt/GetFeeDateExtensionRecord/${c}`
- `GET` `/FeeExt/GetFeeExtensionCategory`
- `GET` `/FeeExt/GetFeeExtensionStudentDetails/${c}`
- `GET` `/FeeExt/GetFeeSchedule/${c}`
- `POST` `/FeeExt/SaveStudentFeeExtension`
- `POST` `/FeeExt/UpdateStudentFeeExtensionConsent`
- `GET` `/GetFeeReceipt/${c}/${p}/${l}/${O}/${ee}/${Z}`
- `GET` `/GetFinYearReceipt/${c}/${p}/${l}`
- `POST` `/Student/FeeUndertaking`
- `GET` `/Student/GetFeeBalance`
- `POST` `/Student/SaveFeeConsent`

### Announcements / messages (30)
- `GET` `/Announcement/GetAnnouncementDetails?AId=${c}&tbl=${p}`
- `GET` `/Announcement/GetAnnouncementDistanceDetails/${l}`
- `GET` `/Announcement/GetAnnouncementFileDetails?Id=${c}`
- `GET` `/EmployeeMyMessagesForService/${l}/${c}/${p}`
- `GET` `/GetAnnouncementsForService/${c}/${p}/${O}/${l}/null`
- `GET` `/GetAnnouncementsForService/${c}/${p}/${O}/___/${l}`
- `GET` `/GetAnnouncementsForServiceNew/${l}/${c}/${p}/F`
- `GET` `/GetAnnouncementsForServiceNew/${l}/${c}/${p}/S`
- `GET` `/GetAnnouncementsForServiceUpdated/${c}/${p}/${O}/___/null/${l}`
- `GET` `/GetDivisionListforHistoryAnnonucements/${l}/${c}/${p}`
- `POST` `/GetMyMessagesHistory`
- `GET` `/GetOdlGrievienceCategory/${l}/${p}/${c}`
- `GET` `/GetOdlStudentMessagesForService/${l}/${c}/${p}`
- `GET` `/Mess/GetMeals`
- `GET` `/Mess/Log`
- `POST` `/Mess/MessResponseQR`
- `GET` `/SaveGrievanceForService/${l}/${Z}/${c}/${p}/${O}/${Ie}/${ee}`
- `GET` `/Student/GetAnnouncement`
- `GET` `/StudentMyMessagesForService/${l}/${c}/${p}`
- `POST` `/Vendor/CancelLaundry`
- `GET` `/Vendor/GetLaundryItem`
- `GET` `/Vendor/GetQrCode/${c}`
- `GET` `/Vendor/HKFeedbakQues`
- `GET` `/Vendor/LaundryFeedbakQues`
- `GET` `/Vendor/MessFeedbakQues`
- `GET` `/Vendor/SaveHKFeedback`
- `POST` `/Vendor/SaveLaundry`
- `POST` `/Vendor/SaveLaundryFeedback`
- `POST` `/Vendor/SaveMessFeedback`
- `GET` `/Vendor/StudentLaundryList`

### Library (5)
- `GET` `/GetLibraryBookDetail/${O}/${Z}/${p}/${l}/${c}`
- `GET` `/GetLibraryBookSearch/${Z}/${ee}/${O}/${l}/${c}/${p}`
- `GET` `/GetLibraryLocation/${c}/${p}/${l}`
- `GET` `/GetUserLibraryBook/${c}/${p}/${l}`
- `GET` `/Student/GetLibraryData`

### Hostel / leave (29)
- `POST` `/HL/CancelLeaveStatus`
- `POST` `/HL/ConvertLeaveApplication`
- `POST` `/HL/ExtendLeaveApplication`
- `GET` `/HL/GenerateLeaveOTP`
- `GET` `/HL/GetConvertLeaveTypes/${c}/${p}`
- `GET` `/HL/GetLeaveBalance/1`
- `GET` `/HL/GetLeaveBalance/3`
- `GET` `/HL/GetLeaveGateStatus?leavetypeid=${c}`
- `GET` `/HL/GetLeaveRecord`
- `GET` `/HL/GetLeaveSlip`
- `GET` `/HL/GetLeaveType`
- `GET` `/HL/GetLeaveTypeDates/${c}`
- `GET` `/HL/GetReasonType/${c}`
- `GET` `/HL/GetStudentInfo`
- `POST` `/HL/InsertLeaveApplication`
- `GET` `/HL/ValidateLeaveOTP/${c}`
- `GET` `/HostelFrisk/GetAllHostelStudents?HostelId=${c}&RoomNo=${p}`
- `GET` `/HostelFrisk/GetAllRooms?HostelId=${c}&RoomLevel=${p}`
- `GET` `/HostelFrisk/GetHostelLevels?HostelId=${c}`
- `GET` `/HostelFrisk/GetHostels`
- `GET` `/HostelFrisk/GetIndisciplineCategory`
- `GET` `/HostelFrisk/SaveFrisking`
- `POST` `/HostelFrisk/SaveFrisking `
- `GET` `/Parent/CheckHLFilled`
- `POST` `/Parent/GetHostelLeaveDetails`
- `GET` `/Parent/GetHostelLeavesType`
- `GET` `/Parent/HostelLeaveBalance`
- `GET` `/Student/GetHostelAtt`
- `POST` `/Student/HostelEntryExit`

### Placement (16)
- `GET` `/GetDriveResult/${l}/${c}/${p}`
- `GET` `/GetDrivesandRounds/${l}/${c}/${p}`
- `GET` `/GetJobProfile/${p}/${l}/${c}/${O}`
- `GET` `/GetPlacementDetails/${l}/${c}/${p}`
- `GET` `/GetPlacementSelectionStatus/${l}/${c}/${p}`
- `GET` `/GetPreviousRounds/${l}/${c}/${p}/${O}/${Z}`
- `GET` `/GetRecentDrives/${l}/${c}/${p}`
- `POST` `/SaveManualPlacementAttendance`
- `POST` `/SavePlacementAttendance`
- `POST` `/SavePlacementResult`
- `GET` `/Student/GetAmcatScore`
- `GET` `/Student/GetCoCubesScore`
- `GET` `/Student/GetHitbullseyeScore`
- `GET` `/Student/GetMyperfecticeScore`
- `GET` `/Student/GetStudentContacts/${c}`
- `GET` `/Student/GetYourDost`

### Events / news (6)
- `GET` `/GetEventsListingForService/${l}/F/${c}/${p}`
- `GET` `/Staff/AuthImage/${c}`
- `GET` `/Staff/EventAttCount/${c}`
- `GET` `/Staff/Events`
- `GET` `/Staff/GetEventAttUIDs/${c}`
- `GET` `/Student/EventAttList`

### Exams / seating / quiz (33)
- `POST` `/CancelBooking`
- `POST` `/ChangeWifiPassword`
- `GET` `/CheckLeaveAuthorityExists/${c}/${p}/${l}`
- `GET` `/CheckStaffAccessAdmissionDocument/${l}/${c}/${p}`
- `POST` `/DeleteDPR`
- `POST` `/DeletePdlSlip`
- `GET` `/GetAllActiveEmployees/${c}/${p}/${l}/${O}`
- `GET` `/GetAllDivisions/${c}/${p}/${l}`
- `GET` `/GetConcernedSchool/${c}/${p}/${l}/${O}`
- `GET` `/GetCurrentDateTime`
- `GET` `/GetDPRActions/${l}/${c}/${p}/${O}`
- `GET` `/GetDPRDates/${c}/${p}/${l}/1`
- `GET` `/GetDPRDates/${l}/${c}/${p}/att`
- `GET` `/GetDPRDetails/${l}/${c}/${p}/${O}`
- `GET` `/GetDeptEmployees/${c}${p}/${l}/${O}`
- `GET` `/GetLectureQuizCount/${p}/${c}/${l}/${O}`
- `GET` `/GetPdlEmployeeData/${c}/${p}/${O}/${l}`
- `GET` `/GetPdlEmployeeList/${l}/${c}/${p}`
- `GET` `/GetPriority/${c}/${p}/${l}`
- `GET` `/GetQuickQuizCompletedQuizs/${p}/${c}/${l}/${O}`
- `GET` `/GetQuickQuizQuestions/${l}/${c}/${p}/${O}/${Z}`
- `GET` `/GetQuizCount/${p}/${c}/${l}`
- `GET` `/GetStudentAdmitCard/${c}/${p}/${l}`
- `GET` `/GetTasks/${c}/${p}/${l}`
- `POST` `/InsertQuickQuizResponse`
- `POST` `/SaveBooking`
- `POST` `/SaveDPR`
- `POST` `/SavePDLRequest`
- `POST` `/SavePDLSlip`
- `POST` `/SaveQuickQuizResponse`
- `GET` `/Student/DisplayExamAttendance`
- `GET` `/Student/SeatingPlan`
- `POST` `/UpdateDPR`

### RMS / maintenance (41)
- `GET` `/GetRMSBlockNameForService/${l}/${p}/${c}`
- `GET` `/GetRMSCategoryForService/${l}/${p}/${c}`
- `GET` `/GetRMSMessageType/${l}/${p}/${c}`
- `GET` `/GetRMSRoomForService/${l}/${p}/${c}`
- `GET` `/GetRMSSubCategoryForService/${c}/${O}/${p}/${l}`
- `GET` `/GetRMSViewResponseForService/${l}/${p}/${c}`
- `GET` `/GetSpecificCategoryRmsMaintenance/${c}/${O}/${p}/specific/${l}`
- `GET` `/GetSpecificCategoryRmsMaintenance/${c}/${O}/${p}/subspecific/${l}`
- `POST` `/RMS/CaptureRMS`
- `POST` `/RMS/CaptureRMSScanner`
- `GET` `/RMS/CheckScannerValidOrNot?id=${l}`
- `GET` `/RMS/GetCommonRMSCategory?categoryType=ODL`
- `GET` `/RMS/GetCommonRMSDealingOfficial?categoryId=${c}&subCategoryId=${p}`
- `GET` `/RMS/GetCommonRMSSubCategory?categoryId=${c}`
- `GET` `/RMS/GetRMSByUserId`
- `GET` `/RMS/GetRMSHistory?messageId=${c}`
- `POST` `/RMS/RMSInsertParentsSupportDataRMS`
- `GET` `/RMS/RMSLpuTouchGetLocations`
- `POST` `/RMSTouch/CaptureParentRMS`
- `GET` `/RMSTouch/GetMtsParentSupportRMS`
- `GET` `/RMSTouch/GetRMSCategories`
- `GET` `/RMSTouch/LowRatingReasons`
- `GET` `/RMSTouch/RMSDisplayCategoryList?rollid=3&category=${c}`
- `GET` `/RMSTouch/RMSGetCatSubCat?categoryid=${c}&subcategoryid=${p}`
- `GET` `/RMSTouch/RMSGetCatSubCat?categoryid=22&subcategoryid=${c}`
- `GET` `/RMSTouch/RMSGetRMSSubBlock/${c}`
- `GET` `/RMSTouch/RMSGetRooms`
- `GET` `/RMSTouch/RMSHostel`
- `POST` `/RMSTouch/RMSLifts`
- `GET` `/RMSTouch/RMSLpuTouchDisplayBlockName`
- `GET` `/RMSTouch/RMSLpuTouchGetSpecificCategoryRmsMaintenance?type=specific&id=${c}`
- `GET` `/RMSTouch/RMSLpuTouchGetSpecificCategoryRmsMaintenance?type=subspecific&id=${c}`
- `GET` `/RMSTouch/RMSMasterCategory?categorytype=S`
- `POST` `/RMSTouch/RMSMtsInsertMessage`
- `GET` `/RMSTouch/RMSSubCategoryAll?categoryid=${c}`
- `GET` `/RMSTouch/RMSSubCategoryAll?categoryid=22`
- `POST` `/RMSTouch/SaveRating`
- `GET` `/RmsZone/GetRMSZoneAreaDetails/${c}`
- `GET` `/RmsZone/GetRMSZoneBlockDetails/${c}`
- `GET` `/RmsZone/GetRMSZoneMaster`
- `POST` `/RmsZone/SaveRMSZoneMessage`

### Transport / campus services (19)
- `GET` `/GetCertificateRequest/${c}/${p}/${l}`
- `GET` `/GetDoctorData/${O}/${Z}/${p}/${l}/${c}`
- `GET` `/GetDoctors/${c}/${p}/${l}`
- `GET` `/GetEmergencyExitBlocks/${l}/${p}/${c}`
- `GET` `/GetInventoryReport/${c}/${p}/${l}`
- `GET` `/GetScheduleAppointment/${c}/${p}/${l}/${O}`
- `GET` `/GetStudentNoDueDetails/${p}/${O}/${c}/${l}`
- `GET` `/GetStudentNoDues/${c}/${p}/${l}`
- `GET` `/GetVisitorPassCategory/${p}/${O}/${c}/${l}`
- `GET` `/GetVisitorPassListing/${c}/${p}/${l}`
- `GET` `/GetVisitorPassSubCategory/${p}/${O}/${c}/${l}`
- `POST` `/SaveEmergencyExitInspection`
- `POST` `/SaveVisitorGatePassRequest`
- `GET` `/Student/GetBusRoutes`
- `GET` `/Student/GetPickUpPoint/${c}`
- `GET` `/Student/GetTransportSession`
- `GET` `/Student/Holidays`
- `GET` `/Student/RailwayConcessionLst`
- `POST` `/UpdateVisitorPass`

### EduRev / minors / gamification / wellness (127)
- `GET` `/Admission/GetCandidateDetailsForPhotograph?id=${c}`
- `POST` `/Admission/InsertCandidatePhotograph`
- `GET` `/Admission/OASDeleteUploadedFile?file=${c}&testId=${p}&login=${O}&entryBy=${Z}`
- `GET` `/Admission/OASGetBaseFile?file=${c}`
- `GET` `/Admission/OASGetStudentListForVenue?date=${c}&id=${p}`
- `GET` `/Admission/OASGetVenueListForDate?date=${c}`
- `POST` `/Admission/SaveAdmDoc`
- `POST` `/BackToBasics/BackToBasicsSubmitTestResponse`
- `POST` `/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt`
- `GET` `/BackToBasics/GetAllTopicsListByLoginUser`
- `GET` `/BackToBasics/GetArchievedTopicsListByLoginUser`
- `GET` `/BackToBasics/GetBackToBasicsGetTestDtails`
- `GET` `/BackToBasics/GetBackToBasicsGetTestQuestions?TestID=${c}`
- `GET` `/BackToBasics/GetBackToBasicsGetTopicQuestionAttemptSummary?TopicID=${c}`
- `GET` `/BackToBasics/GetBackToBasicsTopicQuestions?TopicID=${c}`
- `GET` `/BackToBasics/GetBackToBasicsValidateTestKey?TestKey=${c}`
- `POST` `/BackToBasics/MarkTopicAsRead?TopicId=${c}`
- `POST` `/EduRev/${p}`
- `GET` `/EduRev/AchievementTypes`
- `GET` `/EduRev/CartData`
- `GET` `/EduRev/Categories`
- `GET` `/EduRev/CategoryNotes?CategoryId=${c}`
- `GET` `/EduRev/Courses/${l}`
- `GET` `/EduRev/Delete/${c}`
- `GET` `/EduRev/Details/${c}`
- `POST` `/EduRev/EduRevCategories`
- `POST` `/EduRev/EduRevCategoryDetails`
- `GET` `/EduRev/EduRevCoreCourses`
- `GET` `/EduRev/EduRevExtraOptions`
- `GET` `/EduRev/EduRevNonCoreCourses`
- `POST` `/EduRev/FinalSave`
- `GET` `/EduRev/GetAppliedData`
- `POST` `/EduRev/SaveCourseSelection`
- `GET` `/EduRev/SaveReferralPolicyInfo?isChecked=${c}`
- `GET` `/EduRev/SavedData`
- `GET` `/EduRev/Search/${c}`
- `POST` `/EduRev/UploadFile`
- `GET` `/GM`
- `GET` `/Gamification/GamificationGetMonthYear`
- `GET` `/Gamification/GetGamificationLeaderBoard?MonthYear=${c}`
- `GET` `/Gamification/GetGamificationParameterList`
- `GET` `/Gamification/GetGamificationSchoolCurrentStatus?SchoolId=${c}`
- `GET` `/Gamification/GetGamificationSchoolPointsParameterWise?SchoolId=${c}`
- `GET` `/Gamification/GetSchoolList`
- `GET` `/Gamification/GetSchoolPointsDetailsParameterWise?SchoolId=${c}`
- `POST` `/Gamification/InsertGamificationSchoolParameterPoints`
- `GET` `/IQAC/GetEstateEmployeeColorcountReport`
- `POST` `/LE/GetLabEquipmentForMaterial`
- `POST` `/LE/GetLabEquipmentForRepairs`
- `GET` `/LE/GetLabFeedbackCourses`
- `POST` `/LE/GetLabFeedbackData`
- `GET` `/LE/GetLabFeedbackParams`
- `GET` `/LE/GetLabNames`
- `POST` `/LE/GetListOfExperiments`
- `POST` `/LE/InsertLabEquipmentDetails`
- `POST` `/LE/InsertLabExperimentFeedback`
- `POST` `/LE/LabApplication`
- `POST` `/LE/SearchLabsByEquipments`
- `POST` `/LE/SendOtpForLabAccessRequest`
- `POST` `/LE/ValidateOTPs`
- `GET` `/LTFeedback/ListQuestions`
- `POST` `/LTFeedback/SaveFeedback`
- `GET` `/OpenMinorEngineeringMinor/EMTimings`
- `GET` `/OpenMinorEngineeringMinor/GetEmAreaCount/EM`
- `GET` `/OpenMinorEngineeringMinor/GetEmAreaCount/OM`
- `GET` `/OpenMinorEngineeringMinor/GetEngineeringMinorsAreaName/${c}`
- `GET` `/OpenMinorEngineeringMinor/GetEngineeringMinorsDetailInfoOfSeats/EM`
- `GET` `/OpenMinorEngineeringMinor/GetEngineeringMinorsDetailInfoOfSeats/OM`
- `GET` `/OpenMinorEngineeringMinor/GetEngineeringMinorsPreferenceSelection/EM`
- `GET` `/OpenMinorEngineeringMinor/GetEngineeringMinorsPreferenceSelection/OM`
- `GET` `/OpenMinorEngineeringMinor/GetSelectedEngineeringMinorCourse/EM`
- `GET` `/OpenMinorEngineeringMinor/GetSelectedEngineeringMinorCourse/OM`
- `POST` `/OpenMinorEngineeringMinor/InsertEngineeringMinorsSeatsPreference`
- `GET` `/OpenMinorEngineeringMinor/LandingPage/EM`
- `GET` `/OpenMinorEngineeringMinor/LandingPage/OM`
- `GET` `/OpenMinorEngineeringMinor/OMTimings`
- `POST` `/Parent/Check`
- `GET` `/Parent/GetMentorMeetingRemarks`
- `GET` `/Parent/GetParentDashboardDetails`
- `GET` `/Parent/GetPlacementDetails`
- `GET` `/Parent/GetTermResult`
- `POST` `/Parent/GetTurnstileLogs`
- `POST` `/Parent/ParentRMS`
- `POST` `/Parent/SaveHL`
- `GET` `/Parent/StayBP`
- `GET` `/Parent/StudentProgress`
- `POST` `/PhdInduction/FeedbackResponse`
- `POST` `/PhdInduction/GetPhdFeedbackQues`
- `GET` `/PhdInduction/GetPhdInductionDetails`
- `POST` `/Save`
- `POST` `/SaveAppointment`
- `POST` `/SaveLRREFeedbackResponseDetailsByStaff`
- `POST` `/SaveLRREFeedbackSaveConfirmationStatus`
- `POST` `/SaveOMS`
- `POST` `/SaveRMSComplaintForServiceFile`
- `POST` `/SaveRMSRating`
- `POST` `/SaveStudentFeedback`
- `POST` `/SaveStudentInOutLog`
- `POST` `/Staff/CheckAC`
- `POST` `/Staff/DeactivateAtt`
- `POST` `/Staff/Event`
- `GET` `/Staff/GetProfile/${c}`
- `GET` `/Staff/HRDCCourseList`
- `POST` `/Staff/HRDCFeedback`
- `GET` `/Staff/HRDCQuestions`
- `GET` `/Staff/HRDCTrainingAtt`
- `POST` `/Staff/LateReportExam`
- `POST` `/Staff/MarkEventA`
- `POST` `/Staff/MarkHRDCAtt`
- `GET` `/Staff/PEPFaculty?UID=${c}`
- `GET` `/Staff/PEPFacultyClasses?UID=${c}`
- `GET` `/Staff/PEPQuestions`
- `POST` `/Staff/SaveCoordinator`
- `POST` `/Staff/SaveResponse`
- `POST` `/Staff/ScanAC`
- `POST` `/Staff/StaffSearch`
- `GET` `/Staff/StaffSearch/${c}`
- `GET` `/TenToThrive/GetDialogueForStudent`
- `GET` `/TenToThrive/GetPreviousDialoguesForStudent`
- `GET` `/TenToThrive/GetPreviousDialoguesForTeacher`
- `GET` `/TenToThrive/GetStudentListAgainstDialogue?DeliveryId=${c}`
- `GET` `/TenToThrive/GetTenToThriveDialogue`
- `GET` `/TenToThrive/GetTodaysDialogueForStudent`
- `GET` `/TenToThrive/GetTodaysDialogueForTeacher`
- `POST` `/TenToThrive/InsertTenToThriveDelivery`
- `POST` `/Update`
- `POST` `/UpdateAssignTask`

### Other / unclassified (74)
- `POST` ` /Vendor/SaveHKFeedback`
- `GET` `/DisplayHRDCProfile/${p}/${l}/${c}`
- `GET` `/EmployeeLeaveBalanceForService/${l}/${c}/${p}`
- `GET` `/EmployeeLeaveStatusForService/${l}/${c}/${p}`
- `GET` `/EmployeeSalarySheetForServiceNew/${l}/${c}/${p}/${O}`
- `POST` `/GetEmployeesList`
- `GET` `/GetFilledDPR/${l}/${c}/${p}/${O}`
- `GET` `/GetLRREFeedbackCompletedStatusForStudent/${l}/${c}/${p}`
- `GET` `/GetLRREFeedbackPendingStatusForStudent/${l}/${c}/${p}`
- `GET` `/GetLRREFeedbackStatus/${l}/${c}/${p}`
- `GET` `/GetLRREListofLabs/${l}/${c}/${p}`
- `GET` `/GetLRREListofResourcesAll/${l}/${c}/${p}/${O}`
- `GET` `/GetListAdmissionDocument/${c}/${p}/${l}/${l}`
- `GET` `/GetListAdmissionDocument/${l}/${c}/${p}/${O}`
- `GET` `/GetMTSDisplayCategoryList/${O}/${p}/${c}/${l}/3`
- `GET` `/GetMTSMasterCategory/${p}/${c}/${l}/S`
- `GET` `/GetMakeupandAdjustmentforStudents/${c}/${p}/${l}` — resolved: `{token}/{deviceId}/{userId}`, see Makeup section
- `GET` `/GetMyResources/${p}/${c}/${l}`
- `GET` `/GetOMSRequests/${c}/${p}/${l}`
- `GET` `/GetOdlAnnouncementsForService/${c}/${p}/${O}/${l}/null/___`
- `GET` `/GetOdlAnnouncementsForService/${c}/${p}/${O}/null/null/${l}`
- `GET` `/GetOdlAnnouncementsForService/${l}/${c}/${p}/null/null/___`
- `GET` `/GetPhoneDirectory/${c}/${p}/${l}`
- `GET` `/GetStaffMakeupAdjustment/${c}/${p}/${l}` — resolved: `{token}/{deviceId}/{userId}`, see Makeup section
- `GET` `/GetStudentFeedbackData/${l}/${c}/${p}`
- `POST` `/Menu/ChangePwd`
- `POST` `/Student/AddOdlFeedbackResponse`
- `GET` `/Student/CheckAlreadyFilled/${c}`
- `GET` `/Student/DLValues`
- `GET` `/Student/GetCalendar`
- `GET` `/Student/GetDLCount`
- `GET` `/Student/GetDLRequestData`
- `GET` `/Student/GetDriveSummaryAll`
- `GET` `/Student/GetDriveSummaryDetails`
- `GET` `/Student/GetDriveSummaryTotal`
- `GET` `/Student/GetGLFeedbackQues`
- `GET` `/Student/GetPEPAttendance`
- `GET` `/Student/GetProfile`
- `GET` `/Student/GetQuestion`
- `GET` `/Student/GetQuestionCluesByReg`
- `GET` `/Student/GetSDCCourses`
- `GET` `/Student/GetSamplePaper`
- `GET` `/Student/GetVendorSearchWithItem/${c}`
- `GET` `/Student/Heads`
- `GET` `/Student/HostelStudentList`
- `POST` `/Student/MarkAttMM`
- `POST` `/Student/MarkSHA`
- `GET` `/Student/OnLeaveFaculty`
- `GET` `/Student/OtherElectiveCourseTypes`
- `GET` `/Student/OtherElectivesTimings`
- `GET` `/Student/PlacementUnderTaking`
- `POST` `/Student/RegisterParentNumber`
- `POST` `/Student/SaveDLRequest`
- `POST` `/Student/SaveGLFeedbackResponse`
- `POST` `/Student/SaveMeeting`
- `POST` `/Student/SaveOtherElectives`
- `GET` `/Student/SavePU`
- `POST` `/Student/SaveRailwayConcession`
- `POST` `/Student/SaveRating`
- `POST` `/Student/SaveSDCFeedBack`
- `POST` `/Student/SaveStudentContacts`
- `POST` `/Student/SaveTdresult`
- `POST` `/Student/SaveTransport`
- `GET` `/Student/SelectFeedbackQuestions/${c}`
- `GET` `/Student/SelectfeedbackCategory`
- `POST` `/Student/UpdateFileRefdetailsDsr`
- `POST` `/Student/UpdateRating`
- `GET` `/StudentAccountStatmentForServiceNew/${c}/${p}/${O}/${l}`
- `GET` `/StudentAccountStatmentHeadWise/${l}/${c}/${p}`
- `GET` `/StudentOdlCoursesForService/${l}/${p}/${c}`
- `GET` `/StudentPlacementBasicInfo/${c}/${p}/${l}/${O}`
- `GET` `/TrackCertificate/${c}/${p}/${l}`
- `POST` `/UpLoadAdmissionDocument`
- `POST` `/viewdownloadeddocument`

## Non-UMS hosts

### 172.17.18.153:4431  (internal) (1)
- `https://172.17.18.153:4431/api/Student/MarkPlacetA`

### apps.lpuonline.com / www.lpu.in (3)
- `https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee`
- `https://apps.lpuonline.com/webapi/api/DEApp/GetDEPaymentLink?RegistrationNumber={reg}`
- `https://www.lpu.in/frmLoginAccounts.aspx`

### feepayment.lpu.in (1)
- `https://feepayment.lpu.in  (payment gateway)`

### happenings.lpu.in (3)
- `https://happenings.lpu.in/wp-json/wp/v2/media/{id}`
- `https://happenings.lpu.in/wp-json/wp/v2/posts`
- `https://happenings.lpu.in/wp-json/wp/v2/posts?_embed`

### mobileapi.lpu.in (6)
- `https://mobileapi.lpu.in/api/Menu/UPS`
- `https://mobileapi.lpu.in/security/FP`
- `https://mobileapi.lpu.in/security/Validate`
- `https://mobileapi.lpu.in/security/createToken`
- `https://mobileapi.lpu.in/security/createappToken`
- `https://mobileapi.lpu.in/security/createodlToken`

### projectsapi.lpu.in (1)
- `https://projectsapi.lpu.in/api/FaceRecognition/GetMatchingImageMultiple`

### ums.lpu.in/obpapi  (staff OBP) (11)
- `GET` `https://ums.lpu.in/obpapi/api/MeetingMinutes/GetPlannerSessionsMeetings`
- `GET` `https://ums.lpu.in/obpapi/api/MetricAllocation/GetAllocationAllSelective`
- `GET` `https://ums.lpu.in/obpapi/api/MetricAllocation/GetAllocationAuthorityList`
- `GET` `https://ums.lpu.in/obpapi/api/MetricAllocation/GetAllocationHead`
- `GET` `https://ums.lpu.in/obpapi/api/MetricAllocation/GetAllocationLevelsOfMetric?levelid={id}&levelType={t}&assignToType={a}`
- `GET` `https://ums.lpu.in/obpapi/api/MetricAllocation/GetPlannerSessionsForMobileAllocation`
- `GET` `https://ums.lpu.in/obpapi/api/MetricAllocation/GetStageWiseAllocationAuthorityList`
- `POST` `https://ums.lpu.in/obpapi/api/MetricAllocation/SaveOBPAllocation`
- `POST` `https://ums.lpu.in/obpapi/api/OBPDashboard/GetOBPDashboardStaffAllocations`
- `POST` `https://ums.lpu.in/obpapi/api/OBPDashboard/GetOBPDashboardStaffPercentage`
- `POST` `https://ums.lpu.in/obpapi/api/OBPDashboard/GetOBPDashboardStaffStageProgress`


## Phase A — captured field contracts

Fields below are taken from the official v23.53 Angular templates (`.hij(...)`
/ template bindings) and, where noted, from the live API response observed on
2026-12-19.

### `StudentAttendanceForServiceNew/{userId}/{token}/{deviceId}` (array)
CourseCode, CourseName, CourseType, Faculty, Group, Section, Room, RollNumber,
Last_Date, DutyLeave, Total, Total_Attd, Total_Delv, Total_Perc, BatchYear,
Name (plus `Error` — non-empty on error; live response also had `Error: ""`).

### `StudentAttendanceDetailForService/{userId}/{token}/{deviceId}/{courseCode}` (array)
AttendanceCode (`P` present / `A` absent), AttendanceDate (formatted
`EEE,dd MMM, yyyy` by the official app), AttendanceType, AttendanceTime,
BlockReason (`OK` means not blocked), Name (faculty), LoginName (faculty UID).
Official component: `8333.bae7d4fec5235fd2.js`.

### Attendance rectification (all `{token}/{deviceId}/{userId}` order)
- `GET /CheckLeaveAuthorityExists/{token}/{deviceId}/{userId}` → `{ReturnValue: "True"|"False"}`
- `GET /GetAttendanceRectificationReasons/{token}/{deviceId}/{userId}` → array of `{Id, Description}`
- `GET /GetMyAttendanceRectificationRequest/{token}/{deviceId}/{userId}` → array of
  `{RectificationId, Emp_name, EmpCode, RectificationDate, InTime, OutTime, Description, Status}`
  (`3670.d79f763fa836a1ce.js`)
- `GET /GetCurrentDateTime` → `{ReturnValue: <server datetime>}` (used to anchor the default date)
- `POST /SaveAttendanceRectification` body (JSON string in the official wrapper):
  `{AccessToken, deviceId, EmpCode, Type, RectificationDate, ReasonId, Remarks, TimeIn, TimeOut}`
  where `EmpCode = userId`, `Type = "S"`, and the date fields are sent as
  `yyyy-MM-dd HH:mm:ss` (`<date> 00:00:00` for the empty side).
  Response: `{SaveAttendanceRectificationResult: {ReturnValue: <int>}}` — `>= 2` means submitted.
  Reason ids seen in the official component: `9` = missing in-punch (InTime required),
  `10` = missing out-punch (OutTime required).

### Messages
- `GET /StudentMyMessagesForService/{userId}/{token}/{deviceId}` (array):
  Subject, Detail, Announcement, Name, RouteName, SrNo, TotalMessages (+ `Error`).
- `POST /GetMyMessagesHistory` body `{AccessToken, deviceId, LoginName, Subject, Description}`
  → `{GetMyMessagesHistoryResult: [{Subject, Announcement, Detail, RouteName}]}`.
  Official component: `8217.3584c82f0f9a1b14.js`.

### Announcements
- `GET /GetAnnouncementsForServiceNew/{userId}/{token}/{deviceId}/{S|F}` (array):
  AnnouncementId, Category, Description, DisplayByOrder, EntryDate, IsNew,
  IsOdl, RoleType, Subject, Tab; official screen also renders UploadDate,
  Uploadedby, UpdateDate when present.
- `GET mobileapi.lpu.in/api/Announcement/GetAnnouncementDetails?AId=&tbl=`
  with `Authorization: Bearer <token from createToken>` → map (fields read:
  AnnouncementId/AId, Subject/Title, Description/Detail, Attachment/FilePath).

## Phase B — captured field contracts

Verified from the official v23.53 Angular templates (`hij` / `AsE` / `Oqu`
bindings) and component logic. Component files are in `assets/public/`.

### Results & marks (UMS)
- `GET /StudentResultForService/{userId}/{token}/{deviceId}` (array) —
  `RomanTerm`, `CourseCode`, `Course`, `TermPercentOrTGPA`, `GradeOrMarks`
  ("Grade: A+" — official splits on `": "`; full text kept in raw).
  Grouped by `RomanTerm` (`-`, `I`, `II` …). Component `8267.…js`.
- `GET /StudentResultMarksForService/{userId}/{token}/{deviceId}` (array) —
  `Termid`, `CourseCode`, `Coursename`, `ExamType`, `MarksObtd`, `MarksMax`,
  `WMarksObtd`, `WeightMarksMax`. Component `8824.…js`.
- `GET /StudentReappearResultForService/{userId}/{token}/{deviceId}` (array) —
  `Termid`, `RomanTerm`, `CourseCode`, `GradeOrMarks`, `DetailTerm`. `5752.…js`.
- `GET /GetODLStudentAllMarks/{token}/{deviceId}/{userId}` (array) —
  `TermId`, `CourseName`, `MarksType`, `MaximumMarks`, `MarksObtained`,
  `WtMaximumMarks`, `WtMarksObtained`. `7411.…js`.
- `GET /GetStudentAcademicTaskMarks/{token}/{deviceId}/{userId}` (array) —
  `CourseCode`, `Title`, `Category` (Reading / Practical / Assignment),
  `MarksObtained`, `MaxMarks`, `Reason`, `MarksOBT`, `MarksPercentage`,
  `FileUrl`. `158.…js`.
- mobileapi `GET /api/Student/GetStudentMarks` → `{item1: [...]}` — `termId`,
  `courseCode`, `coursename`, `examTypeShortName`, `marksObtd`, `marksMax`,
  `wMarksObtd`, `weightMarksMax`. `9382.…js`.
- mobileapi `GET /api/Student/GetStudentResult` — array; element 0 carries
  `failGradeDescription` and `result`. `5877.…js`.

### Report card (mobileapi, `Authorization: Bearer <NToken>`, `?Reg={userId}`)
Base `https://mobileapi.lpu.in/api/StudentReportCard/` — 13 sections
(`1280.…js`), each returns `{data: [...]}`:
`GetStudentDetails`, `GetStudentSemWiseSummary`, `GetStudentCourseSummary`,
`GetStudentResultSummary`, `GetStuCurrentTermCASummary`,
`GetStuCurrentTermMarksSummary`, `GetStudentCountMentorMeeting`,
`GetStudentMentorMeetingDetails`, `GetStudentContactDetails`,
`GetStudentCallingDetails`, `GetStudentIndisciplineCaseDetails`,
`GetStudentUMCSummary`, `GetStudentUpcomingExams`.
Observed field bindings: `SName`, `School`, `Attended`, `FeeBalance`,
`Fathername`, `Mothername`, `PName`, `RegisterationNumber`, `Snap`,
`Semester`, `Attendance`, `Tgpa`, `MarksObt`, `MarksMax`, `MarksObtained`,
`MaxMarks`, `CourseCode`, `CourseName`, `ExamDate`, `UmcReason`,
`UmcDecision`, `Total`, `notattended`, `CallingType`, `RemarksHeader`,
`Remarks`, `CallCompletedOn`, parents/mentor/HOD/visit address/email/phone
(remaining keys rendered dynamically).
Note: parent accounts (`userId` starting with `P`) strip the leading `P`.

### Admit card
- `GET /GetStudentAdmitCard/{token}/{deviceId}/{userId}` — object `value`
  (or flat): `Name`, `RegdNo`, `PName`, `ECode`, `CenterCode`/`LCCode`,
  `Centername`/`CenterName`, `CenterAddress`, `Courses[]`:
  `CourseCode`, `Term`, `EDate`, `ExamType`, `ReportingTime`, `ExamTimings`.
  `7161.…js`.

### Seating plan, exam attendance, sample paper (mobileapi, Bearer NToken)
- `GET /api/Student/SeatingPlan` (array) — `date`, `time`, `roomNo`,
  `courseCode`, `courseName`, `reportingTime`, `defaulterDetail`. `6582.…js`.
- `GET /api/Student/DisplayExamAttendance` → `{item1: [...]}` — `courseCode`,
  `courseName`, `termId`, `examType`, `examDate`, `examTiming`, `seat`,
  `status`. `7731.…js`.
- `GET /api/Student/GetSamplePaper` → `{item1: [...]}` — `semester`,
  `courseCode`, `courseTitle`, `fileUrl`. `6933.…js`.

### Events
- `GET /GetEventsListingForService/{userId}/F/{token}/{deviceId}` (array) —
  `Title`, `Venue`, `EventDate`, `EventTime`, `Description`/`Content`.
  `3983.…js`.

### Quick quiz
- `GET /GetQuizCount/{token}/{deviceId}/{userId}` (array of subjects:
  `CourseCode`, `CourseName`).
- `GET /GetLectureQuizCount/{token}/{deviceId}/{userId}/{subject}` (pending)
  and `GET /GetQuickQuizCompletedQuizs/.../{subject}` (completed) — `QuizId`,
  `CourseCode`, `LectureType`, `LectureDate`, `LectureFromTime`,
  `NoOfQuestions`, `RightAnswers`, `LectureNumber`, `FacultyLogin`,
  `AlongWithFeedback`. `406.…js`.
- `GET /GetQuickQuizQuestions/{token}/{deviceId}/{userId}/{quizId}/{lectureType}`
  → `{Ratings: [...], Questions: [...]}` with `QuestionText` and
  `options[{Id, OptionText}]`. `5157.…js`.
- `POST /SaveQuickQuizResponse` (body built client-side incl. `XMLData`,
  `QuizId`, `CourseCode`, `LectureDate`, `LectureNumber`, `TeacherId`,
  `LoginName`, `AccessToken`, `deviceId`) → `SaveQuickQuizResponseResult`
  `{ReturnValue, ReturnValue2}`.
- `POST /InsertQuickQuizResponse` — answer submission payload.

## Phase C — captured field contracts (fees)

### UMS endpoints
- `GET /GetFinYearReceipt/{token}/{deviceId}/{userId}` (path order
  `token/deviceId/userId`) — map whose first list key holds `[{YearName}]`
  (`1775.…js`); ODL receipt consumers read `finYears` (list of `{YearName}`)
  and `receiptNumbers` (`[{FinYear, AccountCode, ReceiptNo}]`) (`8272.…js`).
- `GET /StudentAccountStatmentForServiceNew/{userId}/{token}/{deviceId}/{year}`
  (`year` = `YearName`) — array of `YearName`, `Narration`, `Balance`, `Date`,
  `Amount`, `Type`. `1775.…js`.
- `GET /StudentAccountStatmentHeadWise/{userId}/{token}/{deviceId}` — array of
  `Term`, `FeeHead`, `DueAmount`, `PaidAmount`, `Scholarship`,
  `BalanceAmount`; grouped by `Term`; `BalanceAmount == "0"` → Paid else
  Pending (`6379.…js`).
- `GET /GetFeeReceipt/{token}/{deviceId}/{userId}/{AccountCode}/{FinYear}/{ReceiptNo}`
  (path order `token/deviceId/userId` + 3 segments) — `ReceiptNumber`,
  `ReceiptDate`, `RegisterationNumber`, `Paymentmode`, `TotalReceiptAmount`,
  `WordAmount`, `ProgramName`, `OfficialCode`, `Name`, `FatherName`,
  `Feeaccountcode`, `Term`, `Year`, `Dddate`, `Drawnon`, `PayableAt`.
  `8272.…js`.

### mobileapi (Bearer NToken)
- `GET /api/Student/GetFeeBalance` → `{item1: [{balance, lastDate, term}]}`.
- `POST /api/Student/SaveFeeConsent` body `{feePayDate, feeBalance}` →
  `{message}`. `6689.…js`.
- `POST /api/Student/FeeUndertaking` body `{FeeBalance, Remarks}` → `{message}`.
  Reason values from the official template (`8892.…js`):
  `paid_but_not_updated`, `scholarship_not_updated`, `sports_cultural`,
  `term-off`, `scholarship_cancelled`, `pep_fee_pending`, `other` (free text).
- `GET /api/FeeExt/GetFeeExtensionCategory` → `[{id, name}]`.
- `GET /api/FeeExt/GetFeeBalance/{regNo}` → `feeHead`, `term`,
  `feeAccountCode`, `debitAmount`, `creditAmount`, `creditAmountPer`,
  `balanceAmount`, `netBalance`.
- `GET /api/FeeExt/GetFeeSchedule/{regNo}` → `feeHead`, `startDate`,
  `lastDate`, `lateFeeCharges`, `termType`.
- `GET /api/FeeExt/GetFeeDateExtensionRecord/{regNo}` → `requestID`, `feeHead`,
  `term`, `feeExtensionDate`, `category`, `requestBy`, `approvalStatus`,
  `approvedBy`, `approvedFeeExtensionDate`.
- `GET /api/FeeExt/GetFeeExtensionStudentDetails/{regNo}` → `name`, `feeHead`,
  `term`, `feeAccountCode` (+ fee head list).
- `GET /api/FeeExt/GetFeeDateExtensionPopup` — notice text.
- `POST /api/FeeExt/SaveStudentFeeExtension` body
  `{RegNo, FeeExtDate, FeeAccountCode, TermID, Reason, Category}`.
- `POST /api/FeeExt/UpdateStudentFeeExtensionConsent` body
  `{FeeExtensionID}`. `7577.…js`.

### DEApp (apps.lpuonline.com, Bearer NToken)
- `POST https://apps.lpuonline.com/webapi/api/DEApp/GetDEContinueFee` body
  `{regno}` → `{feeDetails: {message, lst: {programFee, examFee, latefee,
  registrationNumber, studentName, admissionSession, …}}, userPaids: [...]}`;
  official computes `caTotalFee = programFee + examFee + latefee` (`6549.…js`).
- `GET https://apps.lpuonline.com/webapi/api/DEApp/GetDEPaymentLink?RegistrationNumber=&StudentName=&Email=&Mobile=&caTotalFee=&frmcontinuefee_Session=`
  → `{feeDetails: {message, paymentLink}}`.

## Phase D — captured field contracts (campus services)

### Library
- `GET /GetLibraryLocation/{token}/{deviceId}/{userId}` — raw object (rendered dynamically). `5207.…js`.
- `GET /GetLibraryBookSearch/{token}/{deviceId}/{userId}/{library}/{title}/{author}`
  (`library` default `ALL`; title/author default `-`) — array of `TitleId`,
  `Title`, `AuthorName`, `PublicationYear`, `Library`. `5207.…js`.
- `GET /GetLibraryBookDetail/{token}/{deviceId}/{userId}/{titleId}/{library}`
  — book status object. `5207.…js`.
- `GET /GetUserLibraryBook/{token}/{deviceId}/{userId}` — array of `Title`,
  `Author`, `Library_Location`, `AccNo`, `DaysLeft`, `Due_Date`. `2983.…js`.
- mobileapi `GET /api/Student/GetLibraryData` → `{LibraryData: [{bookTitle,
  accession, author, location, daysleft, issueDate, returnDate}]}`. `55.…js`.

### Hostel / leave (mobileapi, Bearer NToken)
- `GET /api/HL/GetLeaveBalance/1` (casual) and `/3` (night) → `{item1: [{total,
  availed, balance}]}`. `4848.…js`.
- `GET /api/HL/GetLeaveRecord` — rows with `name`, `leaveType`, `status`,
  `checkIn`, `checkOut`, `dateOfLeaving`, `dateOfReturn`, `reasonType`.
- `GET /api/HL/GetLeaveType` — leave types.
- `GET /api/HL/GetReasonType/{leaveTypeId}`, `GET /api/HL/GetLeaveTypeDates/{leaveTypeId}`,
  `GET /api/HL/GetLeaveGateStatus?leavetypeid={id}`, `GET /api/HL/GetStudentInfo`
  (OTPCheck), `GET /api/HL/GenerateLeaveOTP`, `GET /api/HL/ValidateLeaveOTP/{otp}`,
  `POST /api/HL/InsertLeaveApplication` (SaveLeave), `POST /api/HL/CancelLeaveStatus`,
  `POST /api/HL/ConvertLeaveApplication`, `POST /api/HL/ExtendLeaveApplication`.
- `GET /api/Student/GetHostelAtt` — rows `roomNumber`, `studentName`, `vid`,
  `attendanceCode`, `roomNo`, `verificationId` (+ `TotalCount`). `3333.…js`.
- `POST /api/Student/HostelEntryExit` (HostelScanQr).

### Placement (UMS + mobileapi)
- `GET /GetPlacementDetails/{userId}/{token}/{deviceId}` and
  `GET /GetRecentDrives/{userId}/{token}/{deviceId}` and
  `GET /GetDriveResult/{userId}/{token}/{deviceId}` — `CompanyName`,
  `DriveCode`, `Venue`, `StreamName`, `SalaryPackage`, `Stream`, `DriveDate`,
  `Selected`. `6529.…js`.
- `GET /GetDrivesandRounds/{token}/{deviceId}/{userId}` — `DriveCode`,
  `Rounds[{RoundName, …}]`; `GET /GetPreviousRounds/{token}/{deviceId}/{userId}/{driveId}/{roundId}`. `6105.…js`.
- `GET /GetPlacementSelectionStatus/{token}/{deviceId}/{userId}` — rows with
  `Name`, `RegistrationNumber`, drive/round info. `9723.…js`.
- mobileapi `GET /api/Student/GetDriveSummaryAll` / `GetDriveSummaryTotal` —
  `driveType`, `eligible`, `registred`, `participated`, `resultDeclared`,
  `selected`, `companyName`, `salaryPackage`. `8706.…js`, `7794.…js`.

### Transport (mobileapi, Bearer NToken)
- `GET /api/Student/GetBusRoutes` → `{item1: [{routeId, routeName, annualFee,
  sessionName}]}`.
- `GET /api/Student/GetPickUpPoint/{routeId}` → `{item1: [{stationId,
  stationName, charges}]}`.
- `GET /api/Student/GetTransportSession` → `{item1: [{transportSessionID,
  trasportSession, cityFullName, stationName, feeCharges}]}`. `4108.…js`.

### Doctor appointment
- `GET /GetDoctors/{token}/{deviceId}/{userId}` — `Specialization`,
  `SpecializationId`, `DoctorName`, `Name`, `UmsId`.
- `GET /GetDoctorData/{token}/{deviceId}/{userId}/{doctorId}/{M-D-YYYY}` —
  slots `Day`, `FromTime`, `ToTime`, `Name` (`6127.…js`; date format is
  `month-day-year` without padding).
- `POST /SaveAppointment` body `{AccessToken, deviceId, LoginName, Name,
  DoctorName, SelectedDate, DoctorId, SelectedSlot, Description}` →
  `{SaveAppointmentResult: {ReturnValue}}`.

### Visitor gate pass
- `GET /GetVisitorPassCategory/{token}/{deviceId}/{userId}/{loginType}` (loginType `S`) — categories.
- `GET /GetVisitorPassSubCategory/{token}/{deviceId}/{userId}/{categoryId}`. `3437.…js`.
- `GET /GetVisitorPassListing/{userId}/{token}/{deviceId}` — `GatePassNo`,
  `ScheduledDate`, `Name`, `NumberOfPersons`, `Address`, `Phone`,
  `EarlierVisit`, `VehicleType`, `VehicleNo`, `PurposeOfVisit`,
  `ScheduledTime`, `DatetimeOut`, `IsCancelled`, `CategoryName`, `Hostel`, `room`.
- `POST /SaveVisitorGatePassRequest` (body = gate pass data).
- `POST /UpdateVisitorPass` body `{AccessToken, deviceId, LoginName,
  VisitorID, Action: "C"}` → `{UpdateVisitorPassResult: {ReturnValue}}`.

### No dues
- `GET /GetStudentNoDues/{userId}/{token}/{deviceId}` → `{NoDueId: [...]}`.
- `GET /GetStudentNoDueDetails/{token}/{deviceId}/{userId}/{noDueId}` —
  `Clearance`, `ResponsilbeDepartment`, `AuthorityName`, `AuthorityRemarks`,
  `RemarksBy`, `RemarksTimestamp`, `Status`, `ResponsiblePerson`, `Name`,
  `ContactNo`, `NoDueSheet`, `Additional`. `6780.…js`.

### Inventory
- `GET /GetInventoryReport/{token}/{deviceId}/{userId}` — `Sno`, `Code`,
  `ItemDescription`, `ItemType`, `Qty`, `UOM`. `6489.…js`.

### Certificates
- `GET /GetCertificateRequest/{token}/{deviceId}/{userId}` →
  `{user: {Name, FatherName, MotherName, DegreeName, ProgramName}, Grades: [...],
  GradeCount, Defaulters: [{Grade, DefaulterReason, MarkedDate}]}`. `3291.…js`.

### Mess & laundry (mobileapi, Bearer NToken)
- `GET /api/Mess/GetMeals`, `GET /api/Mess/Log`, `POST /api/Mess/MessResponseQR`.
- `GET /api/Vendor/GetLaundryItem`, `GET /api/Vendor/StudentLaundryList` —
  `name`, `hostel`, `totalItems`, `laundryDate`, `tokenNo`, `status`.
  `7320.…js`.

## Phase E — captured field contracts (RMS, minor polling, EduRev, gamification, TenToThrive, feedback)

### RMS
- `GET /GetRMSViewResponseForService/{userId}/{token}/{deviceId}` (UMS; call
  `(userid, deviceid, token)` → template `${l}/${p}/${c}`) — `Id`, `Subject`,
  `Description`, `Remarks`, `OrginDate`. `2825.…js`.
- mobileapi (Bearer NToken): `GET /api/RMS/GetRMSByUserId` (history),
  `GET /api/RMS/GetRMSHistory?messageId={id}`, `GET /api/RMSTouch/GetRMSCategories`,
  `GET /api/RMSTouch/RMSMasterCategory?categorytype=S`,
  `GET /api/RMSTouch/RMSSubCategoryAll?categoryid={id}`,
  `GET /api/RMSTouch/RMSGetCatSubCat?categoryid={c}&subcategoryid={p}`,
  `GET /api/RMSTouch/RMSGetRMSSubBlock/{id}`,
  `GET /api/RMSTouch/RMSGetRooms`, `GET /api/RMSTouch/LowRatingReasons`,
  `GET /api/RMSTouch/RMSHostel`, `GET /api/RMSTouch/RMSLpuTouchDisplayBlockName`,
  `GET /api/RMSTouch/GetMtsParentSupportRMS`,
  `POST /api/RMSTouch/CaptureParentRMS`.

### Teacher on leave
- `GET /api/Student/OnLeaveFaculty` (Bearer NToken) — rows `courseCode`,
  `teacherName`, `section` (`8452.…js`).

### Minor polling (`/api/OpenMinorEngineeringMinor/*`, Bearer NToken, area EM|OM)
- `GET …/EMTimings` or `…/OMTimings`.
- `GET …/GetEmAreaCount/EM` or `…/OM`.
- `GET …/GetEngineeringMinorsPreferenceSelection/EM|OM` — rows `areaName`,
  `areaCount`, `isUpcoming`, `totalSeats`, `pref1Seats`, `selectionCriteria`,
  `percent`, `cgpA0to3pt99`, `cgpA4to5pt99`, `cgpA6to7pt99`, `cgpAgteq8`.
  `1367.…js`.
- `GET …/GetSelectedEngineeringMinorCourse/EM|OM`,
  `GET …/GetEngineeringMinorsDetailInfoOfSeats/EM|OM`,
  `GET …/GetEngineeringMinorsAreaName/{id}`, `GET …/LandingPage/EM|OM`,
  `POST …/InsertEngineeringMinorsSeatsPreference`.

### EduRev (`/api/EduRev/*`, Bearer NToken)
- `GET /api/EduRev/Categories` (official wrapper is POST `EduRevCategories`),
  `GET /api/EduRev/CategoryNotes?CategoryId={id}`,
  `GET /api/EduRev/EduRevCoreCourses`, `GET /api/EduRev/EduRevNonCoreCourses`,
  `GET /api/EduRev/EduRevExtraOptions`, `GET /api/EduRev/GetAppliedData`,
  `GET /api/EduRev/SavedData`, `GET /api/EduRev/CartData`,
  `GET /api/EduRev/AchievementTypes`, `GET /api/EduRev/Search/{query}`,
  `POST /api/EduRev/FinalSave`, `POST /api/EduRev/SaveCourseSelection`,
  `GET /api/EduRev/SaveReferralPolicyInfo?isChecked={v}`,
  `POST /api/EduRev/UploadFile`, `POST /api/EduRev/EduRevCategories`,
  `POST /api/EduRev/EduRevCategoryDetails`, `GET /api/EduRev/Details/{id}`,
  `GET /api/EduRev/Delete/{id}`. Category bindings: `uid`, `name`,
  `categoryTitle`, `program` (`1324.…js`).

### Gamification (`/api/Gamification/*`, Bearer NToken)
- `GET /api/Gamification/GetSchoolList` — rows `monthText`, `schoolRank`,
  `schoolName`, `schoolPoints` (`382.…js`).
- `GET /api/Gamification/GetGamificationParameterList`,
  `GET /api/Gamification/GamificationGetMonthYear`,
  `GET /api/Gamification/GetGamificationLeaderBoard?MonthYear={v}`,
  `GET /api/Gamification/GetGamificationSchoolCurrentStatus?SchoolId={id}`,
  `GET /api/Gamification/GetGamificationSchoolPointsParameterWise?SchoolId={id}`,
  `GET /api/Gamification/GetSchoolPointsDetailsParameterWise?SchoolId={id}`,
  `POST /api/Gamification/InsertGamificationSchoolParameterPoints`.

### TenToThrive (`/api/TenToThrive/*`, Bearer NToken)
- `GET /api/TenToThrive/GetTodaysDialogueForStudent`,
  `GET /api/TenToThrive/GetDialogueForStudent`,
  `GET /api/TenToThrive/GetPreviousDialoguesForStudent` — rows `lectureDate`,
  `lectureTime`, `courseCode`, `section`, `dialogueType`, `studentYear`,
  `dialogue`, `objective` (or nested `result.{...}`) (`6805.…js`).
- `GET /api/TenToThrive/GetTenToThriveDialogue`,
  `GET /api/TenToThrive/GetStudentListAgainstDialogue?DeliveryId={id}`.

### Feedback
- UMS `GET /GetStudentFeedbackData/{userId}/{token}/{deviceId}` →
  `{Questions: [...], Schedule: ...}` (`2873.…js`).
- mobileapi (Bearer NToken): `GET /api/Student/SelectfeedbackCategory`,
  `GET /api/Student/SelectFeedbackQuestions/{categoryId}`,
  `GET /api/Student/GetGLFeedbackQues` (`glName`, `description`),
  `GET /api/LTFeedback/ListQuestions`, `GET /api/Student/GetQuestionCluesByReg`
  (`clue`, `studentcoursecode`, `studentsection`, `Totalcoins`),
  `POST /api/Student/SaveGLFeedbackResponse`, `POST /api/Student/SaveSDCFeedBack`,
  `POST /api/LTFeedback/SaveFeedback`, `POST /api/Student/SaveTdresult`,
  `POST /SaveStudentFeedback` (UMS, JSON string body).

## Phase F — polish & remaining write-flow payloads

### Verified write payloads (from official bundle)
- **Leave application** (`POST /api/HL/InsertLeaveApplication`, Bearer NToken;
  official wrapper `SaveLeave(SaveObj, token)` → `postDataWithToken(url, token, SaveObj)`):
  body `{fromDate, leaveType, relativeNo, resonOfLeaving, toDate, visitPlace,
  address, OTP}` — `4848.…js`. `fromDate`/`toDate` are `yyyy-MM-dd HH:mm`.
  Related: `GET /api/HL/GenerateLeaveOTP`, `GET /api/HL/ValidateLeaveOTP/{otp}`,
  `POST /api/HL/CancelLeaveStatus` body `{leaveid}`.
- **Visitor gate pass** (`POST /SaveVisitorGatePassRequest`, body = `gatepassdata`,
  no token in URL): `{AccessToken, deviceId, LoginID, ScheduledDate,
  VisitorName, VisitorAddress, VisitorPhone, VehicleType, VehicleNo,
  PurposeVisit, ScheduledTime, ToWhomVisit, EarlierVisit, VehicleModel,
  NumberOfPersons, SubCategoryId, MiscCategoryDetail, MiscSubCategoryDetail,
  VisitorEmail, UserType, ValidUpTo, IsGuestRoom, GuestRoomDetail}` —
  `3437.…js`. `VehicleType` options: `2 Wheelers`, `4 Wheelers`, `No Vehicle`.
- **Sample papers** (`GET /api/Student/GetSamplePaper`) grouped by `semester`.

### Phase F UI polish
- `MenuRouter.catalog()` merges the UMS `MenuList` with built-in feature entries
  (deduped) — used by dashboard, search overlay and Quick Access settings.
- Search overlay shows the full catalogue when the query is empty, category
  labels and feature icons; `PopScope` replaces deprecated `WillPopScope`.
- Quick Access settings lists every built-in screen, shows pinned count and has
  a Reset-to-default action.
- Settings: real `CacheService().invalidateAll()` for Clear Cache, persisted
  notifications toggle, Feedback opens the Feedback screen, new Shortcuts
  section (Result & Marks, Timetable, Attendance, Fees, Library).
- Profile: pull-to-refresh (`fetchProfile(forceRefresh: true)`) and an
  "All Profile Fields" sheet listing every raw key returned by the profile API.

## Write-flow payloads wired after Phase F

- **Quick quiz ratings** — `POST /SaveQuickQuizResponse` body
  `{XMLData, QuizId, CourseCode, LectureDate, LectureNumber, TeacherId
  (=FacultyLogin), LoginName, AccessToken, deviceId}`; XMLData:
  `<DocumentElement><QuizResponseTable><QuestionId>..</QuestionId><OptionId>..</OptionId><TimeRemaining>0</TimeRemaining></QuizResponseTable>…</DocumentElement>`
  → `{SaveQuickQuizResponseResult: {ReturnValue, ReturnValue2}}` (`5157.…js`).
- **Quick quiz answers** — `POST /InsertQuickQuizResponse` body
  `{XMLData, QuizId, LoginName, AccessToken, deviceId}` (same XML with
  `<TimeRemaining>` per question) → `{InsertQuickQuizResponseResult: {ReturnValue, ReturnValue2}}`
  (`2474.…js`). AccessToken = UMS token.
- **Student feedback** — `POST /SaveStudentFeedback` (UMS, JSON string body):
  `{ScheduleId, QId1, Rating1, QId2, Rating2, QId3, Rating3, Remarks, RegNo,
  AccessToken, DeviceId}` → `{ReturnValue}` (>0 saved). Schedule rows:
  `{Id, ClassDate, AttendanceType, CourseCode, FacultyLogin, date}`; question
  rows `{Id, Question, Type}` (filtered `Type == AttendanceType`); ratings 1–5
  (`2873.…js`).
- **GL feedback** — `GET /api/Student/GetGLFeedbackQues` →
  `{guestLectures: [{id, glName, description}], feedbackQuestions:
  [{pid, qno, controlType, question}]}`; controlType `RadioButton` uses
  [Strongly Agree, Agree, Neutral, Disagree, Strongly Disagree], `R %` uses
  [90%-100% … 50%-59%], `TextBox` free text. Submit:
  `POST /api/Student/SaveGLFeedbackResponse` body `{masterId: lecture.id,
  glFeedbackResponses: [{qId: pid.toString(), response}]}` → `{message}`
  (`3927.…js`).
- **RMS create** — `POST /api/RMSTouch/RMSMtsInsertMessage` (Bearer) body =
  `maintenance` object (`643.…js`): filename, ext (`JPEG`), LoggedBy, orgindate,
  type (`E`), messagetype, subject, description, status (`O`), catsubcatId,
  priority (`M`), categoryid, block, roomno, aoinspectstatus, mode (`Online`),
  opertorremarks, opertaorlogin, isread, subblock, contactno, etype,
  availabledate, availabletime, brandname, specificcategory, ishiderms, modeid,
  ticketno, eventName, coordinatorName, eventDate. Required: messagetype,
  contactno, subject, description, categoryid, catsubcatId.
- **RMS rating** — `POST /api/RMSTouch/SaveRating` (Bearer) body
  `{messageId, rating, lowReason, remarks}` → `{message}` (`8476.…js`).
- **Laundry** — `POST /api/Vendor/SaveLaundry` (Bearer) body `{deviceId,
  items: [{itemId, itemCount}]}` → `{item1: [{qrCodeString, message}]}`;
  `POST /api/Vendor/CancelLaundry` body `{Id, Remarks}` (`7320.…js`).
- **Mess scan** — `POST /api/Mess/MessResponseQR` (Bearer) body `{MealName
  (BreakFast|Lunch|Dinner|Tea), MessName, DeviceId}` → `{item1:
  [{mealDate, mealTime, studentName, …}]}` (`3415.…js`).

## Remaining feedback / TD / RMS-rating payloads wired

- **ODL feedback** (`8759.…js`): `GET /api/Student/SelectfeedbackCategory` →
  `{item1: [{id, description}]}`; `GET /api/Student/SelectFeedbackQuestions/{categoryId}`
  → `{item1: [{id, description}]}`; per-question rating 1–5; submit
  `POST /api/Student/AddOdlFeedbackResponse` body
  `{odlFeedbackResponsesDetail: [{questionId, response, remarks, deviceType}]}`
  → `{message, status}`.
- **SDC / skill feedback** (`3724.…js`): `GET /api/Student/GetSDCCourses` →
  `{item1: [{courseCode, courseName, …}]}`; `GET /api/Student/GetQuestion` →
  `{item1: [{pid, description}]}`. Special pids: `1305` = overall outcome
  (Strongly Disagree / Disagree / Neutral / Agree / Strongly Agree),
  `100000` = free-text; other pids = 1–5 rating (Response = String(r)).
  Submit `POST /api/Student/SaveSDCFeedBack` body
  `{CourseCode, ClassDate, XmlData: [{QId, Response}]}` → `{message, status}`.
- **TD clues** (`381.…js`): `GET /api/Student/GetQuestionCluesByReg` →
  `{item1: [{clue, courseCode, section, coins, studentcoursecode,
  studentsection, Totalcoins, clueID?}]}`; submit
  `POST /api/Student/SaveTdresult` body `{clueID, answer}` → `{message}`.
- **RMS rating** (`8476.…js`): `POST /api/RMSTouch/SaveRating` body
  `{messageId, rating, lowReason, remarks}` → `{message}`; low reasons from
  `GET /api/RMSTouch/LowRatingReasons`; when rating ≤ 2 a low reason is
  required ("Other" → free-text reason).

## Feedback-by-reference + quiz timer

- **Feedback by reference (DSR)** (`6502.…js`, mobileapi Bearer NToken):
  - `GET /api/Student/GetStudentRefDsr` → `{item1: [{name, registerationNumber,
    progname, refNo, request_Date, completion, concernDept, …}]}`.
  - `GET /api/Student/GetStudentrefDetailsDsr?RefNo={refNo}` →
    `{item1: [{refNo, …}]}`.
  - `POST /api/Student/UpdateFileRefdetailsDsr` body
    `{rating (1-5), help ("Yes"|"No"), studentRemarks, refNo}` → `{message}`.
- **Quick quiz timing**: each question may carry `TimeAllowedInSeconds`
  (`2474.…js`); the app counts down per unanswered question and sends the
  remaining seconds as `<TimeRemaining>` in `/InsertQuickQuizResponse`
  (ratings always send `0`).
- `LTFeedback/ListQuestions` + `LTFeedback/SaveFeedback` have no consumer chunk
  in the shipped v23.53 bundle (payload not statically verifiable → not wired).

## BackToBasics / exam tasks / directory / holidays / appointments

- **BackToBasics** (mobileapi `/api/BackToBasics/*`, Bearer NToken):
  - `GET /api/BackToBasics/GetAllTopicsListByLoginUser` and
    `GetArchievedTopicsListByLoginUser` → `{item1: [{topicID,
    topicDescription, topicDate, link, tip, isAttempt, topicRead}]}`
    (`7186.…js`).
  - `POST /api/BackToBasics/MarkTopicAsRead?TopicId={id}` body `{}`.
  - `GET /api/BackToBasics/GetBackToBasicsGetTestDtails` → `{item1: [{testId,
    testName, testTime, numberOfQuestions, startDateTime, endDateTime,
    canStart, attemptMessage}]}` (`1838.…js`).
  - `GET /api/BackToBasics/GetBackToBasicsValidateTestKey?TestKey={key}`.
  - `GET /api/BackToBasics/GetBackToBasicsGetTestQuestions?TestID={id}` →
    `{item1: [{questionId, questionDescription, optionsList: {Options:
    [{OptionId, OptionDescription}]}}]}` (`4775.…js`).
  - `POST /api/BackToBasics/BackToBasicsSubmitTestResponse` body
    `{TestID, TimeRemaiing, QuestionList: [{questionId, optionId}]}`
    (note the official `TimeRemaiing` spelling) →
    `{item1: [{returnMessage, isSubmitted}]}`.
  - `GET /api/BackToBasics/GetBackToBasicsTopicQuestions?TopicID={id}` →
    same question/options shape (`2896.…js`).
  - `POST /api/BackToBasics/BackToBasicsSubmitTopicQuestionAttempt` body
    `{topicID, questionList: [{QuestionId, OptionId}]}` →
    `{item1: [{returnMessage, isSubmitted}]}`.
  - `GET /api/BackToBasics/GetBackToBasicsGetTopicQuestionAttemptSummary?TopicID={id}`
    → `{summary: {totalAttempted, rightAttempt}}`.
- **Exam tasks** (UMS): `GET /GetExminationTasks/{token}/{deviceId}/{userId}`
  (call order `userid, token, deviceid` with template `${c}/${p}/${l}`) → rows
  `{Title, Value, Total, Option}`; `GET /GetExminationData/{token}/{deviceId}/
  {userId}/{duty}` → `{Title, Value}` rows (`2407.…js`).
- **Appointments** (UMS): `GET /GetScheduleAppointment/{token}/{deviceId}/
  {userId}/{search}` → rows `{PersonName, DateOfAppointment, AppointmentWith,
  Purpose, EntryDate, TimeRequested, Status}` (`4435.…js`).
- **Phone directory** (UMS): `GET /GetPhoneDirectory/{token}/{deviceId}/{userId}`
  → rows `{Name, PhoneNumbers, …}` (`3219.…js`).
- **Holidays** (mobileapi): `GET /api/Student/Holidays` → `{item1:
  [{holiday, holidayDate}]}` (`1853.…js`).
- `SavePlacementAttendance` / `SaveManualPlacementAttendance` /
  `SavePlacementResult` are **staff-side** attendance-marking endpoints
  (`9723.…js`, `9715.…js`) — not part of the student surface.
