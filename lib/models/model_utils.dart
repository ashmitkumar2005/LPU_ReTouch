/// Shared tolerant parsing helpers for UMS payloads.
///
/// UMS mixes types freely between calls (numbers as strings, empty strings for
/// null, JSON sometimes double-encoded as a string). Every model should use
/// these instead of casting directly.
library;

String asString(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  final s = v.toString().trim();
  return s.isEmpty ? fallback : s;
}

double? asDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  return double.tryParse(s.replaceAll(RegExp(r'[^0-9.\-]'), ''));
}

int? asInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().replaceAll(RegExp(r'[^0-9\-]'), ''));
}

bool asBool(dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  final s = v.toString().trim().toLowerCase();
  return s == 'true' || s == '1' || s == 'yes';
}

/// Converts a decoded JSON value to a `Map<String, dynamic>`, or null.
Map<String, dynamic>? asMap(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((k, val) => MapEntry(k.toString(), val));
  return null;
}

/// Converts a decoded JSON value to a list of maps, skipping non-map rows.
List<Map<String, dynamic>> asMapList(dynamic v) {
  if (v is Map) {
    // Some endpoints wrap the array in a single named property.
    for (final entry in v.entries) {
      if (entry.value is List) return asMapList(entry.value);
    }
    return [asMap(v)!];
  }
  if (v is! List) return const [];
  final out = <Map<String, dynamic>>[];
  for (final item in v) {
    final m = asMap(item);
    if (m != null) out.add(m);
  }
  return out;
}

/// True when the row carries a non-empty `Error` field (UMS error envelope).
bool isErrorRow(Map<String, dynamic> row) {
  final err = row['Error'];
  return err != null && err.toString().trim().isNotEmpty;
}

/// Drops placeholder / error-only rows from a list response.
List<Map<String, dynamic>> cleanRows(dynamic v) {
  final rows = asMapList(v);
  return rows.where((r) => !isErrorRow(r)).toList();
}

/// "12/19/2026" → "19 Dec 2026"; returns input when it cannot be parsed.
String friendlyDate(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return '';
  // ISO
  final iso = DateTime.tryParse(t);
  if (iso != null) return _fmt(iso);
  // M/D/YYYY
  var m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(t);
  if (m != null) {
    final a = int.parse(m.group(1)!), b = int.parse(m.group(2)!);
    final y = int.parse(m.group(3)!);
    return _fmt(DateTime(y, a > 12 ? b : a, a > 12 ? a : b));
  }
  // DD-MM-YYYY
  m = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})$').firstMatch(t);
  if (m != null) {
    return _fmt(DateTime(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!)));
  }
  return t;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _fmt(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
