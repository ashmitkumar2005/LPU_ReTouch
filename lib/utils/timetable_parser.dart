/// Parsers for LPU Touch v23.53 timetable + makeup/adjustment payloads.
///
/// Field contract (observed in the official app's JS bundle and confirmed
/// against the live UMS response on 2026-12-19):
///
///   StudentTimeTableForService rows:
///     { AttendanceDay: "Monday" | "NA", Day: 1..7 | 0,
///       AttendanceTime: "09:00 AM - 10:00 AM", Description: "... C:.. G:.. R:.." }
///     The placeholder row ("timetable available shortly") has Day == 0 and
///     AttendanceDay == "NA" and MUST NOT be rendered as a class.
///
///   GetMakeupandAdjustmentforStudents rows (separate endpoint, path order is
///   {token}/{deviceId}/{userId}, NOT the usual {userId}/{token}/{deviceId}):
///     { CourseCode, GroupNo, AttendanceType, Category, LectureTime, RoomNo,
///       SectionNo, MakeupAdjustmentBy, MakeupAdjustmentDate }
///     There is NO weekday field: makeups are one-off, date-specific classes.
library;

const List<String> kWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Resolves a timetable row to a canonical weekday name (e.g. "Monday").
///
/// Prefers `AttendanceDay` (what the official app groups by), then falls back
/// to `WeekDay`, then to the numeric `Day` (1 = Monday ... 7 = Sunday).
/// Returns `null` for placeholder rows (`Day == 0` / `AttendanceDay == "NA"`)
/// and for anything that cannot be mapped to a weekday.
String? resolveWeekdayName(dynamic row) {
  if (row is! Map) return null;

  final attendanceDay = (row['AttendanceDay']?.toString() ?? '').trim();
  final dayRaw = (row['Day']?.toString() ?? '').trim();

  // Official placeholder row — not a real class.
  if (attendanceDay.toUpperCase() == 'NA' || dayRaw == '0') return null;

  String raw = attendanceDay;
  if (raw.isEmpty) raw = (row['WeekDay']?.toString() ?? '').trim();
  if (raw.isEmpty) raw = dayRaw;
  if (raw.isEmpty) return null;

  final numeric = int.tryParse(raw);
  if (numeric != null) {
    return (numeric >= 1 && numeric <= 7) ? kWeekdays[numeric - 1] : null;
  }

  final lower = raw.toLowerCase();
  for (final day in kWeekdays) {
    if (lower == day.toLowerCase()) return day;
  }
  // Short forms: "Mon", "Tue", "Wed" ...
  for (final day in kWeekdays) {
    if (lower.startsWith(day.substring(0, 3).toLowerCase())) return day;
  }
  return null;
}

/// True for the "timetable will be available shortly" placeholder row.
bool isTimetablePlaceholder(dynamic row) => resolveWeekdayName(row) == null;

/// Tolerant date parser for `MakeupAdjustmentDate`.
///
/// The official app never parses this value (it prints it verbatim), and the
/// exact server format is not declared in the bundle. Sibling UMS endpoints
/// use M/D/YYYY, DD-MM-YYYY and "31 December 2026" — so accept all of them,
/// plus ISO-8601 and DD.MM.YYYY. Returns `null` when nothing matches.
DateTime? parseMakeupDate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  DateTime? valid(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day);
    return (dt.year == year && dt.month == month && dt.day == day) ? dt : null;
  }

  int normYear(String y) {
    final v = int.parse(y);
    return v < 100 ? 2000 + v : v;
  }

  // yyyy-MM-dd / ISO timestamps
  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(text);
  if (m != null) {
    return valid(int.parse(m.group(1)!), int.parse(m.group(2)!),
        int.parse(m.group(3)!));
  }
  final iso = DateTime.tryParse(text);
  if (iso != null) return DateTime(iso.year, iso.month, iso.day);

  // DD-MM-YYYY
  m = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{2,4})$').firstMatch(text);
  if (m != null) {
    return valid(
        normYear(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
  }

  // DD.MM.YYYY
  m = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{2,4})$').firstMatch(text);
  if (m != null) {
    return valid(
        normYear(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
  }

  // M/D/YYYY (UMS sibling endpoints) — fall back to D/M when the first part > 12
  m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2,4})$').firstMatch(text);
  if (m != null) {
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!);
    final y = normYear(m.group(3)!);
    return a > 12 ? valid(y, b, a) : valid(y, a, b);
  }

  // "31 December 2026" / "31 Dec 2026" / "December 31, 2026"
  const months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  int? monthOf(String name) {
    final key = name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    for (final entry in months.entries) {
      if (key.startsWith(entry.key) || entry.key.startsWith(key)) {
        return entry.value;
      }
    }
    return null;
  }

  m = RegExp(r'^(\d{1,2})\s+([A-Za-z]+)\.?,?\s+(\d{4})$').firstMatch(text);
  if (m != null) {
    final month = monthOf(m.group(2)!);
    if (month != null) {
      return valid(int.parse(m.group(3)!), month, int.parse(m.group(1)!));
    }
  }
  m = RegExp(r'^([A-Za-z]+)\.?\s+(\d{1,2}),?\s+(\d{4})$').firstMatch(text);
  if (m != null) {
    final month = monthOf(m.group(1)!);
    if (month != null) {
      return valid(int.parse(m.group(3)!), month, int.parse(m.group(2)!));
    }
  }

  return null;
}

/// True when [date] is the same calendar day as [now].
bool isSameDay(DateTime date, DateTime now) =>
    date.year == now.year && date.month == now.month && date.day == now.day;

/// Normalises one makeup API row into the display map used by the timetable
/// cards. Returns `null` for non-map rows.
Map<String, String>? makeupEntryForDay(dynamic item, {String? weekday}) {
  if (item is! Map) return null;
  final room = (item['RoomNo']?.toString() ?? '').trim();
  return {
    'code': (item['CourseCode']?.toString() ?? '').toUpperCase(),
    'type': item['AttendanceType']?.toString() ?? '',
    'group': item['GroupNo']?.toString() ?? '',
    'room': room.isNotEmpty ? room : 'Room',
    'time': (item['LectureTime']?.toString() ?? '').trim(),
    'section': item['SectionNo']?.toString() ?? '',
    'category': item['Category']?.toString() ?? '',
    'by': item['MakeupAdjustmentBy']?.toString() ?? '',
    'date': item['MakeupAdjustmentDate']?.toString().trim() ?? '',
    'status': 'makeup',
    if (weekday != null) 'weekday': weekday,
  };
}
