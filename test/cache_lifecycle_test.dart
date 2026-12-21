import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:lpu_touch/services/cache_record.dart';
import 'package:lpu_touch/services/cache_service.dart';

// Isolated cache lifecycle tests. They exercise the real production
// CacheService + CacheRecord against temporary Hive storage, with synthetic
// keys/payloads and an injected deterministic clock. No real student data and
// no network access are involved.
//
// Scenario 44 (existing Phase 03 forceRefresh behaviour) is covered by
// test/production_schedule_cache_test.dart and test/schedule_refresh_test.dart,
// which run alongside this file and are not duplicated here.

const String _user = 'SYN-USER';

String _key(String name) => 'u:$_user:$name';

void main() {
  late Directory tempDir;
  late DateTime now;

  DateTime clock() => now;

  Box<String> dataBox() => Hive.box<String>('lpu_cache_data');
  Box<int> metaBox() => Hive.box<int>('lpu_cache_meta');
  Box<String> recordsBox() => Hive.box<String>('lpu_cache_records');

  Future<void> seedLegacy(
    String key,
    dynamic payload, {
    required DateTime writtenAt,
    required Duration ttl,
  }) async {
    await dataBox().put(key, jsonEncode(payload));
    await metaBox().put('${key}__ts', writtenAt.millisecondsSinceEpoch);
    await metaBox().put('${key}__ttl', ttl.inMilliseconds);
  }

  Future<void> seedEnvelope(String key, Map<String, dynamic> envelope) async {
    await recordsBox().put(key, jsonEncode(envelope));
  }

  Map<String, dynamic> envelope({
    int version = CacheRecord.currentSchemaVersion,
    required int writtenAt,
    required int freshUntil,
    required int discardAfter,
    dynamic payload,
  }) =>
      <String, dynamic>{
        CacheRecord.envelopeKey: CacheRecord.envelopeTag,
        'schemaVersion': version,
        'writtenAtMs': writtenAt,
        'freshUntilMs': freshUntil,
        'discardAfterMs': discardAfter,
        'payload': payload,
      };

  Future<void> restartCache() async {
    await CacheService().dispose();
    await CacheService().init(path: tempDir.path);
    CacheService().debugSetClock(clock);
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_cache_lifecycle_');
    await CacheService().init(path: tempDir.path);
  });

  tearDownAll(() async {
    CacheService().debugResetClock();
    await CacheService().dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  setUp(() async {
    now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    CacheService().debugSetClock(clock);
    await CacheService().invalidateAll();
  });

  group('basic storage', () {
    test('01 missing entry returns null', () async {
      final key = _key('missing');
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
      expect(await CacheService().isExpired(key), isTrue);
      expect((await CacheService().lookup(key)).state, CacheState.missing);
    });

    test('02 fresh entry returns its original payload', () async {
      final key = _key('profile_like');
      final payload = <String, dynamic>{'name': 'Synthetic Student', 'id': 'X1'};
      expect(await CacheService().set(key, payload, ttl: const Duration(hours: 1)),
          isTrue);
      expect(await CacheService().get(key), payload);
    });

    test('03 empty list remains a valid cached value', () async {
      final key = _key('empty_list');
      await CacheService().set(key, <dynamic>[], ttl: const Duration(minutes: 5));
      final value = await CacheService().get(key);
      expect(value, isA<List<dynamic>>());
      expect(value as List<dynamic>, isEmpty);
    });

    test('04 empty map remains a valid cached value', () async {
      final key = _key('empty_map');
      await CacheService().set(key, <String, dynamic>{}, ttl: const Duration(minutes: 5));
      final value = await CacheService().get(key);
      expect(value, isA<Map<String, dynamic>>());
      expect(value as Map<String, dynamic>, isEmpty);
    });

    test('05 supported scalar values round-trip correctly', () async {
      final cases = <dynamic>['text', 42, 3.5, true, false, 0];
      for (var i = 0; i < cases.length; i++) {
        final key = _key('scalar_$i');
        await CacheService().set(key, cases[i], ttl: const Duration(minutes: 5));
        expect(await CacheService().get(key), cases[i], reason: 'case $i');
      }
    });

    test('06 nested JSON structures are preserved', () async {
      final key = _key('nested');
      final payload = <String, dynamic>{
        'items': [
          {'code': 'CSE410', 'tags': ['a', 'b'], 'meta': {'n': 1, 'ok': true}},
          {'code': 'CSE411', 'tags': <dynamic>[], 'meta': <String, dynamic>{}},
        ],
        'count': 2,
      };
      await CacheService().set(key, payload, ttl: const Duration(minutes: 5));
      expect(await CacheService().get(key), payload);
    });

    test('07 successful replacement updates a previous record', () async {
      final key = _key('replace');
      await CacheService().set(key, {'v': 1}, ttl: const Duration(minutes: 5));
      await CacheService().set(key, {'v': 2}, ttl: const Duration(minutes: 5));
      expect(await CacheService().get(key), {'v': 2});
    });
  });

  group('freshness and retention', () {
    test('08 fresh entry remains readable before its TTL', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['fresh'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 5, minutes: 59));
      expect(await CacheService().get(key), ['fresh']);
    });

    test('09 exact freshness boundary transitions to stale', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['x'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 6));
      expect((await CacheService().lookup(key)).state, CacheState.stale);
      expect(await CacheService().get(key), isNull);
    });

    test('10 normal get returns null for stale data', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['x'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 7));
      expect(await CacheService().get(key), isNull);
    });

    test('11 normal get does not delete retained stale data', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['kept'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 7));
      expect(await CacheService().get(key), isNull);
      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(await CacheService().getStale(key), ['kept']);
    });

    test('12 getStale retrieves eligible stale data', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['stale-ok'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 12));
      expect(await CacheService().getStale(key), ['stale-ok']);
    });

    test('13 repeated reads do not extend retention', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['x'], ttl: const Duration(hours: 6));
      final original = await CacheService().lookup(key);
      now = now.add(const Duration(hours: 6));
      for (var i = 0; i < 5; i++) {
        await CacheService().get(key);
        await CacheService().getStale(key);
      }
      final afterReads = await CacheService().lookup(key);
      expect(afterReads.writtenAt, original.writtenAt);
      expect(afterReads.freshUntil, original.freshUntil);
      expect(afterReads.discardAfter, original.discardAfter);

      now = now.add(const Duration(hours: 42));
      expect(await CacheService().getStale(key), isNull);
      expect((await CacheService().lookup(key)).state, CacheState.expired);
    });

    test('14 exact discard boundary prevents further retrieval', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['x'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 48));
      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().getStale(key), isNull);
    });

    test('15 permanently expired data cannot be returned', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['x'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 49));
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
    });

    test('16 timetable retains its configured 48-hour limit', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['tt'], ttl: CacheService.timetableTTL);

      now = now.add(const Duration(hours: 48) - const Duration(milliseconds: 1));
      expect((await CacheService().lookup(key)).state, CacheState.stale);
      expect(await CacheService().getStale(key), ['tt']);

      now = now.add(const Duration(milliseconds: 1));
      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().getStale(key), isNull);
    });

    test('17 makeup data retains its configured 24-hour limit', () async {
      final key = _key('makeups');
      await CacheService().set(key, ['mk'], ttl: CacheService.timetableTTL);

      now = now.add(const Duration(hours: 24) - const Duration(milliseconds: 1));
      expect((await CacheService().lookup(key)).state, CacheState.stale);
      expect(await CacheService().getStale(key), ['mk']);

      now = now.add(const Duration(milliseconds: 1));
      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().getStale(key), isNull);
    });

    test('18 non-opted-in domains do not gain extended retention', () async {
      final key = _key('announcements');
      await CacheService().set(key, ['a'], ttl: CacheService.announcementsTTL);
      now = now.add(CacheService.announcementsTTL);
      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().getStale(key), isNull);
    });
  });

  group('invalidation', () {
    test('19 invalidate removes a fresh entry', () async {
      final key = _key('fresh');
      await CacheService().set(key, {'v': 1}, ttl: const Duration(minutes: 5));
      await CacheService().invalidate(key);
      expect((await CacheService().lookup(key)).state, CacheState.missing);
      expect(await CacheService().get(key), isNull);
    });

    test('20 invalidate removes retained stale data', () async {
      final key = _key('timetable');
      await CacheService().set(key, ['x'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 7));
      expect(await CacheService().getStale(key), ['x']);
      await CacheService().invalidate(key);
      expect(await CacheService().getStale(key), isNull);
      expect((await CacheService().lookup(key)).state, CacheState.missing);
    });

    test('21 invalidateAll removes all eligible records', () async {
      await CacheService().set(_key('a'), {'a': 1}, ttl: const Duration(minutes: 5));
      await CacheService().set(_key('b'), ['b'], ttl: const Duration(minutes: 5));
      await seedLegacy(_key('legacy'), {'l': 1},
          writtenAt: now, ttl: const Duration(minutes: 5));

      await CacheService().invalidateAll();

      expect(recordsBox().isEmpty, isTrue);
      expect(dataBox().isEmpty, isTrue);
      expect(metaBox().isEmpty, isTrue);
      expect((await CacheService().lookup(_key('a'))).state, CacheState.missing);
      expect((await CacheService().lookup(_key('b'))).state, CacheState.missing);
      expect(
          (await CacheService().lookup(_key('legacy'))).state, CacheState.missing);
    });

    test('22 invalidating one key preserves unrelated keys', () async {
      final a = _key('a');
      final b = _key('b');
      await CacheService().set(a, {'a': 1}, ttl: const Duration(minutes: 5));
      await CacheService().set(b, {'b': 2}, ttl: const Duration(minutes: 5));
      await CacheService().invalidate(a);
      expect(await CacheService().get(a), isNull);
      expect(await CacheService().get(b), {'b': 2});
    });

    test('23 invalidated records do not reappear after restart', () async {
      final key = _key('restart_invalidate');
      await CacheService().set(key, {'v': 1}, ttl: const Duration(minutes: 5));
      await CacheService().invalidate(key);
      await restartCache();
      expect((await CacheService().lookup(key)).state, CacheState.missing);
      expect(await CacheService().getStale(key), isNull);
    });
  });

  group('backward-compatible legacy handling', () {
    test('24 valid legacy entry retains the original timestamp', () async {
      final key = _key('announcements');
      final writtenAt = now.subtract(const Duration(minutes: 10));
      await seedLegacy(key, ['legacy'], writtenAt: writtenAt, ttl: const Duration(hours: 1));

      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.fresh);
      expect(lookup.writtenAt!.millisecondsSinceEpoch,
          writtenAt.millisecondsSinceEpoch);
      expect(await CacheService().get(key), ['legacy']);
    });

    test('25 stale legacy entry does not become fresh again', () async {
      final timetable = _key('timetable');
      final writtenAt = now.subtract(const Duration(hours: 7));
      await seedLegacy(timetable, ['old'], writtenAt: writtenAt, ttl: const Duration(hours: 6));

      final lookup = await CacheService().lookup(timetable);
      expect(lookup.state, CacheState.stale);
      expect(lookup.writtenAt!.millisecondsSinceEpoch,
          writtenAt.millisecondsSinceEpoch);
      expect(await CacheService().get(timetable), isNull);
      expect(await CacheService().getStale(timetable), ['old']);

      final announcements = _key('announcements');
      await seedLegacy(announcements, ['old'], writtenAt: now.subtract(const Duration(hours: 2)),
          ttl: const Duration(minutes: 30));
      expect((await CacheService().lookup(announcements)).state,
          CacheState.expired);
      expect(await CacheService().getStale(announcements), isNull);
    });

    test('26 missing legacy metadata is handled safely', () async {
      final key = _key('orphan_payload');
      await dataBox().put(key, jsonEncode(['orphan']));
      expect((await CacheService().lookup(key)).state, CacheState.invalid);
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
    });

    test('27 orphaned legacy metadata is handled safely', () async {
      final key = _key('orphan_meta');
      await metaBox().put('${key}__ts', now.millisecondsSinceEpoch);
      await metaBox().put('${key}__ttl', const Duration(minutes: 5).inMilliseconds);
      expect((await CacheService().lookup(key)).state, CacheState.missing);
      expect(await CacheService().get(key), isNull);
    });

    test('28 migration can run repeatedly without corruption', () async {
      final key = _key('timetable');
      await seedLegacy(key, ['legacy'], writtenAt: now, ttl: const Duration(hours: 6));

      expect(await CacheService().get(key), ['legacy']);
      expect(await CacheService().get(key), ['legacy']);

      await CacheService().set(key, ['new'], ttl: const Duration(hours: 6));
      expect(dataBox().containsKey(key), isFalse);
      expect(metaBox().containsKey('${key}__ts'), isFalse);
      expect(metaBox().containsKey('${key}__ttl'), isFalse);
      expect(await CacheService().get(key), ['new']);

      await CacheService().set(key, ['newer'], ttl: const Duration(hours: 6));
      expect(await CacheService().get(key), ['newer']);
      expect(dataBox().containsKey(key), isFalse);
    });

    test('29 interrupted migration does not resurrect invalidated records', () async {
      final key = _key('timetable');
      await seedLegacy(key, ['legacy'], writtenAt: now, ttl: const Duration(hours: 6));
      expect(await CacheService().getStale(key), ['legacy']);

      await CacheService().invalidate(key);
      await restartCache();
      expect((await CacheService().lookup(key)).state, CacheState.missing);

      // Simulate a crash after the new record was written but before the legacy
      // boxes were cleaned: invalidation must still remove both.
      await CacheService().set(key, ['new'], ttl: const Duration(hours: 6));
      await seedLegacy(key, ['legacy'], writtenAt: now, ttl: const Duration(hours: 6));
      await CacheService().invalidate(key);
      expect((await CacheService().lookup(key)).state, CacheState.missing);
      expect(await CacheService().getStale(key), isNull);
    });
  });

  group('corruption and failure handling', () {
    test('30 invalid JSON does not crash the application', () async {
      final key = _key('bad_json');
      await dataBox().put(key, '{not valid json');
      await metaBox().put('${key}__ts', now.millisecondsSinceEpoch);
      await metaBox().put('${key}__ttl', const Duration(minutes: 5).inMilliseconds);

      expect((await CacheService().lookup(key)).state, CacheState.invalid);
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
    });

    test('31 unsupported schema is handled safely', () async {
      final key = _key('future_schema');
      await seedEnvelope(
        key,
        envelope(
          version: 99,
          writtenAt: now.millisecondsSinceEpoch,
          freshUntil: now.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
          discardAfter: now.add(const Duration(minutes: 10)).millisecondsSinceEpoch,
          payload: {'v': 1},
        ),
      );
      expect((await CacheService().lookup(key)).state, CacheState.invalid);
      expect(await CacheService().get(key), isNull);
    });

    test('32 invalid timestamp ordering is rejected', () async {
      final key = _key('bad_order');
      final writtenAt = now.millisecondsSinceEpoch;
      await seedEnvelope(
        key,
        envelope(
          writtenAt: writtenAt,
          freshUntil: writtenAt - 1000,
          discardAfter: writtenAt + 1000,
          payload: {'v': 1},
        ),
      );
      expect((await CacheService().lookup(key)).state, CacheState.invalid);
    });

    test('33 malformed metadata is rejected', () async {
      final badType = _key('bad_type');
      await seedEnvelope(
        badType,
        <String, dynamic>{
          CacheRecord.envelopeKey: CacheRecord.envelopeTag,
          'schemaVersion': CacheRecord.currentSchemaVersion,
          'writtenAtMs': 'yesterday',
          'freshUntilMs': now.millisecondsSinceEpoch,
          'discardAfterMs': now.millisecondsSinceEpoch,
          'payload': {'v': 1},
        },
      );
      expect((await CacheService().lookup(badType)).state, CacheState.invalid);

      final zeroTtl = _key('zero_ttl');
      await dataBox().put(zeroTtl, jsonEncode(['x']));
      await metaBox().put('${zeroTtl}__ts', now.millisecondsSinceEpoch);
      await metaBox().put('${zeroTtl}__ttl', 0);
      expect((await CacheService().lookup(zeroTtl)).state, CacheState.invalid);

      final future = _key('future_dated');
      await seedEnvelope(
        future,
        envelope(
          writtenAt: now.add(const Duration(days: 1)).millisecondsSinceEpoch,
          freshUntil: now.add(const Duration(days: 1, hours: 1)).millisecondsSinceEpoch,
          discardAfter: now.add(const Duration(days: 2)).millisecondsSinceEpoch,
          payload: {'v': 1},
        ),
      );
      expect((await CacheService().lookup(future)).state, CacheState.invalid);
    });

    test('34 failed serialization preserves existing valid data', () async {
      final key = _key('serialize');
      await CacheService().set(key, {'v': 'kept'}, ttl: const Duration(minutes: 5));

      final wroteObject =
          await CacheService().set(key, Object(), ttl: const Duration(minutes: 5));
      expect(wroteObject, isFalse);
      expect(await CacheService().get(key), {'v': 'kept'});

      final wroteNull =
          await CacheService().set(key, null, ttl: const Duration(minutes: 5));
      expect(wroteNull, isFalse);
      expect(await CacheService().get(key), {'v': 'kept'});

      await expectLater(
        CacheService().set(key, {'v': 2}, ttl: Duration.zero),
        throwsArgumentError,
      );
      expect(await CacheService().get(key), {'v': 'kept'});
    });

    test('35 corruption of one key does not affect another', () async {
      final good = _key('good');
      final bad = _key('bad');
      await CacheService().set(good, {'ok': true}, ttl: const Duration(minutes: 5));
      await dataBox().put(bad, 'not-json');
      await metaBox().put('${bad}__ts', now.millisecondsSinceEpoch);
      await metaBox().put('${bad}__ttl', const Duration(minutes: 5).inMilliseconds);

      expect(await CacheService().get(good), {'ok': true});
      expect(await CacheService().get(bad), isNull);
    });

    test('36 deferred cleanup cannot delete a newer replacement', () async {
      final key = _key('announcements');
      await CacheService().set(key, ['expired'], ttl: const Duration(milliseconds: 1));
      now = now.add(const Duration(seconds: 1));
      expect(await CacheService().get(key), isNull);
      expect((await CacheService().lookup(key)).state, CacheState.expired);

      await CacheService().set(key, ['replacement'], ttl: const Duration(minutes: 5));
      expect(await CacheService().get(key), ['replacement']);
    });
  });

  group('security and isolation', () {
    test('37 expired bearer-token cache entries are not returned through stale lookup',
        () async {
      const key = 'bearer_token';
      await CacheService().set(key, 'Bearer synthetic', ttl: CacheService.bearerTokenTTL);
      now = now.add(CacheService.bearerTokenTTL);

      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
    });

    test('38 expired QR cache entries are not returned through stale lookup',
        () async {
      const key = 'student_qr';
      await CacheService().set(key, 'synthetic-qr', ttl: CacheService.qrDataTTL);
      now = now.add(CacheService.qrDataTTL);

      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().getStale(key), isNull);
    });

    test('39a expired legacy bearer token is not served stale', () async {
      const key = 'bearer_token';
      await seedLegacy(key, 'Bearer old',
          writtenAt: now.subtract(CacheService.bearerTokenTTL),
          ttl: CacheService.bearerTokenTTL);

      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().getStale(key), isNull);
      expect(await CacheService().get(key), isNull);
    });

    test('39b ambiguous legacy ownership is discarded', () async {
      const ambiguous = 'legacy_global_without_account';
      await seedLegacy(ambiguous, {'v': 1},
          writtenAt: now, ttl: const Duration(minutes: 5));
      expect((await CacheService().lookup(ambiguous)).state, CacheState.invalid);
      expect(await CacheService().get(ambiguous), isNull);
      expect(await CacheService().getStale(ambiguous), isNull);

      // Auth-owned global legacy keys remain readable.
      await seedLegacy('profile', {'name': 'Synthetic'},
          writtenAt: now, ttl: CacheService.profileTTL);
      expect(await CacheService().get('profile'), {'name': 'Synthetic'});
    });

    test('39 distinct account-scoped keys remain isolated', () async {
      const a = 'u:ACC-A:payload';
      const b = 'u:ACC-B:payload';
      await CacheService().set(a, {'account': 'A'}, ttl: const Duration(minutes: 5));
      await CacheService().set(b, {'account': 'B'}, ttl: const Duration(minutes: 5));

      expect(await CacheService().get(a), {'account': 'A'});
      expect(await CacheService().get(b), {'account': 'B'});

      await CacheService().invalidate(a);
      expect(await CacheService().get(a), isNull);
      expect(await CacheService().get(b), {'account': 'B'});
    });

    test('40 sensitive records do not silently obtain an extended retention period',
        () async {
      const bearer = 'bearer_token';
      await CacheService().set(bearer, 'token', ttl: CacheService.bearerTokenTTL);
      final lookup = await CacheService().lookup(bearer);
      expect(lookup.discardAfter, lookup.freshUntil);

      await expectLater(
        CacheService().set(bearer, 'token', ttl: CacheService.bearerTokenTTL,
            retention: const Duration(hours: 48)),
        throwsArgumentError,
      );
      await expectLater(
        CacheService().set(_key('fee_balance'), {'balance': 1},
            ttl: CacheService.feesTTL, retention: const Duration(hours: 48)),
        throwsArgumentError,
      );

      // Explicit retention is allowed for non-sensitive keys and is validated.
      final custom = _key('custom');
      await CacheService().set(custom, ['c'],
          ttl: const Duration(minutes: 1), retention: const Duration(minutes: 2));
      now = now.add(const Duration(minutes: 1));
      expect(await CacheService().getStale(custom), ['c']);
      now = now.add(const Duration(minutes: 1));
      expect(await CacheService().getStale(custom), isNull);
    });
  });

  group('persistence', () {
    test('41 fresh entries survive close and reopen', () async {
      final key = _key('persist_fresh');
      await CacheService().set(key, {'v': 'fresh'}, ttl: const Duration(minutes: 5));
      await restartCache();
      expect(await CacheService().get(key), {'v': 'fresh'});
    });

    test('42 stale entries retain their original age after restart', () async {
      final key = _key('timetable');
      final writtenAt = now;
      await CacheService().set(key, ['stale'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 7));
      await restartCache();

      final lookup = await CacheService().lookup(key);
      expect(lookup.state, CacheState.stale);
      expect(lookup.writtenAt!.millisecondsSinceEpoch,
          writtenAt.millisecondsSinceEpoch);
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), ['stale']);
    });

    test('43 permanently expired entries do not become fresh after restart',
        () async {
      final key = _key('timetable');
      await CacheService().set(key, ['expired'], ttl: const Duration(hours: 6));
      now = now.add(const Duration(hours: 48));
      await restartCache();

      expect((await CacheService().lookup(key)).state, CacheState.expired);
      expect(await CacheService().get(key), isNull);
      expect(await CacheService().getStale(key), isNull);
    });
  });
}
