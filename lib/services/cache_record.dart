import 'dart:convert';

/// Lifecycle state of one logical cache entry.
enum CacheState {
  /// No stored record exists (neither new-format nor legacy).
  missing,

  /// The record is inside its freshness window.
  fresh,

  /// The record is past its freshness window but still inside its retention
  /// window. It may only be served by an explicit stale lookup.
  stale,

  /// The record is past its retention window and must never be served again.
  expired,

  /// The record cannot be decoded or violates the expected schema/metadata.
  invalid,
}

/// Result of a single cache lookup.
///
/// [value] is only populated for [CacheState.fresh] and [CacheState.stale].
/// Expired and invalid entries keep [value] null so callers cannot serve them
/// by accident.
class CacheLookup {
  final dynamic value;
  final CacheState state;
  final DateTime? writtenAt;
  final DateTime? freshUntil;
  final DateTime? discardAfter;

  const CacheLookup._(
    this.value,
    this.state,
    this.writtenAt,
    this.freshUntil,
    this.discardAfter,
  );

  const CacheLookup.missing()
      : this._(null, CacheState.missing, null, null, null);

  const CacheLookup.invalid()
      : this._(null, CacheState.invalid, null, null, null);

  factory CacheLookup.fromRecord(CacheRecord record, int nowMs) {
    final state = record.stateAt(nowMs);
    final retained = state == CacheState.fresh || state == CacheState.stale;
    return CacheLookup._(
      retained ? record.payload : null,
      state,
      DateTime.fromMillisecondsSinceEpoch(record.writtenAtMs),
      DateTime.fromMillisecondsSinceEpoch(record.freshUntilMs),
      DateTime.fromMillisecondsSinceEpoch(record.discardAfterMs),
    );
  }

  bool get isFresh => state == CacheState.fresh;
  bool get isStale => state == CacheState.stale;
  bool get isRetained => state == CacheState.fresh || state == CacheState.stale;
  bool get hasValue => isRetained;
}

/// Versioned representation of one cache entry.
///
/// A record is encoded as a single JSON object. [envelopeKey] is a sentinel
/// that prevents a legacy payload which happens to contain keys such as
/// `schemaVersion` from being mistaken for a record.
///
/// All timestamps are integer epoch milliseconds. The payload must be
/// JSON-serialisable (map, list, string, number, bool, or a nested combination
/// of those). Null payloads are rejected by [CacheService.set] and by
/// [tryDecode] because a null value cannot be distinguished from "no data".
class CacheRecord {
  static const int currentSchemaVersion = 1;
  static const String envelopeKey = 'lpu_cache_record';
  static const int envelopeTag = 1;

  final int schemaVersion;
  final int writtenAtMs;
  final int freshUntilMs;
  final int discardAfterMs;
  final dynamic payload;

  const CacheRecord({
    this.schemaVersion = currentSchemaVersion,
    required this.writtenAtMs,
    required this.freshUntilMs,
    required this.discardAfterMs,
    required this.payload,
  });

  /// Boundary rules:
  ///  * `now < freshUntilMs`              → fresh
  ///  * `freshUntilMs <= now < discard`   → stale
  ///  * `now >= discardAfterMs`           → expired
  CacheState stateAt(int nowMs) {
    if (nowMs < freshUntilMs) return CacheState.fresh;
    if (nowMs < discardAfterMs) return CacheState.stale;
    return CacheState.expired;
  }

  Map<String, dynamic> toEnvelope() => <String, dynamic>{
        envelopeKey: envelopeTag,
        'schemaVersion': schemaVersion,
        'writtenAtMs': writtenAtMs,
        'freshUntilMs': freshUntilMs,
        'discardAfterMs': discardAfterMs,
        'payload': payload,
      };

  /// Decodes a stored record, returning null when it is malformed, uses an
  /// unsupported schema, has inconsistent timestamps, or is excessively
  /// future-dated relative to [nowMs].
  static CacheRecord? tryDecode(
    String raw, {
    required int nowMs,
    required int maxFutureSkewMs,
  }) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    if (decoded[envelopeKey] != envelopeTag) return null;

    final version = decoded['schemaVersion'];
    if (version is! int || version != currentSchemaVersion) return null;

    final writtenAt = decoded['writtenAtMs'];
    final freshUntil = decoded['freshUntilMs'];
    final discardAfter = decoded['discardAfterMs'];
    if (writtenAt is! int || freshUntil is! int || discardAfter is! int) {
      return null;
    }
    if (writtenAt < 0 || freshUntil < writtenAt || discardAfter < freshUntil) {
      return null;
    }
    if (writtenAt > nowMs + maxFutureSkewMs) return null;
    if (!decoded.containsKey('payload')) return null;

    final payload = decoded['payload'];
    if (payload == null) return null;

    return CacheRecord(
      schemaVersion: version,
      writtenAtMs: writtenAt,
      freshUntilMs: freshUntil,
      discardAfterMs: discardAfter,
      payload: payload,
    );
  }
}
