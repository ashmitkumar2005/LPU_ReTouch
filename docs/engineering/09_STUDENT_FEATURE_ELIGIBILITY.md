# 09 — Student Feature Eligibility, Feature Audit and Menu Visibility (Phase 05B.2B)

Status: **Phase 05B.2B complete for implementation + automated verification; physical-device
verification pending (no Android device attached at verification time).** Changes are
uncommitted in the working tree on top of Phase 05B.2A commit `7d3c5dd`
(`fix: add quiz submission safety guards`). Phase 05B.2C (BackToBasics), 05B.3 (financial),
05B.4 (remaining submission screens) and Phase 06 are **not started**; no commit or push was
performed.

This phase replaces the previously planned attendance-rectification submission migration with a
student eligibility/feature-audit/visibility correction phase. Attendance rectification source
and service code are preserved unchanged; it is classified as a confirmed faculty/employee
workflow and hidden from regular student navigation, search, Quick Access and stale-shortcut
routing. No rectification network call is made by student attendance browsing.

---

## 1. Evidence hierarchy and constraints

Classification used the following evidence, in order:

1. Official Android bundle extracted read-only from XAPK `LPU+Touch_23.53_APKPure.xapk` into
   `/tmp/opencode/xapk_audit/assets/public/` (original archive untouched). Official role
   selection uses stored `getUserType()` (`Student`, `eStudent`, `Staff`, Candidate/Parent) and
   server `MenuList` entries are role-filtered.
2. Official dashboard/menu/feature chunks: regular student dashboard `7813*.js` exposes
   `student-attendance`, `student-result`, `student-timetable`, `sitting-plan`,
   `certificate-request`, `student-assignment-marks`, `library-search`, `fee-statement`,
   `events`, `lab-picker-rating`, `rms-requeststatus`, `student-thrive-dashboard`,
   `student-back-to-basics`, `phd-induction-one`, `edu-revolution-start`,
   `student-fee-payment`, `student-feedback`, etc. ODL dashboard `1025/3786*.js` exposes
   `odl-mycourses`, `odl-rms`, `odl-viewgrads`, `odl-viewmarks`, `odl-feepayment`,
   `odl-feedback`; staff dashboard `6193*.js` exposes `staff-attendance`, `newattendance`,
   `leave-status`, `pdl-request`, `dpr`, `sitting-plan-scanner`, etc. Staff tabs
   `3577*.js` contain `call-directory`; `3219*.js` maps `app-call-directory`.
3. Official feature chunks: attendance rectification `1399*.js`/`3670*.js`
   (`AttendanceRectificationPageModule`) checks stored staff data (`StaffType == "Security"`/staff
   data) and is employee-facing. `2407*.js` (`ExaminationTasksPageModule`,
   `examination-tasks`) shows duty/duties selection and "No examination tasks assigned at the
   moment", using `menuService.currentMenudescription`; no explicit role check exists in the
   chunk (evidence limitation recorded). `6489*.js` (`InventoryReportPageModule`,
   `inventory-report`) renders Consumable/Transferable/Fixed inventory reports with no explicit
   role check. `4435*.js` (`OmsAppointmentPageModule`, `oms-appointment`) uses
   `GetAllActiveEmployees`, `GetScheduleAppointment`, `GetOMSRequests`, `SaveOMS` with no explicit
   role check. `6549*.js` (`OdlFeepaymentPageModule`, `odl-feepayment`) is the DEApp/ODL Continue
   Fee flow.
4. Local implemented screens/services and `docs/engineering/00_PROJECT_BASELINE.md` /
   `docs/OFFICIAL_API_INVENTORY.md` contracts. No API fields, responses or eligibility endpoints
   were invented; no live API probing was performed.
5. Unknown/unmatched titles default to **unverified and visible** so a new server menu never
   silently disappears. No verified role flag is available in `AuthService` (`lpu_token`,
   `lpu_userId`, `lpu_password`, `lpu_deviceId`, `lpu_user`, `lpu_menus` only), so there is no
   fabricated role flag, schema/storage migration or startup eligibility request; the policy
   defaults to `FeatureRole.student` and accepts an explicit role for tests/future use.

