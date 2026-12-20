import 'model_utils.dart';

/// Result row of `GET /StudentResultForService/{userId}/{token}/{deviceId}`.
/// Official bindings (`8267.…js`): RomanTerm, CourseCode, Course,
/// TermPercentOrTGPA, GradeOrMarks ("Grade: A+" / "Marks: ...").
class SemesterResultRow {
  final String romanTerm;
  final String courseCode;
  final String course;
  final String termPercentOrTgpa;
  final String gradeOrMarks;
  final Map<String, dynamic> raw;

  const SemesterResultRow({
    required this.romanTerm,
    required this.courseCode,
    required this.course,
    required this.termPercentOrTgpa,
    required this.gradeOrMarks,
    required this.raw,
  });

  factory SemesterResultRow.fromJson(Map<String, dynamic> json) {
    final g = asString(json['GradeOrMarks']);
    final parts = g.split(': ');
    return SemesterResultRow(
      romanTerm: asString(json['RomanTerm']),
      courseCode: asString(json['CourseCode']),
      course: asString(json['Course']),
      termPercentOrTgpa: asString(json['TermPercentOrTGPA'], asString(json['TermPercentOrCGPA'])),
      // Official app splits "Grade: X" and keeps the second part for display,
      // while the full text is retained in `raw`.
      gradeOrMarks: parts.length > 1 ? parts.sublist(1).join(': ') : g,
      raw: json,
    );
  }

  String get gradeLabel {
    final full = asString(raw['GradeOrMarks']);
    return full.isNotEmpty ? full : gradeOrMarks;
  }
}

/// Row of `GET /StudentResultMarksForService/{userId}/{token}/{deviceId}`.
/// Official bindings (`8824.…js`): Termid, CourseCode, Coursename, ExamType,
/// MarksObtd, MarksMax, WMarksObtd, WeightMarksMax.
class MarksDetailRow {
  final String termId;
  final String courseCode;
  final String courseName;
  final String examType;
  final String marksObtd;
  final String marksMax;
  final String wMarksObtd;
  final String weightMarksMax;
  final Map<String, dynamic> raw;

  const MarksDetailRow({
    required this.termId,
    required this.courseCode,
    required this.courseName,
    required this.examType,
    required this.marksObtd,
    required this.marksMax,
    required this.wMarksObtd,
    required this.weightMarksMax,
    required this.raw,
  });

  factory MarksDetailRow.fromJson(Map<String, dynamic> json) {
    return MarksDetailRow(
      termId: asString(json['Termid'], asString(json['TermId'])),
      courseCode: asString(json['CourseCode']),
      courseName: asString(json['Coursename'], asString(json['CourseName'])),
      examType: asString(json['ExamType'], asString(json['ExamTypeShortName'])),
      marksObtd: asString(json['MarksObtd'], asString(json['MarksObtained'])),
      marksMax: asString(json['MarksMax'], asString(json['MaximumMarks'])),
      wMarksObtd: asString(json['WMarksObtd'], asString(json['WtMarksObtained'])),
      weightMarksMax: asString(json['WeightMarksMax'], asString(json['WtMaximumMarks'])),
      raw: json,
    );
  }
}

/// Row of `GET /StudentReappearResultForService/{userId}/{token}/{deviceId}`.
/// Official bindings (`5752.…js`): Termid, RomanTerm, CourseCode,
/// GradeOrMarks, DetailTerm.
class ReappearResultRow {
  final String termId;
  final String romanTerm;
  final String courseCode;
  final String gradeOrMarks;
  final String detailTerm;
  final Map<String, dynamic> raw;

  const ReappearResultRow({
    required this.termId,
    required this.romanTerm,
    required this.courseCode,
    required this.gradeOrMarks,
    required this.detailTerm,
    required this.raw,
  });

  factory ReappearResultRow.fromJson(Map<String, dynamic> json) {
    return ReappearResultRow(
      termId: asString(json['Termid'], asString(json['TermId'])),
      romanTerm: asString(json['RomanTerm']),
      courseCode: asString(json['CourseCode']),
      gradeOrMarks: asString(json['GradeOrMarks']),
      detailTerm: asString(json['DetailTerm']),
      raw: json,
    );
  }
}

