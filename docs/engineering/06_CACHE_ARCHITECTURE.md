# 06 — Cache Architecture (Phases 04A + 04B + 04C)

Recorded: 2026-12-21. Phases: **04A — Cache storage and lifecycle foundation**,
**04B — Stale-data fallback and offline schedule recovery**, and **04C — Cache correctness
hardening**.
Base commit: `cbbb58fa3dcfd09a348618b50a283720a5f60e16` (branch `main`); Phase 04C reviewed base
commit `abd38919bf82adaf31b19d20ca9596671d35936b`.
Phase 04A established storage integrity, lifecycle states, expiration/retention and backward
compatibility. Phase 04B consumes that retention infrastructure for user-visible stale schedule
fallback and freshness notices; details are in §17. Phase 04C hardens fallback eligibility,
cache-persistence isolation and schedule response validation; details are in §18.

---

## 1. Previous cache storage design (before Phase 04A)

`lib/services/cache_service.dart` used two Hive boxes:

| Box | Type | Contents |
|---|---|---|
| `lpu_cache_data` | `Box<String>` | `jsonEncode(value)` per key |
| `lpu_cache_meta` | `Box<int>` | `<key>__ts` (epoch ms) and `<key>__ttl` (ms) |

`set()` performed **three independent writes** (data, ts, ttl). `get()` read all three, and if
`now - ts > ttl` it called `invalidate(key)` **before returning null**. `getStale()` returned the
decoded payload regardless of age or metadata. `isExpired()` returned true when metadata was
missing. There was no schema version, no retention deadline, and malformed JSON could throw out of
`get()`/`getStale()`.

Confirmed defects (see `02_ISSUE_REGISTER.md`):

- **C** — an expired `get()` deleted the payload before `getStale()` could read it, so the
  stale-while-revalidate branch in `AuthService.fetchProfile` could never hit.
- **N-08** — payload/timestamp/TTL were separate writes; a crash between them could leave an
  orphaned payload or metadata; no size cap/LRU.
- **N-05** — `StudentService._cachedList` had no stale-on-error fallback (still open; Phase 04B).
- Invalid cached JSON could throw from normal reads.
- Older entries carried no explicit schema version.

---

## 2. New storage design

Phase 04A keeps the existing Hive dependency and the two legacy boxes, and adds one new box:

| Box | Type | Role |
|---|---|---|
| `lpu_cache_records` | `Box<String>` | **New-format** versioned records, one JSON object per logical key |
| `lpu_cache_data` | `Box<String>` | Legacy payloads (read in place, removed on rewrite/invalidate) |
| `lpu_cache_meta` | `Box<int>` | Legacy `<key>__ts` / `<key>__ttl` (read in place, removed on rewrite/invalidate) |

Why a separate box instead of writing the envelope into `lpu_cache_data`:

- The old application version only opens `lpu_cache_data` + `lpu_cache_meta`. Keeping new
  records in a box it never opens means a rollback cannot misread a record envelope as a payload
  (including via the old `getStale()`).
- Legacy entries stay readable during the transition without a startup migration.
- Invalidation/clear can explicitly remove both formats.

New writes go only to `lpu_cache_records` as **one Hive `put`**. No `__ts`/`__ttl` writes are made
for new-format entries. If a legacy entry exists for the same key, it is removed after the new
record is written (conditional `containsKey` checks, so fresh installs perform no extra deletes).

Reads are direct key lookups. There is **no scan of all Hive entries on read**, no bulk migration
at startup, no periodic cleanup timer and no in-memory copy of the cache.

---

## 3. Cache record schema (version 1)

`lib/services/cache_record.dart` defines `CacheRecord` and `CacheState`/`CacheLookup`.

Stored value (single JSON string in `lpu_cache_records`):

```json
{
  "lpu_cache_record": 1,
  "schemaVersion": 1,
  "writtenAtMs": 1700000000000,
  "freshUntilMs": 1700021600000,
  "discardAfterMs": 1700172800000,
  "payload": <original JSON value>
}
```

