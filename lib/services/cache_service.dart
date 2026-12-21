import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'cache_record.dart';

/// Injectable persistence failure used only by isolated tests to verify that
/// callers keep a valid fresh network response when a cache write fails.
enum CacheWriteFault {
  serialization,
  writeException,
  returnFalse,
}

/// Hive-backed TTL cache with explicit freshness and retention semantics.
///
/// Public API (kept backward compatible):
///  * `set(key, value, ttl)`  – write one versioned cache record
///  * `get(key)`              – payload only while fresh, otherwise null
///  * `getStale(key)`         – retained payload (fresh or stale), else null
///  * `isExpired(key)`        – false only while fresh
///  * `invalidate(key)`       – remove one logical entry (new + legacy)
///  * `invalidateAll()`       – remove every cache entry (new + legacy)
///
/// Storage layout
///  * `lpu_cache_records` (new): one JSON [CacheRecord] per logical key. The
///    payload and its lifecycle metadata live in the same record, so a write
///    is a single Hive `put`.
///  * `lpu_cache_data` + `lpu_cache_meta` (legacy): the previous split layout
///    (payload string plus `__ts`/`__ttl` integers). Legacy entries are read
///    in place and are removed when the key is rewritten or invalidated.
///
/// The legacy boxes are never migrated in bulk at startup. A key is converted
/// the next time fresh data is written for it, which keeps the transition
/// cheap on low-end devices and idempotent.
class CacheService {
  // ── Box names ──────────────────────────────────────────────────────────────
  static const _boxData = 'lpu_cache_data';
  static const _boxMeta = 'lpu_cache_meta'; // legacy ts + ttl per key
  static const _boxRecords = 'lpu_cache_records'; // versioned records

  // ── Singleton ──────────────────────────────────────────────────────────────
  static CacheService? _instance;
  factory CacheService() => _instance ??= CacheService._();
  CacheService._();

  Box<String>? _data;
  Box<int>? _meta;
  Box<String>? _records;

  DateTime Function() _clock = DateTime.now;

  /// Test-only fault injection at the cache write boundary. Always null in
  /// production; reset by isolated tests after each case.
  @visibleForTesting
  CacheWriteFault? debugWriteFault;

  /// Largest tolerated difference between a record's write timestamp and the
  /// current clock. Anything further in the future is treated as invalid so a
  /// clock change or tampering cannot make stale data look fresh.
  static const Duration maxClockSkew = Duration(minutes: 5);

  // ── Policy table (explicit, keyed by logical cache name) ──────────────────
  //
  // Freshness stays at the existing TTL constants. Retention is only extended
  // for the schedule domains approved in Phase 04A. Every other domain keeps
  // retention == freshness, so no stale fallback is silently enabled.
  static const Map<String, Duration> _retentionByName = {
    'timetable': Duration(hours: 48),
    'makeups': Duration(hours: 24),
  };

  /// Categories that must never receive an extended stale-retention window.
  static const Set<String> _sensitiveNames = {
    'bearer_token',
    'student_qr',
    'fee_years',
    'fee_balance',
    'fee_head_wise',
    'de_continue_fee',
    'admit_card',
    'exam_attendance',
  };
  static const List<String> _sensitivePrefixes = ['fee_statement_'];

  /// Legacy entries without an account-scoped key are only trusted for the
  /// auth-owned keys that historically used global names. Any other ambiguous
  /// legacy key is discarded rather than exposed.
  static const Set<String> _legacyGlobalKeys = {
    'profile',
    'bearer_token',
    'student_qr',
  };

  // ── Initialisation (call once in main()) ───────────────────────────────────

  Future<void> init({String? path}) async {
    if (_data != null) return; // already open
    if (path != null) {
      // Isolated storage location (used by tests with a temporary directory).
      Hive.init(path);
    } else {
      await Hive.initFlutter();
    }
    _data = await Hive.openBox<String>(_boxData);
    _meta = await Hive.openBox<int>(_boxMeta);
    _records = await Hive.openBox<String>(_boxRecords);
  }

  Box<String> get _d {
    assert(_data != null, 'CacheService.init() must be called first');
    return _data!;
  }

  Box<int> get _m {
    assert(_meta != null, 'CacheService.init() must be called first');
    return _meta!;
  }

  Box<String> get _r {
    assert(_records != null, 'CacheService.init() must be called first');
    return _records!;
  }