No new dependencies, network eligibility calls, role-flag fabrication, global state migration,
polling, startup calls, caches, animations or redesign were introduced. Existing unrelated
untracked files (`LPU+Touch_23.53_APKPure.xapk`, `ai-essay.md`, `prototype/`, `test/failures/`)
were preserved untouched. Goldens were not regenerated and remain unchanged.

---

## 2. Classification matrix (audit result)

Policy definitions live in `lib/utils/feature_eligibility.dart`
(`FeatureClassification`, `FeatureEligibility`, `StudentFeatureEligibility`). Roles are
`student`, `employee`, `odl`. Normalized alias matching is lowercase alphanumeric only.

| Feature/workflow (aliases) | Classification | Student visibility | Evidence / rationale |
|---|---|---|---|
| Announcements (`Announcement`), Messages (`Message`), Attendance (`student-attendance`), Time table (`Timetable`, `student-timetable`), Result (`Results`, `student-result`), View Marks, Report Card, Admit Card, Exam Attendance, Events, Fee Statement (`Fee Status`, `fee-statement`), Fees, Fee Balance, Fee Receipt(s), Assignment (CA) (`student-assignment-marks`), Make Up Adjustment (`Makeup`, `makeup-adjustment`), Feedback (`Student Feedback`, `student-feedback`) | `coreStudent` | Visible | Official regular student dashboard/tabs and mandatory feedback prompt expose these student workflows; implemented screens preserved. |
| Seating Plan (`Sitting Plan`, `sittingplan`), Quick Quiz, Fee Extension (`FeeExt`), Fee Undertaking, Library (`Library Record`, `library-search`), Hostel & Leave, Placement/Direct Placement Drive, Transport, Doctor Appointment/Uni Hospital (`doctor-appointment`, `book-appointment`), Visitor Gate Pass, No Dues, Certificates (`Certificate Request`), Mess & Laundry, RMS variants (`Log RMS Request`, `RMS Request Status`, `RMSMaintenance`, `Native RMS*`), Teacher on Leave, Minor Polling/Open Minor/Elective Polling, EduRev (`Student EduRevolution`, `EduRevolution`, `studentedrev2/3`), Gamification (`Game Dashboard`, `Game Coins Ledger`, `Game Leadboard`, `Game Parameters`, `Game Points Detail`), TenToThrive/Student Thrive, Sample Papers, E-Content, E-Books, BackToBasics variants, Holidays (`Holiday List`, `holiday-list`, `Holidays List`), LT/Skill/Inspection/Student Query Feedback | `conditionalStudent` | Visible | Student-facing workflows applying only to some programmes, courses, hostellers or cohorts; official dashboard links exist for the group (e.g. `sitting-plan`, `library-search`, `student-thrive-dashboard`, `student-back-to-basics`). Official `/api/Student/Holidays` exists (`1853*.js`); holiday route chunk evidence was not found, so Holidays stays explicitly conditional/visible (limitation). Keep visible with existing empty state; no eligibility probing or fabricated availability. |
| Help Desk (`help-desk`) | `shared` | Visible | Shared workflow with no evidence of a student-excluding role restriction. |
| Attendance Rectification (`AttendanceRectification`, `Previous Attendance Rectification`, `attendance-rectification`, `previous-attendance-rectification`, `Rectification`) | `facultyEmployee` | **Hidden** | Official `1399/3670*.js` checks stored staff data (`StaffType == "Security"`/staff data); employee rectification flow. Source/service preserved. Student `AttendanceScreen` edit-calendar entry removed; aliases blocked from navigation/search/Quick Access/stale shortcuts; no rectification network calls while browsing attendance. |
| Exam Tasks (`Examination Tasks`, `Examination Task`, `Exam Task`, `GetExminationTasks`, `GetExminationData`, `examination-tasks`, `examination-data`) | `facultyEmployee` | **Hidden** | Official `2407*.js` (`ExaminationTasksPageModule`) is duty-selection/exam-duty workflow; no explicit role check found in chunk (documented limitation). Hidden from student surfaces; screen preserved. |
| Phone Directory (`Directory`, `Contact Directory`, `Call Directory`, `call-directory`, `app-call-directory`) | `facultyEmployee` | **Hidden** | Official staff tabs `3577*.js` contain `call-directory`; `3219*.js` maps `app-call-directory`. Hidden from student surfaces; screen preserved. |
| Continue Fee (`Continue Fees`, `DEApp`, `ODL Fee Payment`, `Fee Payment`, `Student Fee Payment`, `odl-feepayment`, `student-fee-payment`, `GetDEContinueFee`), ODL Feedback (`odl-feedback`, `odl-tabs`), ODL dashboard aliases (`odl-mycourses`, `odl-rms`, `odl-viewgrads`, `odl-viewmarks`) | `otherRole` (ODL/eStudent) | **Hidden** for regular student (visible to `odl` role in policy) | Official `6549*.js` (`OdlFeepaymentPageModule`) and ODL dashboard `1025/3786*.js` expose these to eStudent/ODL; regular student `7813*.js` has no Continue Fee/`odl-feepayment` link. Note: official regular student `7813*.js` exposes `student-fee-payment` with details/methods/processing modules; the regular fee-payment module is not implemented locally, while a local router alias mapped `studentfeepayment` to the ODL `ContinueFeeScreen` (DEApp endpoints). To avoid exposing an ODL workflow to regular students, that alias is blocked and the unimplemented regular fee-payment module is recorded as a limitation rather than invented. |
| Inventory (`Inventory Report`, `inventory-report`, `GetInventoryReport`) | `unverified` | Visible to all roles | Official `6489*.js` renders Consumable/Transferable/Fixed inventory reports; no explicit role gate found. Kept visible rather than destructively removed; screen preserved. |
| Appointments (`Schedule Appointment`, `Online Appointment`, `Online Appointment Schedule`, `OMS Appointment(s)`, `Appointment`, `oms-appointment`, `online-appointment-schedule`) | `unverified` | Visible to all roles | Official `4435*.js` employee-style appointment UI (`GetAllActiveEmployees`, `GetScheduleAppointment`, `GetOMSRequests`, `SaveOMS`) but no explicit role check found; kept visible pending verified requirement. |
| Quick Access, Settings | `applicationLocal` | Visible to all roles | Local app behaviour with no university role restriction. |

