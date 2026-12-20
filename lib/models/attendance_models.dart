import 'model_utils.dart';

/// One row of `GET /StudentAttendanceForServiceNew/{userId}/{token}/{deviceId}`.
///
/// Field names taken from the live response and the official Angular template
/// (`9217.a311b9bc6a1fb0fc.js`): CourseCode, CourseName, CourseType, Faculty,
/// Group, Section, Room, RollNumber, Last_Date, DutyLeave, Total, Total_Attd,
/// Total_Delv, Total_Perc, BatchYear, Name.
class AttendanceCourse {
  final String courseCode;
  final String courseName;
  final String courseType;
  final String faculty;
  final String group;
  final String section;
  final String room;
  final String rollNumber;
  final String lastDate;
  final String dutyLeave;
  final String batchYear;
  final String name;
  final double? totalPercent;
  final double? total;
  final double? totalAttended;
  final double? totalDelivered;
  final Map<String, dynamic> raw;

  const AttendanceCourse({
    required this.courseCode,
    required this.courseName,
    required this.courseType,
    required this.faculty,
    required this.group,
    required this.section,
    required this.room,
    required this.rollNumber,
    required this.lastDate,
    required this.dutyLeave,
    required this.batchYear,
    required this.name,
    required this.totalPercent,
    required this.total,
    required this.totalAttended,
    required this.totalDelivered,
    required this.raw,
  });

  factory AttendanceCourse.fromJson(Map<String, dynamic> json) {
    return AttendanceCourse(
      courseCode: asString(json['CourseCode'], '—'),
      courseName: asString(json['CourseName']),
      courseType: asString(json['CourseType']),
      faculty: asString(json['Faculty'], 'Unknown Faculty'),
      group: asString(json['Group']),
      section: asString(json['Section']),
      room: asString(json['Room']),
      rollNumber: asString(json['RollNumber']),
      lastDate: asString(json['Last_Date']),
      dutyLeave: asString(json['DutyLeave']),
      batchYear: asString(json['BatchYear']),
      name: asString(json['Name']),
      totalPercent: asDouble(json['Total_Perc']),
      total: asDouble(json['Total']),
      totalAttended: asDouble(json['Total_Attd']),
      totalDelivered: asDouble(json['Total_Delv']),
      raw: json,
    );
  }

  String get attendedLabel {
    if (totalAttended == null && totalDelivered == null) return '—';
    String s(double? v) => v == null ? '—' : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());
    return '${s(totalAttended)} / ${s(totalDelivered)}';
  }
}

/// One row of
/// `GET /StudentAttendanceDetailForService/{userId}/{token}/{deviceId}/{courseCode}`.
///
/// Fields from the official template (`8333.bae7d4fec5235fd2.js`):
/// AttendanceCode ("P"/"A"), AttendanceDate, AttendanceType, AttendanceTime,
/// BlockReason ("OK" = none), Name (faculty), LoginName (faculty UID).
class AttendanceDetailEntry {
  final String attendanceCode;
  final String attendanceDate;
  final String attendanceType;
  final String attendanceTime;
  final String blockReason;
  final String name;
  final String loginName;
  final Map<String, dynamic> raw;

  const AttendanceDetailEntry({
    required this.attendanceCode,
    required this.attendanceDate,
    required this.attendanceType,
    required this.attendanceTime,
    required this.blockReason,
    required this.name,
    required this.loginName,
    required this.raw,
  });

  factory AttendanceDetailEntry.fromJson(Map<String, dynamic> json) {
    return AttendanceDetailEntry(
      attendanceCode: asString(json['AttendanceCode']).toUpperCase(),
      attendanceDate: asString(json['AttendanceDate']),
      attendanceType: asString(json['AttendanceType']),
      attendanceTime: asString(json['AttendanceTime']),
      blockReason: asString(json['BlockReason']),
      name: asString(json['Name']),
      loginName: asString(json['LoginName']),
      raw: json,
    );
  }

  bool get isPresent => attendanceCode == 'P';
  bool get isAbsent => attendanceCode == 'A';
  bool get hasBlockReason =>
      blockReason.isNotEmpty && blockReason.toUpperCase() != 'OK';
}

/// One option of `GET /GetAttendanceRectificationReasons/{token}/{deviceId}/{userId}`.
/// Official template binds `t.Id` → value and `t.Description` → label.
class RectificationReason {
  final String id;
  final String description;
  final Map<String, dynamic> raw;

  const RectificationReason({
    required this.id,
    required this.description,
    required this.raw,
  });

  factory RectificationReason.fromJson(Map<String, dynamic> json) {
    return RectificationReason(
      id: asString(json['Id']),
      description: asString(json['Description'], 'Reason ${asString(json['Id'], '')}'),
      raw: json,
    );
  }
}

/// One row of `GET /GetMyAttendanceRectificationRequest/{token}/{deviceId}/{userId}`.
/// Fields from official template (`3670.d79f763fa836a1ce.js`):
/// RectificationId, Emp_name, EmpCode, RectificationDate, InTime, OutTime,
/// Description, Status.
class RectificationRequest {
  final String rectificationId;
  final String empName;
  final String empCode;
  final String rectificationDate;
  final String inTime;
  final String outTime;
  final String description;
  final String status;
  final Map<String, dynamic> raw;

  const RectificationRequest({
    required this.rectificationId,
    required this.empName,
    required this.empCode,
    required this.rectificationDate,
    required this.inTime,
    required this.outTime,
    required this.description,
    required this.status,
    required this.raw,
  });

  factory RectificationRequest.fromJson(Map<String, dynamic> json) {
    return RectificationRequest(
      rectificationId: asString(json['RectificationId']),
      empName: asString(json['Emp_name']),
      empCode: asString(json['EmpCode']),
      rectificationDate: asString(json['RectificationDate']),
      inTime: asString(json['InTime']),
      outTime: asString(json['OutTime']),
      description: asString(json['Description']),
      status: asString(json['Status']),
      raw: json,
    );
  }
}
