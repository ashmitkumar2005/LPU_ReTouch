# 04 — Test Baseline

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
| Mutation retry | none | POST endpoints (rectification, feedback, laundry, RMS, fee consent…) are **never** automatically retried after send (or are idempotent) — locks in the Phase 05 fix |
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
  only). Phase 05+ will need either a small fake `HttpClientAdapter`/Dio interceptor harness or
  abstraction seams in `ApiClient`/`AuthService`; plan without adding dependencies if possible.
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