### 2.1 Feedback hub tabs

`FeedbackTab` is classified separately because the hub is student-visible while one internal
workflow belongs to another audience:

| Tab | Classification | Visibility | Evidence |
|---|---|---|---|
| Student Feedback | `coreStudent` | Visible | Official `student-feedback` / mandatory feedback prompt. |
| GL Feedback | `conditionalStudent` | Visible | Student guest-lecture feedback workflow. |
| SDC / Skill Feedback | `conditionalStudent` | Visible | Student course/skill feedback workflow. |
| TD Clues | `conditionalStudent` | Visible | Student clue-answer workflow. |
| LT Feedback Questions | `conditionalStudent` | Visible | `/api/LTFeedback/ListQuestions` student feedback section. |
| Feedback by Reference | `conditionalStudent` | Visible | Student DSR/reference feedback workflow. |
| ODL Feedback Categories | `otherRole` (ODL) | **Hidden** for regular student | Official `odl-feedback`/ODL category client flow; `FeedbackScreen` gates category fetch and category UI with `isFeedbackTabVisible(FeedbackTab.odl)`, so no `/api/Student/SelectfeedbackCategory` call or ODL UI is issued for regular students. Other tabs and data loads are preserved. |

### 2.2 Confirmed duplicate/conflicting alias fixes

- `sittingplan` normalized to both `SeatingPlanScreen` and `ExamTasksScreen` because
  `MenuRouter.screenFor` listed `sittingplan` under both seating plan and examination tasks.
  The exam-tasks entry was removed; `sittingplan` now resolves to `SeatingPlanScreen` only.
- Duplicate `studentedurevolution` cases in `MenuRouter.screenFor` were removed; it resolves once
  to `EduRevScreen`.