  // ── Test seams ─────────────────────────────────────────────────────────────

  /// Replaces the wall clock used for freshness decisions. Intended for
  /// deterministic lifecycle tests only.
  @visibleForTesting
  void debugSetClock(DateTime Function() clock) {
    _clock = clock;
  }

  @visibleForTesting
  void debugResetClock() {
    _clock = DateTime.now;
  }

  int _nowMs() => _clock().millisecondsSinceEpoch;

  // ── Key helpers ────────────────────────────────────────────────────────────

  /// Extracts the logical cache name from `u:<userId>:<name>`, falling back to
  /// the whole key for legacy/global keys. Used for explicit policy lookup,
  /// not substring matching.
  String _logicalName(String key) {
    if (key.startsWith('u:')) {
      final rest = key.substring(2);
      final separator = rest.indexOf(':');
      if (separator > 0 && separator + 1 < rest.length) {
        return rest.substring(separator + 1);
      }
    }
    return key;
  }

  bool _isSensitiveName(String name) {
    if (_sensitiveNames.contains(name)) return true;
    for (final prefix in _sensitivePrefixes) {
      if (name.startsWith(prefix)) return true;
    }
    return false;
  }

  Duration? _retentionForName(String name) {
    if (_isSensitiveName(name)) return null;
    return _retentionByName[name];
  }

  int _legacyRetentionMs(String key, int ttlMs) {
    final policy = _retentionForName(_logicalName(key));
    final retentionMs = policy?.inMilliseconds ?? ttlMs;
    return retentionMs < ttlMs ? ttlMs : retentionMs;
  }

  bool _isLegacyOwnershipSafe(String key) {
    if (_legacyGlobalKeys.contains(key)) return true;
    if (!key.startsWith('u:')) return false;
    final rest = key.substring(2);
    final separator = rest.indexOf(':');
    return separator > 0 && separator + 1 < rest.length;
  }

  // ── Write ──────────────────────────────────────────────────────────────────

  /// Stores [value] (any JSON-serialisable object) under [key].
  ///
  /// [ttl] is the freshness duration. [retention] is the maximum time the
  /// entry may be retained (and served by [getStale]); it defaults to the
  /// explicit policy for the key, then to [ttl]. Retention may not be shorter
  /// than [ttl], and sensitive categories may never be extended.
  ///
  /// Returns false when [value] is null or cannot be JSON-encoded; in that
  /// case any existing valid entry is left untouched.
  Future<bool> set(
    String key,
    dynamic value, {
    required Duration ttl,
    Duration? retention,
  }) async {
    if (value == null) return false;
    if (ttl <= Duration.zero) {
      throw ArgumentError.value(ttl, 'ttl', 'must be positive');
    }

    final name = _logicalName(key);
    final effectiveRetention = retention ?? _retentionForName(name) ?? ttl;
    if (_isSensitiveName(name) && effectiveRetention > ttl) {
      throw ArgumentError(
        'Sensitive cache entry "$name" cannot use an extended retention window',
      );
    }
    if (effectiveRetention < ttl) {
      throw ArgumentError.value(
        effectiveRetention,
        'retention',
        'must not be shorter than ttl',
      );
    }

    final nowMs = _nowMs();
    final record = CacheRecord(
      writtenAtMs: nowMs,
      freshUntilMs: nowMs + ttl.inMilliseconds,
      discardAfterMs: nowMs + effectiveRetention.inMilliseconds,
      payload: value,
    );

    final writeFault = debugWriteFault;
    if (writeFault == CacheWriteFault.returnFalse) return false;

    String encoded;
    try {
      if (writeFault == CacheWriteFault.serialization) {
        throw const FormatException('Injected cache serialization failure');
      }
      encoded = jsonEncode(record.toEnvelope());
    } catch (_) {
      // Unsupported payload: keep the previous successful entry intact.
      return false;
    }
    if (writeFault == CacheWriteFault.writeException) {
      throw StateError('Injected cache write failure');
    }

    await _r.put(key, encoded);
    await _removeLegacy(key);
    return true;
  }

  Future<void> _removeLegacy(String key) async {
    if (_d.containsKey(key)) await _d.delete(key);
    if (_m.containsKey('${key}__ts')) await _m.delete('${key}__ts');
    if (_m.containsKey('${key}__ttl')) await _m.delete('${key}__ttl');
  }

