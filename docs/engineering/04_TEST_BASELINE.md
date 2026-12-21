# 04 — Test Baseline (Phase 01)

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
