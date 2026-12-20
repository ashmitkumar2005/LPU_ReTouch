import '../utils/timetable_parser.dart';
import 'model_utils.dart';

/// One regular class row of
/// `GET /StudentTimeTableForService/{userId}/{token}/{deviceId}`.
///
/// Official fields: AttendanceDay, Day (numeric 1..7, 0 = placeholder),
/// AttendanceTime, Description ("C:.. /G:.. /R:.. /...").  The description is
/// parsed with the same regexes the app has always used.
class TimetableEntry {
  final String weekday;
  final String attendanceDay;
  final int? day;
  final String attendanceTime;
  final String description;
  final String code;
  final String type;
  final String group;
  final String room;
  final Map<String, dynamic> raw;

  const TimetableEntry({
    required this.weekday,
    required this.attendanceDay,
    required this.day,
    required this.attendanceTime,
    required this.description,
    required this.code,
    required this.type,
    required this.group,
    required this.room,
    required this.raw,
  });

  /// Returns null for placeholder rows (Day == 0 / AttendanceDay == "NA").
  static TimetableEntry? tryFromJson(Map<String, dynamic> json) {
    final weekday = resolveWeekdayName(json);
    if (weekday == null) return null;
    final desc = asString(json['Description']);
    final codeMatch = RegExp(r'C:([^\s/]+)').firstMatch(desc);
    final groupMatch = RegExp(r'G:([^\s/]+)').firstMatch(desc);
    final roomMatch = RegExp(r'R:\s?([^\n/]+)').firstMatch(desc);
    final type = desc.split('/').first.trim();
    final code = codeMatch?.group(1) ?? type;
    final room = roomMatch?.group(1)?.trim() ?? '';
    return TimetableEntry(
      weekday: weekday,
      attendanceDay: asString(json['AttendanceDay']),
      day: asInt(json['Day']),
      attendanceTime: asString(json['AttendanceTime']),
      description: desc,
      code: code.toUpperCase(),
      type: type,
      group: groupMatch?.group(1) ?? '',
      room: room.isNotEmpty ? room : 'Room',
      raw: json,
    );
  }
}

/// One row of
/// `GET /GetMakeupandAdjustmentforStudents/{token}/{deviceId}/{userId}`.
///
/// Nine fields (see docs/OFFICIAL_API_INVENTORY.md → "Makeup / adjustment
/// endpoints — resolved"). There is no weekday field: make-ups are date
/// specific and placed using `makeupAdjustmentDate`.
class MakeupClass {
  final String courseCode;
  final String groupNo;
  final String attendanceType;
  final String category;
  final String lectureTime;
  final String roomNo;
  final String sectionNo;
  final String makeupAdjustmentBy;
  final String makeupAdjustmentDate;
  final DateTime? parsedDate;
  final Map<String, dynamic> raw;

  const MakeupClass({
    required this.courseCode,
    required this.groupNo,
    required this.attendanceType,
    required this.category,
    required this.lectureTime,
    required this.roomNo,
    required this.sectionNo,
    required this.makeupAdjustmentBy,
    required this.makeupAdjustmentDate,
    required this.parsedDate,
    required this.raw,
  });

  factory MakeupClass.fromJson(Map<String, dynamic> json) {
    final rawDate = asString(json['MakeupAdjustmentDate']);
    return MakeupClass(
      courseCode: asString(json['CourseCode']).toUpperCase(),
      groupNo: asString(json['GroupNo']),
      attendanceType: asString(json['AttendanceType']),
      category: asString(json['Category']),
      lectureTime: asString(json['LectureTime']),
      roomNo: asString(json['RoomNo']),
      sectionNo: asString(json['SectionNo']),
      makeupAdjustmentBy: asString(json['MakeupAdjustmentBy']),
      makeupAdjustmentDate: rawDate,
      parsedDate: parseMakeupDate(rawDate),
      raw: json,
    );
  }

  /// Display map used by the timetable cards (same shape as before).
  Map<String, String> toDisplayMap() => {
        'code': courseCode,
        'type': attendanceType,
        'group': groupNo,
        'room': roomNo.isNotEmpty ? roomNo : 'Room',
        'time': lectureTime,
        'section': sectionNo,
        'category': category,
        'by': makeupAdjustmentBy,
        'date': makeupAdjustmentDate,
        'status': 'makeup',
      };
}