| Field | Meaning |
|---|---|
| `lpu_cache_record` | Envelope sentinel. A map without this exact tag is never treated as a record. |
| `schemaVersion` | `1`. Unsupported values are rejected as `invalid`. |
| `writtenAtMs` | Original successful write time, epoch ms. Never reset by reads. |
| `freshUntilMs` | `writtenAtMs + freshness TTL`. |
| `discardAfterMs` | `writtenAtMs + maximum retention`. Must be `>= freshUntilMs`. |
| `payload` | JSON-serialisable value: map, list, string, int, double, bool, or nested combination, including legitimate empty lists/maps. |

`payload` is encoded once as part of the envelope (no double JSON encoding). A `null` payload is
**not cacheable**: `CacheService.set` returns `false` and leaves any existing valid entry
untouched. A decoded record with a null payload is `invalid`. This prevents an unexpected null
API response from replacing good data.

All timestamps are integer epoch milliseconds.

---

## 4. Cache states

| State | Definition |
|---|---|
| `missing` | No new record and no legacy payload exists (metadata-only legacy orphans are also treated as missing). |
| `fresh` | `nowMs < freshUntilMs`. |
| `stale` | `freshUntilMs <= nowMs < discardAfterMs`. |
| `expired` | `nowMs >= discardAfterMs`. |
| `invalid` | The record cannot be decoded or violates the schema/metadata constraints. |

`CacheLookup` exposes `value`, `state`, `writtenAt`, `freshUntil`, `discardAfter`, plus
`isFresh`, `isStale`, `isRetained`, `hasValue`. `value` is populated only for `fresh` and `stale`;
expired/invalid lookups keep it null so callers cannot serve it accidentally.

### Exact boundary behaviour

- `nowMs == freshUntilMs` → **stale** (freshness is `[writtenAt, freshUntil)`).
- `nowMs == discardAfterMs` → **expired** (retention is `[writtenAt, discardAfter)`).
- Boundaries are evaluated with integer milliseconds; there is no wall-clock rounding.

---

## 5. Freshness and retention policy

Freshness keeps the existing TTL constants. Retention is only extended where explicitly
approved:

| Domain | Logical key name | Freshness | Maximum retention | Stale fallback enabled? |
|---|---|---|---|---|
| Timetable | `timetable` | 6 h (`timetableTTL`) | **48 h** | Yes — on failed non-forced load (Phase 04B) |
| Makeup schedule | `makeups` | 6 h (`timetableTTL`) | **24 h** | Yes — on failed non-forced load (Phase 04B) |
| All other domains | any other name | existing TTL | **= freshness TTL** | No |
| Sensitive categories | see §6 | existing TTL | **= freshness TTL** | No |

Policy selection is an explicit map keyed by the **logical cache name** extracted from
`u:<userId>:<name>` (or the whole key for legacy/global keys). It is not substring matching.
`set()` accepts an optional `retention` for future callers; retention shorter than freshness is
rejected with `ArgumentError`.

Retention is measured from the original successful write. It is never extended by reading,
opening a screen, backgrounding, a failed request, or serving stale data.

For every non-opted domain, `discardAfterMs == freshUntilMs`, so no `stale` window exists and
`getStale()` cannot return aged data. This preserves existing behaviour and does not silently
enable global stale fallback.

---

## 6. Sensitive-resource restrictions

The following logical names are explicitly marked sensitive and can never receive an extended
retention window (`set(..., retention: ...)` throws `ArgumentError`; policy lookup returns the
default):

- `bearer_token` (Bearer/JWT credential)
- `student_qr` (student QR data)
- `fee_years`, `fee_balance`, `fee_head_wise`, `de_continue_fee` (fee/payment data)
- `fee_statement_*` (explicit prefix)
- `admit_card`, `exam_attendance` (time-limited examination material)

No new caching of sensitive information was introduced. Expired credentials/QR data are not
returned by `get()` or `getStale()`; for sensitive names `discardAfterMs == freshUntilMs`, so the
stale state is empty. OTP, payment-link and submission-confirmation data are not cached by the
current code; if added later they must be added to this explicit set.

---

## 7. Read semantics