- `featureEligibility` duplicate aliases are allowed only when they map to the identical
  classification object; conflicting normalized aliases throw at startup/test time. A dedicated
  test verifies consistent normalized resolution and alias conflict rejection.
- `filterQuickAccess` now matches server menu titles both exactly and by normalized comparison
  key (e.g. `Report card` vs `Report Card`), dedupes normalized duplicates while retaining
  first-seen requested order and caps at 8.

---

## 3. Centralized policy and integration

### 3.1 Pure-Dart policy

`lib/utils/feature_eligibility.dart` imports no Flutter, storage or network code. It exposes:

- `StudentFeatureEligibility.normalize`.
- `eligibilityOf(titleOrAlias)` — exact normalized index lookup with `unverified`/visible
  fallback for unknown titles.
- `isVisible(titleOrAlias, {role = FeatureRole.student})` and `isVisibleForStudent`.
- `feedbackTabEligibility` / `isFeedbackTabVisible`.
- `sanitizeQuickAccessTitles(raw, {role, maxItems = 8})` — non-destructive sanitizer dropping
  non-string/empty/hidden entries, deduping normalized titles in first-seen order and capping at
  8. It never mutates the input or persists anything.

### 3.2 MenuRouter visibility and routing

`lib/utils/menu_router.dart` applies the policy consistently:

- `catalog(umsMenus, {role})` filters both server `MenuList` and built-ins through
  `_isMenuVisible` (non-empty title, excludes `OutAppBrowser`, checks both `MenuText` and
  `RouteName`), deduping normalized titles without mutating inputs.
- `visibleMenus(menus, {role})` filters an existing list without adding built-ins or mutating.
- `filterQuickAccess(menus, selected, {role})` filters hidden/stale/unknown entries safely,
  preserves requested order, dedupes normalized entries, caps at 8; an empty selection returns
  the first 6 visible menus excluding Announcements/Messages. Matching accepts exact or
  normalized menu title so saved/server casing variants work; malformed/unknown entries are
  ignored rather than throwing.
- `screenFor(title, {role})` returns `null` for hidden titles (including stale aliases such as
  `attendancerectification`, `attendance rectification`, `rectification`, `call-directory`,
  `odl-feepayment`), and applies the same normalized visibility check before the switch.
- `open(context, title, {role})` no-ops for hidden titles (does not push a screen or the
  `ComingSoonScreen` fallback); visible implemented routes open normally and visible unknown
  titles keep the existing ComingSoon fallback.

### 3.3 Consumer updates

- `DashboardScreen` already consumes `MenuRouter.catalog` and `filterQuickAccess`, so hidden
  entries are filtered from the menu tree and Quick Access strip while an existing saved raw
  list is not rewritten by dashboard viewing.
- `LiquidSearchOverlay` filters suggestions and query results through
  `MenuRouter.visibleMenus`; hidden entries cannot be discovered through search and selecting a
  visible result keeps existing behavior.
- `QuickAccessSettingsScreen` uses `MenuRouter.catalog`, so hidden catalogs are not listed or
  searchable; selection still enforces max 8 and persists sanitized selections.
- `QuickAccessService` (`lib/services/quick_access_service.dart`) initializes from raw
  `SharedPreferences` safely, sanitizes legacy/hidden/duplicate/oversized titles in memory
  without persisting during `init()`, persists sanitized selections in `saveItems()`, and
  sanitizes the reset defaults. Malformed prefs fall back to defaults without throwing.
- `AttendanceScreen` (`lib/screens/attendance_screen.dart`) no longer imports or renders the
  attendance rectification entry or edit-calendar header button; it keeps attendance loading,
  overall/course percentages, duty-leave display, detail navigation and pull-to-refresh.
  `AttendanceRectificationScreen` and its service methods remain in the codebase but are not
  reachable from student navigation/search/Quick Access/routing.
- `FeedbackScreen` (`lib/screens/feedback_screen.dart`) gates the ODL category fetch and UI
  section with `StudentFeatureEligibility.isFeedbackTabVisible(FeedbackTab.odl)`, omitting the
  category request entirely for students while preserving student/GL/SDC/TD/LT/reference flows.