/// Row of `GET /GetODLStudentAllMarks/{token}/{deviceId}/{userId}`.
/// Official bindings (`7411.…js`): TermId, CourseName, MarksType,
/// MaximumMarks, MarksObtained, WtMaximumMarks, WtMarksObtained.
class OdlMarksRow {
  final String termId;
  final String courseName;
  final String marksType;
  final String maximumMarks;
  final String marksObtained;
  final String wtMaximumMarks;
  final String wtMarksObtained;
  final Map<String, dynamic> raw;

  const OdlMarksRow({
    required this.termId,
    required this.courseName,
    required this.marksType,
    required this.maximumMarks,
    required this.marksObtained,
    required this.wtMaximumMarks,
    required this.wtMarksObtained,
    required this.raw,
  });

  factory OdlMarksRow.fromJson(Map<String, dynamic> json) {
    return OdlMarksRow(
      termId: asString(json['TermId']),
      courseName: asString(json['CourseName']),
      marksType: asString(json['MarksType']),
      maximumMarks: asString(json['MaximumMarks']),
      marksObtained: asString(json['MarksObtained']),
      wtMaximumMarks: asString(json['WtMaximumMarks']),
      wtMarksObtained: asString(json['WtMarksObtained']),
      raw: json,
    );
  }
}

/// Row of `GET /GetStudentAcademicTaskMarks/{token}/{deviceId}/{userId}`.
/// Official bindings (`158.…js`): CourseCode, Title, Category, MarksObtained,
/// MaxMarks, Reason, MarksOBT, MarksPercentage, FileUrl.
class AssignmentMarksRow {
  final String courseCode;
  final String title;
  final String category;
  final String marksObtained;
  final String maxMarks;
  final String reason;
  final String marksObt;
  final String marksPercentage;
  final String fileUrl;
  final Map<String, dynamic> raw;

  const AssignmentMarksRow({
    required this.courseCode,
    required this.title,
    required this.category,
    required this.marksObtained,
    required this.maxMarks,
    required this.reason,
    required this.marksObt,
    required this.marksPercentage,
    required this.fileUrl,
    required this.raw,
  });