| Method | Behaviour |
|---|---|
| `get(key)` | Payload only when `fresh`; null for `stale`, `expired`, `invalid`, `missing`. Does **not** delete stale entries. |
| `getStale(key)` | Payload when `fresh` or `stale` (inside retention); null for `expired`, `invalid`, `missing`. Never returns permanently expired or malformed data. Does not change timestamps. |
| `isExpired(key)` | `false` only when `fresh`; `true` for `missing`, `invalid`, `stale`, `expired` (a normal cache-first load should refresh). |
| `isFresh(key)` / `isRetained(key)` | Small helpers over `lookup()`. |
| `lookup(key)` | Full structured result; decodes the entry once per lookup. |

`get()` no longer deletes on read. This deliberately removes the old "cleanup during read" race:
a delayed cleanup can never delete a newer replacement. Physical removal happens on
`invalidate()`, on rewrite, and (future) bounded eviction in Phase 11.

---

## 8. Legacy handling and migration

Legacy entries are read in place using `lpu_cache_data` + `lpu_cache_meta`:

- `writtenAtMs` = original `<key>__ts`; `freshUntilMs` = `ts + ttl`.
- `discardAfterMs` = `ts + retention`, where retention comes from the same explicit policy map
  (timetable 48 h, makeups 24 h), otherwise the legacy TTL. Retention is never shorter than TTL.
- The original write timestamp and freshness deadline are preserved; cache age is never reset.
- An expired credential cannot become fresh again (retention == TTL for sensitive names).
- Missing metadata, non-positive TTL, invalid JSON, null payload, negative/future-dated
  timestamps or ambiguous ownership → `invalid`; the entry is never served.
- Metadata-only orphans → `missing`.

**Migration is lazy and write-driven.** Reads never write. When fresh data is successfully
written for a key, the new record is stored first and the legacy payload/metadata for that key is
removed. This is idempotent and cheap on low-end devices. There is no startup migration, no bulk
scan, and no rewrite of the whole cache.

**Interrupted migration safety.** If the process stops after the new record write but before
legacy cleanup, both exist; reads prefer `lpu_cache_records` and never fall back to the legacy
boxes when a record is present (even an expired/invalid one). `invalidate()` removes both formats,
so an invalidated key cannot reappear from a partially migrated legacy copy.

**Account ownership.** Legacy keys are trusted only when they are account-scoped
(`u:<userId>:<name>`) or one of the historical auth-owned global keys (`profile`, `bearer_token`,
`student_qr`). Any other legacy key is treated as `invalid` and discarded rather than exposed.
New records are always written with the caller's key (domain keys already use `u:<userId>:`).
Full account identity/isolation for the global auth keys remains Phase 07.

---

## 9. Corruption and failure handling

| Case | Result |
|---|---|
| Invalid JSON (new or legacy) | `invalid`, never served, no exception escapes |
| Unsupported `schemaVersion` | `invalid` |
| Missing/wrong metadata types | `invalid` |
| Negative durations / non-positive legacy TTL | `invalid` |
| `freshUntilMs < writtenAtMs` or `discardAfterMs < freshUntilMs` | `invalid` |
| Write timestamp more than 5 minutes in the future (`maxClockSkew`) | `invalid` |
| Partially migrated key (record + legacy) | record wins; legacy removed on next write/invalidate |
| Null payload | `set` returns false; existing entry preserved; decoded null payload is `invalid` |
| Failed JSON serialization | `set` returns false; existing entry preserved |
| One malformed key | does not affect other keys |
| Clock moved backwards > 5 min | affected records become `invalid` (cache miss, refetch) |
| Clock moved forwards | records expire early (cache miss, refetch) |

A malformed entry cannot break the cache or crash the app. A failed write does not delete the
previous successful record; the new record is encoded before the put. No stronger durability is
claimed than Hive provides: a single `put` removes the old split-write window but is not an
application-level transactional guarantee.

`dispose()` closes all three boxes and clears the singleton, so isolated test reinitialization and
app teardown remain safe.

---

## 10. Invalidation and clearing

| Operation | Effect |
|---|---|
| `invalidate(key)` | Deletes the new record, the legacy payload, and both legacy metadata keys. |
| `invalidateAll()` | Clears `lpu_cache_records`, `lpu_cache_data` and `lpu_cache_meta`. |
| Logout | Calls `invalidateAll()` (unchanged call site) → clears both formats. |
| Settings → Clear Cache | Calls `invalidateAll()` (unchanged call site) → clears both formats. |