No other screens were redesigned. Only `menu_router.dart` imports the hidden attendance
rectification/other-role screens; only attendance previously imported rectification.

---

## 4. Automated tests (37 scenarios)

Commands and results (2026-12-21):

```text
flutter test
  -> 397 passed / 0 failed / 0 skipped, 25 files (exit 0)
flutter analyze
  -> 346 issues: 0 errors / 23 warnings / 323 info (exit 1 due pre-existing diagnostics)
HEAD baseline at 7d3c5dd:
  -> 348 issues: 0 errors / 25 warnings / 323 info; 360 passed / 23 files
git diff --check
  -> exit 0
```

Analyzer has **no new diagnostics**; the 2 pre-existing `unreachable_switch_case` warnings in
`lib/utils/menu_router.dart` disappeared because the duplicate `studentedurevolution` and
`sittingplan` alias cases were removed. Existing goldens
`test/goldens/class_card_preview.png` and `test/goldens/quick_access_preview.png` pass unchanged
and were not regenerated.

New test files (no dependency changes, synthetic fixtures/fake transport only):

- `test/feature_eligibility_test.dart` — **28 tests** (scenarios 01–28) covering policy and
  persisted Quick Access without widgets:
  - 01–09: core student classification/visibility; conditional student visible without
    eligibility calls; shared/application-local visible to all roles; confirmed
    faculty/employee hidden from students; ODL/other-role hidden from regular students;
    unverified Inventory/Appointments visible; feedback tab classifications; normalized aliases
    identical and unknown titles default to `unverified`; explicit role defaults.
  - 10–22: catalog filters hidden server/built-ins without mutation; role parameter applied
    consistently; `visibleMenus` non-mutating; `screenFor` blocks hidden/legacy/stale aliases;
    preserved staff/ODL screens resolve only for their roles; visible implemented/unverified
    routes resolve and unknown returns null; conflicting normalized alias resolves to the
    correct single screen; `filterQuickAccess` filters hidden/stale titles, preserves order and
    caps at 8; empty selection returns eligible defaults; malformed safe; catalog/filter dedupe
    normalized variants; unknown server titles stay visible; hidden legacy aliases blocked with
    case/punctuation variants.
  - 23–28: `QuickAccessService.init` filters hidden/duplicate/oversized titles in memory only;
    malformed prefs fall back to defaults; invalid list entries filtered and fallback when none
    remain; `saveItems` sanitizes and persists eligible ordered selection; 8-item cap and hidden
    alias drop; `resetToDefault` restores sanitized defaults and persists.
- `test/feature_eligibility_widget_test.dart` — **9 widget tests** (scenarios 29–37) using real
  screens/services with fake Dio transport, synthetic credentials/attendance/feedback/menus and
  isolated temporary Hive storage:
  - 29: `AttendanceScreen` shows attendance overall/course percentages, duty leave and refresh;
    no rectification icon/text/screen and zero rectification endpoint calls across refresh.
  - 30: `AttendanceDetailScreen` renders Present/Absent summary, percent, block reason,
    faculty, refreshes, and makes zero rectification calls.
  - 31: `FeedbackScreen` shows student/GL/SDC/TD/LT/reference sections with synthetic data,
    omits ODL category UI and makes zero `SelectfeedbackCategory` requests.
  - 32: `DashboardScreen` hides hidden UMS/catalog entries and stale hidden Quick Access titles
    non-destructively; raw persisted selection remains untouched until user saves.
  - 33: `LiquidSearchOverlay` omits hidden menus from empty-query suggestions and query results,
    shows no results for hidden terms, and selects visible entries normally.
  - 34: `QuickAccessSettingsScreen` hides hidden entries from search, persists sanitized toggles,
    removes stale hidden saved titles on save.
  - 35: `QuickAccessSettingsScreen` enforces the 8-pinned cap without writing hidden entries.
  - 36: `MenuRouter.open` no-ops hidden employee/ODL/rectification aliases without navigating or
    showing ComingSoon; visible unknown title still opens ComingSoon fallback.
  - 37: hidden stale shortcuts/aliases remain blocked with zero network calls; visible student
    routes (including seating plan `sittingplan`/`SeatingPlan`) remain intact.