  factory AssignmentMarksRow.fromJson(Map<String, dynamic> json) {
    return AssignmentMarksRow(
      courseCode: asString(json['CourseCode']),
      title: asString(json['Title']),
      category: asString(json['Category']),
      marksObtained: asString(json['MarksObtained']),
      maxMarks: asString(json['MaxMarks']),
      reason: asString(json['Reason']),
      marksObt: asString(json['MarksOBT']),
      marksPercentage: asString(json['MarksPercentage']),
      fileUrl: asString(json['FileUrl']),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/Student/GetStudentMarks` → `{item1: [...]}`.
/// Official bindings (`9382.…js`): termId, courseCode, coursename,
/// examTypeShortName, marksObtd, marksMax, wMarksObtd, weightMarksMax.
class SubjectMarksRow {
  final String termId;
  final String courseCode;
  final String courseName;
  final String examType;
  final String marksObtd;
  final String marksMax;
  final String wMarksObtd;
  final String weightMarksMax;
  final Map<String, dynamic> raw;

  const SubjectMarksRow({
    required this.termId,
    required this.courseCode,
    required this.courseName,
    required this.examType,
    required this.marksObtd,
    required this.marksMax,
    required this.wMarksObtd,
    required this.weightMarksMax,
    required this.raw,
  });

  factory SubjectMarksRow.fromJson(Map<String, dynamic> json) {
    return SubjectMarksRow(
      termId: asString(json['termId'], asString(json['TermId'])),
      courseCode: asString(json['courseCode'], asString(json['CourseCode'])),
      courseName: asString(json['coursename'], asString(json['CourseName'])),
      examType: asString(json['examTypeShortName'], asString(json['ExamType'])),
      marksObtd: asString(json['marksObtd'], asString(json['MarksObtd'])),
      marksMax: asString(json['marksMax'], asString(json['MarksMax'])),
      wMarksObtd: asString(json['wMarksObtd'], asString(json['WMarksObtd'])),
      weightMarksMax: asString(json['weightMarksMax'], asString(json['WeightMarksMax'])),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/Student/SeatingPlan` (array).
/// Official bindings (`6582.…js`): date, time, roomNo, courseCode,
/// courseName, reportingTime, defaulterDetail.
class SeatingPlanRow {
  final String date;
  final String time;
  final String roomNo;
  final String courseCode;
  final String courseName;
  final String reportingTime;
  final String defaulterDetail;
  final Map<String, dynamic> raw;

  const SeatingPlanRow({
    required this.date,
    required this.time,
    required this.roomNo,
    required this.courseCode,
    required this.courseName,
    required this.reportingTime,
    required this.defaulterDetail,
    required this.raw,
  });

  factory SeatingPlanRow.fromJson(Map<String, dynamic> json) {
    return SeatingPlanRow(
      date: asString(json['date']),
      time: asString(json['time']),
      roomNo: asString(json['roomNo']),
      courseCode: asString(json['courseCode']),
      courseName: asString(json['courseName']),
      reportingTime: asString(json['reportingTime']),
      defaulterDetail: asString(json['defaulterDetail']),
      raw: json,
    );
  }
}

class AdmitCardCourse {
  final String courseCode;
  final String term;
  final String eDate;
  final String examType;
  final String reportingTime;
  final String examTimings;
  final Map<String, dynamic> raw;

  const AdmitCardCourse({
    required this.courseCode,
    required this.term,
    required this.eDate,
    required this.examType,
    required this.reportingTime,
    required this.examTimings,
    required this.raw,
  });

  factory AdmitCardCourse.fromJson(Map<String, dynamic> json) {
    return AdmitCardCourse(
      courseCode: asString(json['CourseCode']),
      term: asString(json['Term']),
      eDate: asString(json['EDate']),
      examType: asString(json['ExamType']),
      reportingTime: asString(json['ReportingTime']),
      examTimings: asString(json['ExamTimings']),
      raw: json,
    );
  }
}

/// Response of `GET /GetStudentAdmitCard/{token}/{deviceId}/{userId}`.
/// Official bindings (`7161.…js`): center fields on the wrapper, student fields
/// (Name, RegdNo, PName, ECode) and a `Courses` list.
class AdmitCard {
  final String centerCode;
  final String centerName;
  final String centerAddress;
  final String name;
  final String regdNo;
  final String pName;
  final String eCode;
  final List<AdmitCardCourse> courses;
  final Map<String, dynamic> raw;

  const AdmitCard({
    required this.centerCode,
    required this.centerName,
    required this.centerAddress,
    required this.name,
    required this.regdNo,
    required this.pName,
    required this.eCode,
    required this.courses,
    required this.raw,
  });

  factory AdmitCard.fromJson(Map<String, dynamic> json) {
    final inner = asMap(json['value']) ?? json;
    String pick(String k) => asString(inner[k], asString(json[k]));
    return AdmitCard(
      centerCode: asString(json['CenterCode'], asString(json['LCCode'], asString(inner['CenterCode']))),
      centerName: asString(json['Centername'], asString(json['CenterName'], asString(inner['CenterName']))),
      centerAddress: asString(json['CenterAddress'], asString(inner['CenterAddress'])),
      name: pick('Name'),
      regdNo: pick('RegdNo'),
      pName: pick('PName'),
      eCode: pick('ECode'),
      courses: asMapList(inner['Courses'] ?? json['Courses'])
          .map(AdmitCardCourse.fromJson)
          .toList(),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/Student/DisplayExamAttendance` → `{item1: [...]}`.
/// Official bindings (`7731.…js`): courseCode, courseName, termId, examType,
/// examDate, examTiming (+ seat/status).
class ExamAttendanceRow {
  final String courseCode;
  final String courseName;
  final String termId;
  final String examType;
  final String examDate;
  final String examTiming;
  final String seat;
  final String status;
  final Map<String, dynamic> raw;

  const ExamAttendanceRow({
    required this.courseCode,
    required this.courseName,
    required this.termId,
    required this.examType,
    required this.examDate,
    required this.examTiming,
    required this.seat,
    required this.status,
    required this.raw,
  });

  factory ExamAttendanceRow.fromJson(Map<String, dynamic> json) {
    return ExamAttendanceRow(
      courseCode: asString(json['courseCode'], asString(json['CourseCode'])),
      courseName: asString(json['courseName'], asString(json['CourseName'])),
      termId: asString(json['termId'], asString(json['TermId'])),
      examType: asString(json['examType'], asString(json['ExamType'])),
      examDate: asString(json['examDate'], asString(json['ExamDate'])),
      examTiming: asString(json['examTiming'], asString(json['ExamTiming'])),
      seat: asString(json['seat'], asString(json['Seat'])),
      status: asString(json['status'], asString(json['Status'])),
      raw: json,
    );
  }
}

/// Row of mobileapi `GET /api/Student/GetSamplePaper` → `{item1: [...]}`.
/// Official bindings (`6933.…js`): semester, semesterName, courseCode,
/// courseTitle, fileUrl.
class SamplePaperRow {
  final String semester;
  final String semesterName;
  final String courseCode;
  final String courseTitle;
  final String fileUrl;
  final Map<String, dynamic> raw;

  const SamplePaperRow({
    required this.semester,
    required this.semesterName,
    required this.courseCode,
    required this.courseTitle,
    required this.fileUrl,
    required this.raw,
  });

  factory SamplePaperRow.fromJson(Map<String, dynamic> json) {
    return SamplePaperRow(
      semester: asString(json['semester'], asString(json['SemesterName'])),
      semesterName: asString(
          json['SemesterName'], asString(json['semesterName'], asString(json['semester']))),
      courseCode: asString(json['courseCode']),
      courseTitle: asString(json['courseTitle']),
      fileUrl: asString(json['fileUrl'], asString(json['FileUrl'])),
      raw: json,
    );
  }
}

/// Row of `GET /GetEventsListingForService/{userId}/F/{token}/{deviceId}`.
/// Official bindings (`3983.…js`): Title, Venue, EventDate, EventTime,
/// Description / Content.
class EventItem {
  final String title;
  final String venue;
  final String eventDate;
  final String eventTime;
  final String description;
  final Map<String, dynamic> raw;

  const EventItem({
    required this.title,
    required this.venue,
    required this.eventDate,
    required this.eventTime,
    required this.description,
    required this.raw,
  });

  factory EventItem.fromJson(Map<String, dynamic> json) {
    return EventItem(
      title: asString(json['Title']),
      venue: asString(json['Venue']),
      eventDate: asString(json['EventDate']),
      eventTime: asString(json['EventTime']),
      description: asString(json['Description'], asString(json['Content'])),
      raw: json,
    );
  }
}

/// Row of `GET /GetQuizCount/{token}/{deviceId}/{userId}`.
class QuizSubject {
  final String courseCode;
  final String courseName;
  final Map<String, dynamic> raw;

  const QuizSubject({required this.courseCode, required this.courseName, required this.raw});

  factory QuizSubject.fromJson(Map<String, dynamic> json) {
    return QuizSubject(
      courseCode: asString(json['CourseCode'], asString(json['courseCode'])),
      courseName: asString(json['CourseName'], asString(json['courseName'], asString(json['Title']))),
      raw: json,
    );
  }
}

/// Row of `GetLectureQuizCount` (pending) or `GetQuickQuizCompletedQuizs`.
class QuizItem {
  final String quizId;
  final String courseCode;
  final String lectureType;
  final String lectureDate;
  final String lectureFromTime;
  final String noOfQuestions;
  final String rightAnswers;
  final String lectureNumber;
  final String facultyLogin;
  final String alongWithFeedback;
  final Map<String, dynamic> raw;

  const QuizItem({
    required this.quizId,
    required this.courseCode,
    required this.lectureType,
    required this.lectureDate,
    required this.lectureFromTime,
    required this.noOfQuestions,
    required this.rightAnswers,
    required this.lectureNumber,
    required this.facultyLogin,
    required this.alongWithFeedback,
    required this.raw,
  });

  factory QuizItem.fromJson(Map<String, dynamic> json) {
    return QuizItem(
      quizId: asString(json['QuizId']),
      courseCode: asString(json['CourseCode']),
      lectureType: asString(json['LectureType']),
      lectureDate: asString(json['LectureDate']),
      lectureFromTime: asString(json['LectureFromTime']),
      noOfQuestions: asString(json['NoOfQuestions']),
      rightAnswers: asString(json['RightAnswers']),
      lectureNumber: asString(json['LectureNumber']),
      facultyLogin: asString(json['FacultyLogin']),
      alongWithFeedback: asString(json['AlongWithFeedback']),
      raw: json,
    );
  }
}

/// `Ratings` / `Questions` returned by
/// `GET /GetQuickQuizQuestions/{token}/{deviceId}/{userId}/{quizId}/{lectureType}`.
class QuizQuestionData {
  final List<Map<String, dynamic>> ratings;
  final List<Map<String, dynamic>> questions;
  final Map<String, dynamic> raw;

  const QuizQuestionData({required this.ratings, required this.questions, required this.raw});

  factory QuizQuestionData.fromJson(dynamic data) {
    final root = asMap(data) ?? <String, dynamic>{};
    return QuizQuestionData(
      ratings: asMapList(root['Ratings']),
      questions: asMapList(root['Questions']),
      raw: root,
    );
  }
}