Invalidating one key never touches unrelated keys. There is no deferred cleanup that could delete
a newer replacement.

---

## 11. Consumer compatibility

All existing `CacheService` consumers were audited. No caller changes were required; the only
public API change is that `set()` now returns `Future<bool>` (all call sites `await` and ignore the
value) and accepts an optional `retention`.

| Consumer | Keys | Behaviour preserved |
|---|---|---|
| `AuthService.fetchProfile` | `profile` | Fresh cache served; expired entries are cache misses. The old `getStale` branch is effectively unused because profile retention defaults to its TTL (same outcome as the old defect-C behaviour). |
| `AuthService.fetchBearerToken` | `bearer_token` | Fresh 55 min cache; expired credentials never served stale. |
| `AuthService.fetchStudentQR` | `student_qr` | Fresh 10 min cache; expired QR never served stale. |
| `StudentService` (timetable, makeups, attendance, announcements, messages) | `u:<id>:*` | Timetable/makeups now serve retained stale data on failed non-forced loads with `isStale=true`/`writtenAt` metadata; other domains have no stale window. Existing fresh cache-first and forced-refresh paths preserved. |
| `AuthService.fetchTimetableResult` / `fetchMakeupAdjustmentsResult` | `u:<id>:timetable` / `makeups` | Return `CacheFetchResult<List<dynamic>>?`; existing List-returning wrappers delegate and remain source-compatible. |
| `DashboardScreen` / `TimetableScreen` | — | Track stale status and saved timestamp; show `ScheduleNotice.staleScheduleMessage(...)` whenever retained schedule data is displayed. |
| `AcademicService`, `FeeService`, `CampusService`, `EngagementService` | `u:<id>:*` | Cache-first loads unchanged; default retention equals freshness. |
| `settings_screen.dart` | all | Clear Cache clears both formats. |
| `AuthService.logout` | all | Clears both formats. |
| `main.dart` | — | `CacheService().init()` still opens the cache before `runApp`; the new box is opened there. |

Consumers requiring later work:

- **Phase 07**: global auth keys (`profile`, `bearer_token`, `student_qr`) are still not
  account-scoped. Phase 04A only refuses ambiguous legacy ownership; Phase 04B decided not to
  extend profile retention; full account identity redesign remains Phase 07.
- **Phase 11**: bounded eviction/cleanup of expired/invalid records and cache size limits.

---

## 12. Performance properties

- Direct key-based Hive lookups; no full-box scans on read.
- One `put` per new logical entry; no separate timestamp/TTL writes.
- One JSON decode per lookup; no repeated decode inside a single lookup.
- Lazy validation and lazy per-key transition; no startup migration.
- No periodic cleanup timer, background polling, per-frame cache work or unbounded in-memory
  copies.
- Conditional legacy cleanup after a new write (`containsKey` checks) keeps fresh installs at a
  single put.

No memory or performance improvement is claimed: Phase 04A is a correctness change. Phase 11 owns
bounded eviction and measured memory/cache optimization.

---

## 13. Test evidence

New file `test/cache_lifecycle_test.dart` (45 tests) uses temporary isolated Hive storage,
synthetic keys/payloads and an injected deterministic clock. It exercises the real production
`CacheService`/`CacheRecord`. Coverage:

- Basic storage (missing, fresh payload, empty list/map, scalars, nested structures, replacement).
- Freshness/retention boundaries (exact freshness, exact discard, timetable 48 h, makeups 24 h,
  non-opted domains, repeated reads do not extend age).
- Invalidation (fresh, stale, all, isolation, no resurrection after restart).
- Legacy compatibility (original timestamp, no re-freshening, missing/orphaned metadata,
  repeated idempotent transition, interrupted migration).
- Corruption/failure (invalid JSON, unsupported schema, bad ordering/types, failed serialization,
  key isolation, no deferred-cleanup deletion).
- Security/isolation (expired bearer/QR not served stale, legacy expired credential, ambiguous
  legacy ownership discarded, account-scoped keys isolated, sensitive retention guard).