Existing router tests (`test/menu_router_test.dart`, `test/menu_router_phase_g_test.dart`) were
updated for hidden student entries while preserving employee/ODL resolution checks.

---

## 5. Physical-device verification — PENDING

Device known from earlier phases: Xiaomi `23027RAD4I` (Android 15 / API 35, serial
`ca4e432b`). At verification time `adb devices -l` returned an empty list (no device attached),
so Phase 05B.2B physical-device preview verification was **not performed**; production package
`com.lputouch.lpu_touch` and its data were not touched. No preview package was installed.

When a device is available, verify with an isolated preview package (e.g.
`com.lputouch.lpu_touch_p05b2b`), fake transport and synthetic fixtures only: hidden
employee/ODL/rectification entries absent from dashboard/Quick Access/settings/search; stale
hidden saved Quick Access titles dropped non-destructively; attendance loads/details/refresh
with no rectification network call or entry; feedback ODL categories absent with no category
request; visible student routes unaffected; cleanup preview package/artifacts and leave
production app/data untouched.

---

## 6. Limitations, exclusions and non-goals

- No stored role flag exists / was added; policy defaults to student. Actual server role gating
  beyond static bundle evidence is not queried at runtime. Role parameter is pure/testable.
- Some official chunks do not carry explicit role checks (Exam Tasks, Inventory, Appointments);
  classifications document that evidence limitation rather than claiming certainty. Unverified
  Inventory/Appointments remain visible; Exam Tasks is hidden as faculty/employee based on its
  official duty-selection workflow evidence, and can be reclassified if authoritative evidence
  later requires it.
- Holiday route evidence was not located in checked official chunks; official
  `/api/Student/Holidays` exists, so Holidays stays explicitly `conditionalStudent`/visible.
- Regular student `student-fee-payment` is exposed by official `7813*.js` but not implemented
  locally; its local alias previously resolved to the ODL `ContinueFeeScreen` and is now hidden.
  Implementing the regular fee-payment module is out of scope.
- Attendance rectification submission migration is deliberately **excluded** from this phase:
  source/service code is preserved, hidden from regular students, and no rectification network
  calls occur while browsing student attendance. No 05B.2C BackToBasics, 05B.3 financial,
  05B.4 remaining screens or Phase 06 auth concurrency work was started.
- No changes to dependencies, API contracts, global state/queues, navigation redesign, design
  tokens/theme, animations, cache schema, polling, startup calls or goldens.

---

## 7. Files, verification and rollback

**Files created:** `lib/utils/feature_eligibility.dart`, `test/feature_eligibility_test.dart`,
`test/feature_eligibility_widget_test.dart`, this document.

**Files modified:** `lib/utils/menu_router.dart`, `lib/screens/attendance_screen.dart`,
`lib/screens/feedback_screen.dart`, `lib/services/quick_access_service.dart`,
`lib/widgets/liquid_search_overlay.dart`, existing router tests
(`test/menu_router_test.dart`, `test/menu_router_phase_g_test.dart`) and engineering docs
(`PROJECT_PROGRESS.md`, `02_ISSUE_REGISTER.md`, `04_TEST_BASELINE.md`,
`08_SUBMISSION_SAFETY.md`).

**Verification summary:** `flutter test` 397 passed / 0 failed / 0 skipped across 25 files;
`flutter analyze` 346 issues (0 errors / 23 warnings / 323 info; no new diagnostics, 2 old
unreachable-switch warnings removed by duplicate-alias cleanup); `git diff --check` exit 0;
both existing goldens unchanged and passing; unrelated untracked files preserved; no commit or
push.

**Rollback:** on top of `7d3c5dd`, restore the six modified `lib/` and `test/` files to HEAD,
delete the four new files listed above, and revert the Phase 05B.2B documentation sections;
preserve unrelated untracked files. No dependency, schema, cache, API contract, golden or data
migration is involved.
