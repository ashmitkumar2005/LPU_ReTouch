import 'model_utils.dart';

/// One row of `GET /GetRMSViewResponseForService/{userId}/{token}/{deviceId}`.
/// Official bindings (`2825.…js`): Id, Subject, Description, Remarks, OrginDate.
class RmsRequest {
  final String id;
  final String subject;
  final String description;
  final String remarks;
  final String orginDate;
  final Map<String, dynamic> raw;

  const RmsRequest({
    required this.id,
    required this.subject,
    required this.description,
    required this.remarks,
    required this.orginDate,
    required this.raw,
  });

  factory RmsRequest.fromJson(Map<String, dynamic> json) => RmsRequest(
        id: asString(json['Id'], asString(json['ID'], asString(json['MessageId']))),
        subject: asString(json['Subject']),
        description: asString(json['Description']),
        remarks: asString(json['Remarks']),
        orginDate: asString(json['OrginDate'], asString(json['OriginDate'])),
        raw: json,
      );
}

/// Row of mobileapi `GET /api/Student/OnLeaveFaculty` (`8452.…js`):
/// courseCode, teacherName, section.
class TeacherOnLeave {
  final String courseCode;
  final String teacherName;
  final String section;
  final Map<String, dynamic> raw;

  const TeacherOnLeave({
    required this.courseCode,
    required this.teacherName,
    required this.section,
    required this.raw,
  });

  factory TeacherOnLeave.fromJson(Map<String, dynamic> json) => TeacherOnLeave(
        courseCode: asString(json['courseCode'], asString(json['CourseCode'])),
        teacherName: asString(json['teacherName'], asString(json['TeacherName'])),
        section: asString(json['section'], asString(json['Section'])),
        raw: json,
      );
}

/// Minor-polling area / preference row (`1367.…js`): areaName, areaCount,
/// isUpcoming, totalSeats, pref1Seats, selectionCriteria, percent,
/// cgpA0to3pt99, cgpA4to5pt99, cgpA6to7pt99, cgpAgteq8.
class MinorPollingArea {
  final String areaName;
  final String areaCount;
  final bool isUpcoming;
  final String totalSeats;
  final String pref1Seats;
  final String selectionCriteria;
  final String percent;
  final String cgpA0to3pt99;
  final String cgpA4to5pt99;
  final String cgpA6to7pt99;
  final String cgpAgteq8;
  final Map<String, dynamic> raw;

  const MinorPollingArea({
    required this.areaName,
    required this.areaCount,
    required this.isUpcoming,
    required this.totalSeats,
    required this.pref1Seats,
    required this.selectionCriteria,
    required this.percent,
    required this.cgpA0to3pt99,
    required this.cgpA4to5pt99,
    required this.cgpA6to7pt99,
    required this.cgpAgteq8,
    required this.raw,
  });

  factory MinorPollingArea.fromJson(Map<String, dynamic> json) => MinorPollingArea(
        areaName: asString(json['areaName'], asString(json['AreaName'])),
        areaCount: asString(json['areaCount'], asString(json['AreaCount'])),
        isUpcoming: asBool(json['isUpcoming']),
        totalSeats: asString(json['totalSeats'], asString(json['TotalSeats'])),
        pref1Seats: asString(json['pref1Seats']),
        selectionCriteria: asString(json['selectionCriteria']),
        percent: asString(json['percent']),
        cgpA0to3pt99: asString(json['cgpA0to3pt99']),
        cgpA4to5pt99: asString(json['cgpA4to5pt99']),
        cgpA6to7pt99: asString(json['cgpA6to7pt99']),
        cgpAgteq8: asString(json['cgpAgteq8']),
        raw: json,
      );
}

/// Gamification school row (`382.…js`): monthText, schoolRank, schoolName,
/// schoolPoints.
class GamificationSchool {
  final String monthText;
  final String schoolRank;
  final String schoolName;
  final String schoolPoints;
  final Map<String, dynamic> raw;

  const GamificationSchool({
    required this.monthText,
    required this.schoolRank,
    required this.schoolName,
    required this.schoolPoints,
    required this.raw,
  });

  factory GamificationSchool.fromJson(Map<String, dynamic> json) => GamificationSchool(
        monthText: asString(json['monthText'], asString(json['MonthText'])),
        schoolRank: asString(json['schoolRank'], asString(json['SchoolRank'])),
        schoolName: asString(json['schoolName'], asString(json['SchoolName'])),
        schoolPoints: asString(json['schoolPoints'], asString(json['SchoolPoints'])),
        raw: json,
      );
}

/// TenToThrive dialogue row (`6805.…js`): lectureDate, lectureTime, courseCode,
/// section, dialogueType, studentYear, dialogue, objective.
class ThriveDialogue {
  final String lectureDate;
  final String lectureTime;
  final String courseCode;
  final String section;
  final String dialogueType;
  final String studentYear;
  final String dialogue;
  final String objective;
  final Map<String, dynamic> raw;

  const ThriveDialogue({
    required this.lectureDate,
    required this.lectureTime,
    required this.courseCode,
    required this.section,
    required this.dialogueType,
    required this.studentYear,
    required this.dialogue,
    required this.objective,
    required this.raw,
  });

  factory ThriveDialogue.fromJson(Map<String, dynamic> json) {
    final result = asMap(json['result']);
    String pick(String k) => asString(json[k], asString(result?[k]));
    return ThriveDialogue(
      lectureDate: pick('lectureDate'),
      lectureTime: pick('lectureTime'),
      courseCode: pick('courseCode'),
      section: pick('section'),
      dialogueType: pick('dialogueType'),
      studentYear: pick('studentYear'),
      dialogue: pick('dialogue'),
      objective: pick('objective'),
      raw: json,
    );
  }
}

/// Row of `GET /GetStudentFeedbackData/{userId}/{token}/{deviceId}` response
/// `{Questions: [...], Schedule: ...}` (`2873.…js`).
class StudentFeedbackData {
  final List<Map<String, dynamic>> questions;
  final dynamic schedule;
  final Map<String, dynamic> raw;

  const StudentFeedbackData({
    required this.questions,
    required this.schedule,
    required this.raw,
  });

  factory StudentFeedbackData.fromJson(dynamic data) {
    final root = asMap(data) ?? <String, dynamic>{};
    return StudentFeedbackData(
      questions: asMapList(root['Questions'] ?? root['questions']),
      schedule: root['Schedule'] ?? root['schedule'],
      raw: root,
    );
  }
}