- Persistence (fresh/stale/expired across close and reopen).

Existing Phase 03 tests remain green: `test/production_schedule_cache_test.dart` (7) and
`test/schedule_refresh_test.dart` (21), including forced-refresh cache bypass, failed-refresh
preservation and empty-response replacement (scenario 44).

Phase 04B adds `test/offline_schedule_fallback_test.dart` (16 production-path tests) and
`test/schedule_freshness_test.dart` (12 widget tests); see §17 and `04_TEST_BASELINE.md`.

Full results after Phase 04B: **205 passed / 0 failed / 0 skipped**, 18 test files. Analyzer
unchanged at **0 errors / 25 warnings / 324 info (349)**. Goldens unchanged.

---

## 14. Physical-device results

Verified on the connected Xiaomi `23027RAD4I` (Android 15 / API 35, serial `ca4e432b`) with an
isolated preview build using a separate `applicationId` (`com.lputouch.lpu_touch_p04a`) and label.
The preview used the real `CacheService`/Hive boxes and the real
`AuthService`/`StudentService`/`ApiClient` path, with a fake Dio transport, synthetic
secure-storage IDs and a persisted clock offset. No live APIs, real credentials, real student data
or the real package's cache were accessed. The preview package and temporary copy were removed
afterwards; the real package `com.lputouch.lpu_touch` remained installed and untouched.

All 11 requested checks passed (one scripted step per launch, force-stop + relaunch between
steps):

| Check | Observed |
|---|---|
| 01 Fresh cache entry loading | `state=fresh value=true` |
| 02 Fresh schedule cache surviving restart | `state=fresh value=true` after relaunch |
| 03 Normal expired read is a cache miss | `normalExpiredReadIsMiss=true state=stale` (clock +7 h) |
| 04 Retained stale retrievable via internal API | `retainedStaleRetrievable=true` |
| 05 Permanently expired rejected | `state=expired`, stale lookup null (clock +49 h) |
| 06 Successful cache overwrite | `overwrite=true value=true`; forced refresh updated `CSE510 → CSE511` |
| 07 Failed refresh preserves valid data | `failedRefreshNull=true`, `failedRefreshPreservedCache=true`, request count 1 |
| 08 Cache clearing | `invalidateAllClearsLegacy=true dataEmpty=true metaEmpty=true recordsEmpty=true` |
| 09 Legacy synthetic cache migration | `legacyRead=true`; `legacyMigration old=true new=true legacyCleaned=true` |
| 10 Repeated application reopening | `repeatedReopeningMarker=true` after relaunch |
| 11 Phase 03 manual refresh intact | `forcedRefreshUpdated=true`, `cacheFirstAfterRefresh=true` (requests 1 → 2, no extra normal-load request) |

No `E/flutter`, `FATAL EXCEPTION` or `Unhandled Exception` lines were present in the checked
logcat. Evidence log kept outside the repository at `/tmp/opencode/phase04a_device_log.txt`.

**Phase 04B on-device preview verification is partial (2026-12-21).** The isolated preview APK
(`com.lputouch.lpu_touch_p04b`, separate application id, real services/Hive/screens, fake
transport, synthetic data, injected clock) ran on the same Xiaomi device and verified: stale
Dashboard with retained classes + saved-schedule notice; stale Timetable with notice; forced
refresh updating data and clearing the stale/refresh-failed notices after 2 requests; 49 h-expired
cache rejected with unavailable state and no stale notice. The expired-announcement device step
was invalid (preview fake transport returned an empty 200 instead of failing), and reinstall of
the corrected preview was blocked by MIUI (`INSTALL_FAILED_USER_RESTRICTED`), so sensitive-domain
no-fallback is covered by automated tests only. The preview package was removed; the real
package and its data were untouched.

---

## 17. Phase 04B — Stale-data fallback and offline schedule recovery

### Policy and retrieval

Only timetable (48 h retention) and makeups (24 h retention) have a non-empty stale window.
`StudentService._cachedListWithMeta` implements:

1. **Non-forced load, fresh cache** → return `CacheFetchResult(data, isStale: false)` without
   network.