  // ── Read ───────────────────────────────────────────────────────────────────

  /// Full lifecycle lookup for [key]. Decodes the stored entry once.
  Future<CacheLookup> lookup(String key) async {
    final nowMs = _nowMs();

    final rawRecord = _r.get(key);
    if (rawRecord != null) {
      final record = CacheRecord.tryDecode(
        rawRecord,
        nowMs: nowMs,
        maxFutureSkewMs: maxClockSkew.inMilliseconds,
      );
      if (record == null) return const CacheLookup.invalid();
      return CacheLookup.fromRecord(record, nowMs);
    }

    return _lookupLegacy(key, nowMs);
  }

  CacheLookup _lookupLegacy(String key, int nowMs) {
    final raw = _d.get(key);
    if (raw == null) return const CacheLookup.missing();

    final writtenAt = _m.get('${key}__ts');
    final ttlMs = _m.get('${key}__ttl');
    if (writtenAt == null || ttlMs == null || ttlMs <= 0) {
      // Orphaned payload without complete metadata: never serve it.
      return const CacheLookup.invalid();
    }
    if (!_isLegacyOwnershipSafe(key)) return const CacheLookup.invalid();
    if (writtenAt < 0 || writtenAt > nowMs + maxClockSkew.inMilliseconds) {
      return const CacheLookup.invalid();
    }

    dynamic payload;
    try {
      payload = jsonDecode(raw);
    } on FormatException {
      return const CacheLookup.invalid();
    }
    if (payload == null) return const CacheLookup.invalid();

    final retentionMs = _legacyRetentionMs(key, ttlMs);
    final record = CacheRecord(
      writtenAtMs: writtenAt,
      freshUntilMs: writtenAt + ttlMs,
      discardAfterMs: writtenAt + retentionMs,
      payload: payload,
    );
    return CacheLookup.fromRecord(record, nowMs);
  }

  /// Returns the cached value only while it is fresh. Stale entries are kept
  /// (so [getStale] can still use them) but are not returned here.
  Future<dynamic> get(String key) async {
    final result = await lookup(key);
    return result.state == CacheState.fresh ? result.value : null;
  }

  /// Returns retained data (fresh or stale within its retention window).
  /// Permanently expired, invalid and missing entries always return null.
  Future<dynamic> getStale(String key) async {
    final result = await lookup(key);
    return result.isRetained ? result.value : null;
  }

  /// True when the entry is missing, invalid, stale or expired — i.e. a normal
  /// cache-first load should refresh it.
  Future<bool> isExpired(String key) async {
    final result = await lookup(key);
    return result.state != CacheState.fresh;
  }

  Future<bool> isFresh(String key) async =>
      (await lookup(key)).state == CacheState.fresh;

  Future<bool> isRetained(String key) async => (await lookup(key)).isRetained;

  // ── Invalidate ────────────────────────────────────────────────────────────

  Future<void> invalidate(String key) async {
    await _r.delete(key);
    await _d.delete(key);
    await _m.delete('${key}__ts');
    await _m.delete('${key}__ttl');
  }

  Future<void> invalidateAll() async {
    await _r.clear();
    await _d.clear();
    await _m.clear();
  }

  // ── Close boxes (call in tests / app teardown) ────────────────────────────

  Future<void> dispose() async {
    await _records?.close();
    await _data?.close();
    await _meta?.close();
    _records = null;
    _data = null;
    _meta = null;
    _instance = null;
  }

  // ── Named TTL constants ────────────────────────────────────────────────────

  static const Duration profileTTL       = Duration(hours: 1);
  static const Duration bearerTokenTTL   = Duration(minutes: 55);
  static const Duration announcementsTTL = Duration(minutes: 30);
  static const Duration timetableTTL     = Duration(hours: 6);
  static const Duration qrDataTTL        = Duration(minutes: 10);
  static const Duration menusTTL         = Duration(hours: 6);
  static const Duration attendanceTTL    = Duration(minutes: 15);
  static const Duration messagesTTL      = Duration(minutes: 30);
  static const Duration resultsTTL       = Duration(minutes: 30);
  static const Duration feesTTL          = Duration(minutes: 30);
  static const Duration libraryTTL       = Duration(minutes: 30);
  static const Duration placementTTL     = Duration(minutes: 30);
  static const Duration generalTTL       = Duration(minutes: 15);
}