2. **Network fetch** → existing `ApiClient`/validation/parser path; on success cache the raw
   rows and return fresh result.
3. **Network or response-validation failure on non-forced load** → one `CacheService.lookup(key)`;
   fallback only when `state == CacheState.stale`. Cached rows are strictly decoded (must be a
   list of map rows), validated (not error-only) and parsed; invalid/stale-corrupt data is never
   served. Returns `CacheFetchResult(data, isStale: true, writtenAt: lookup.writtenAt)`.
4. **Forced refresh** → skips both fresh and stale cache reads. Failure throws to the
   `AuthService` wrapper which returns `null`; screens preserve displayed data and show the
   Phase 03 refresh-failed notice. A successful forced refresh replaces cache and clears stale
   state.

Serving stale data performs no cache write, so `writtenAtMs`, freshness and retention are never
extended by fallback. Non-opted domains (announcements, attendance, messages, academic, fees,
etc.) have `discardAfterMs == freshUntilMs`; at expiry their state is `expired` (not `stale`), so
the fallback condition is false. Sensitive names remain guarded by Phase 04A `set` validation and
never expose stale data.

### Freshness metadata and UI

- `lib/services/cache_fetch_result.dart`: `CacheFetchResult<T> { T data; bool isStale; DateTime?
  writtenAt; }`.
- `AuthService.fetchTimetableResult` / `fetchMakeupAdjustmentsResult` wrap the typed
  `StudentService` results into raw-row result objects; existing `fetchTimetable` /
  `fetchMakeupAdjustments` delegate to them and return `result?.data`, preserving all existing
  callers/tests.
- `DashboardScreen` and `TimetableScreen` store per-source stale flag + saved timestamp. When
  any displayed schedule source is stale they show
  `ScheduleNotice.staleScheduleMessage(writtenAt)`:
  `"You're offline. Showing saved schedule from dd/mm HH:mm. Pull down to refresh."`
  (generic saved-schedule wording when no timestamp is available). Notices use the existing
  `ScheduleNotice` style/tokens; no new visual system or dependency was added.
- Stale notice appears above cards/empty states and alongside Phase 03 refresh-failure or
  partial-availability notices when applicable. Fresh data shows no stale notice.
- `profile` policy: retained at freshness TTL only (personal data), so the legacy
  `fetchProfile` `getStale('profile')` branch remains inert; global auth scoping is Phase 07.

### Tests and evidence

`test/offline_schedule_fallback_test.dart` (16 tests) exercises real production services/Hive
with a fake transport and injected clock: fresh no-request, stale timetable at 7 h/exact 6 h,
stale makeups within 24 h, exact 24 h/48 h expiry, repeated-failure retention, forced-refresh
bypass, successful overwrite, invalid/error-only payload rejection, sensitive/non-opted no
fallback and legacy raw wrapper compatibility.

`test/schedule_freshness_test.dart` (12 widget tests) exercises production Dashboard/Timetable
with stale/fresh result metadata: stale cards + timestamp notice, stale empty saved schedule,
stale makeup-only, fresh no notice, no-cache unavailable, failed manual refresh preserving stale
data with both notices, and message formatting.

Full suite: **205 passed / 0 failed / 0 skipped**, 18 files; analyzer 349 unchanged; goldens
unchanged. Phase 04B on-device preview verification is partial as noted in §14 (sensitive-domain
device check invalid in harness; covered by automated tests).

---

## 15. Rollback implications

**Does the old application version understand the new format?** No. The old code only reads
`lpu_cache_data` + `lpu_cache_meta`; it never opens `lpu_cache_records`. Therefore:

- New-format records are invisible to the old version; it treats those keys as cache misses and
  refetches. It cannot misread an envelope as a payload (including via old `getStale`).
- Legacy entries that the new version has not rewritten remain readable with the old semantics.
- Legacy entries rewritten by the new version were removed, so the old version sees a cache miss
  (safe, just one refetch).

**Safe rollback procedure (no unrelated data loss):**

1. In the Phase 04A build, open **Settings → Clear Cache** (calls `invalidateAll()`, which clears
   all three boxes). This does not touch credentials, session, preferences or student records.
2. Install/revert to the old application version.
3. Optionally delete the now-empty `lpu_cache_records` Hive file; it is ignored by the old version
   and harmless if left in place.

If a rollback happens without step 1, the old version still works: it ignores the new box and uses
only legacy entries. The only residual is that the new records box remains until the next upgrade
or a cache clear. Because old-version `invalidateAll()` does not know that box, a permanent
rollback followed by a later re-upgrade should clear cache once more to avoid serving records
written before the rollback. Auth keys remain subject to the existing Phase 07 isolation work.

**Rollback of Phase 04A source:** delete `lib/services/cache_record.dart`,
`test/cache_lifecycle_test.dart` and `docs/engineering/06_CACHE_ARCHITECTURE.md`; restore
`lib/services/cache_service.dart` to the Phase 03 version. No dependency, schema or asset changes
are involved.

---

## 16. Remaining risks

1. Hive provides the durability; Phase 04A reduces the split-write window but does not claim
   application-level crash atomicity or fsync guarantees.
2. Expired/invalid records are not eagerly evicted (deliberate, to avoid cleanup races). Disk use
   is bounded by the finite set of cache keys, not by repeated reads; Phase 11 should add bounded
   eviction.
3. Clock changes beyond `maxClockSkew` (5 min) invalidate affected records → safe cache misses,
   not stale serving.
4. Global auth keys remain unscoped until Phase 07.
5. Stale-on-error fallback is enabled only for retained timetable/makeup data and only for
   non-forced loads; sensitive/non-opted domains never receive stale data.
6. The sensitive-name list is curated; any new sensitive cache domain must be added explicitly.
7. Legacy entries for keys that are never rewritten stay in the old boxes; they are read in place
   and invalidated consistently, but there is no bulk migration.
8. `getStale` semantics enforce retention. `profile` retention stays at its TTL, so its stale
   branch remains inert until Phase 07 decides account-scoped profile policy.

---

## 18. Phase 04C — Cache correctness hardening

Targeted fixes after review of Phase 04A/04B. No cache envelope/schema change, new Hive box,
new dependency, retention/TTL change, UI change, golden change, retry-policy change or
later-phase work. Cache records written by Phase 04A/04B remain readable unchanged.

### Stale fallback eligibility

`lib/services/api_client.dart` adds backward-compatible `ApiFailureKind` (`unknown`, `timeout`,
`connection`, `cancelled`, `http`, `unauthorized`, `decode`) and an optional `failureKind` on
`ApiException`. `StudentService._cachedListWithMeta` separates network fetch/parse from cache
persistence and uses explicit eligibility in `_isEligibleStaleFallback`:

| Failure / condition | Classification | Stale fallback? |
|---|---|---|
| Connection error (status null) | `connection` | Yes, if non-forced, domain retained, cache state `stale`, account key matches and payload validates |
| Connection/send/receive timeout (status null) | `timeout` | Yes under the same safeguards |
| HTTP 500 / 502 / 503 / 504 | `http` approved status | Yes under the same safeguards |
| HTTP 401 / missing credentials / expired session | `unauthorized`, `isSessionExpired` | **No** |
| HTTP 403 | `http` status 403 | **No** |
| Revocation (`QuitApp: Yes`) / forced logout | `unauthorized`, `isSessionExpired` | **No** |
| Logged-out state / no credentials | `unauthorized` | **No** |
| Cancelled request | `cancelled` (not network) | **No** |
| Non-`ApiException` / programming exception | unexpected | **No** |
| Decode/response validation/parser failure | `decode`/`unknown`/parser error | **No** |
| Cache persistence exception / `set()` false | handled after successful fetch | **No fallback; fresh result returned** |
| Account mismatch after failed fetch | `_sameCacheAccount` false | **No** |
| Permanently expired, invalid, missing or non-stale cache | lookup not `stale` or invalid | **No** |
| `forceRefresh: true` | skips all cache reads | **No** |
| Non-opted domains (announcements, attendance, messages, profile, sensitive keys) | retention = freshness, no `stale` window | **No** |

**Auth/session safety:** `_sameCacheAccount(key, name)` compares the request's original key with
`ApiClient.cacheKey(name)` after failure, preventing cross-account stale delivery. Auth failures
never fall back. Global auth keys (`profile`, `bearer_token`, `student_qr`) remain Phase 07;
session-generation concurrency/replay remains Phase 06, and this phase does not add single-flight
refresh or request deduplication (Phases 06/08).

### Cache persistence failure handling

Network fetch and strict parsing/validation finish before persistence is attempted. If
serialization fails, `CacheService.set` throws or returns `false`, the valid fresh result is
still returned with `isStale=false`/`writtenAt=null`; the prior valid cache entry is left intact
where storage permits; no stale substitute, synthetic network failure, retry or UI banner is
added. Diagnostics log only the logical cache name and error runtime type:
`[CACHE] Failed to persist "<logical name>" (<ErrorType>)`. Tests inject failures through the
`@visibleForTesting CacheService.debugWriteFault` seam (`CacheWriteFault.serialization`,
`writeException`, `returnFalse`), which is null in production and does not alter storage format.

### Schedule response validation

Validation is resource-specific (`_ScheduleResource.timetable`/`makeups`) and runs on fresh
network responses, fresh cached payloads and retained stale payloads before parsing/returning.

- **Accepted:** `[]`; recognised wrapped empty lists; verified timetable rows
  (`AttendanceDay`/`Day`/`WeekDay`/`AttendanceTime`/`Description`, including `AttendanceDay: NA`
  placeholders); verified 9-field makeup rows with supported `MakeupAdjustmentDate` forms;
  verified single-record maps; placeholder-only schedules; additional informational fields on
  verified schedule responses.
- **Rejected:** arbitrary metadata objects (e.g. `message`/`success:false`,
  `status:maintenance`/`code:503`); explicit failure flags/envelopes (even with empty nested
  lists); unsupported or ambiguous wrappers (only established keys such as `data`, `result`,
  `items`, `rows`, `item1`, service-specific `...Result` are recognised); scalar/non-map
  collections; non-schedule maps; error-only collections; mixed collections unless at least one
  verified schedule row remains after dropping error rows (non-map entries still reject the
  response); malformed single-record payloads.
- Malformed responses never overwrite previously valid cache, and invalid fresh cache records
  are ignored and refetched; invalid retained stale records are never served.

### Tests, device evidence and rollback

`test/offline_schedule_fallback_test.dart` adds **30 targeted tests** (46 total; full suite
**235 passed / 0 failed / 0 skipped** across 18 files; analyzer **0 errors / 25 warnings /
323 info = 348**, one old info removed, no new). Cache suites separately: lifecycle 45,
offline fallback 46, production cache 7, freshness 12, refresh 21.

Device verification (2026-12-21, Xiaomi `23027RAD4I`, Android 15/API 35, serial `ca4e432b`)
passed all five checks in isolated preview package `com.lputouch.lpu_touch_p04c` with real
services/Hive/screens, fake Dio transport, synthetic data and controlled clocks: (1) expired
announcements no fallback; (2) retained stale timetable on HTTP 500; (3) HTTP 401 and 403 no
fallback; (4) fresh result survives injected cache-write exception, displays in
`TimetableScreen`, previous cache preserved; (5) recovery refresh updates data/cache and clears
stale notice. No Flutter exceptions in logcat; preview removed; real `com.lputouch.lpu_touch`
untouched. This closed the corrected pending Phase 04B sensitive-domain check.

**Rollback:** revert the four Phase 04C files (`lib/services/api_client.dart`,
`lib/services/cache_service.dart`, `lib/services/student_service.dart`,
`test/offline_schedule_fallback_test.dart`) to reviewed base `abd3891`; docs can revert to their
Phase 04B state. No dependency, golden, cache-record schema or device-cache migration is
involved, so existing Phase 04A/04B cache data remains valid and no cache clear is required.
Deferred work remains: Phase 06 session/refresh concurrency, Phase 07 account-scoped auth
globals, Phase 08 request dedup/coordination, Phase 09 shared repository, Phase 11 bounded
eviction; N-12/G legacy wrappers and `AuthService` logging behavior are otherwise unchanged.
