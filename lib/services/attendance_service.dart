import '../models/attendance_models.dart';
import 'auth_service.dart';
import 'student_service.dart';

/// Attendance facade over [StudentService] (which goes through [ApiClient]).
///
/// Kept as its own class because screens/tests already construct
/// `AttendanceService(AuthService())`.
class AttendanceService {
  AttendanceService([AuthService? _authService]);

  final StudentService _student = StudentService();

  /// `GET /StudentAttendanceForServiceNew/{userId}/{token}/{deviceId}`
  Future<List<AttendanceCourse>> fetchAttendanceCourses({
    bool forceRefresh = false,
  }) =>
      _student.fetchAttendanceCourses(forceRefresh: forceRefresh);

  /// Legacy raw-list shape kept for callers that still expect maps.
  Future<List<Map<String, dynamic>>> fetchAttendance() async {
    final courses = await _student.fetchAttendanceCourses();
    return courses.map((c) => c.raw).toList();
  }

  /// `GET /StudentAttendanceDetailForService/{userId}/{token}/{deviceId}/{courseCode}`
  Future<List<AttendanceDetailEntry>> fetchAttendanceDetail(
    String courseCode, {
    bool forceRefresh = false,
  }) =>
      _student.fetchAttendanceDetail(courseCode, forceRefresh: forceRefresh);

  /// `GET /CheckLeaveAuthorityExists/{token}/{deviceId}/{userId}`
  Future<bool> checkRectificationAuthority() =>
      _student.checkAttendanceRectificationAuthority();

  /// `GET /GetAttendanceRectificationReasons/{token}/{deviceId}/{userId}`
  Future<List<RectificationReason>> fetchRectificationReasons() =>
      _student.fetchRectificationReasons();

  /// `GET /GetMyAttendanceRectificationRequest/{token}/{deviceId}/{userId}`
  Future<List<RectificationRequest>> fetchRectificationRequests() =>
      _student.fetchRectificationRequests();

  /// `POST /SaveAttendanceRectification`
  Future<int> saveRectification({
    required String rectificationDate,
    required String inTime,
    required String outTime,
    required String remarks,
    required String reasonId,
    String type = 'S',
  }) =>
      _student.saveAttendanceRectification(
        rectificationDate: rectificationDate,
        inTime: inTime,
        outTime: outTime,
        remarks: remarks,
        reasonId: reasonId,
        type: type,
      );

  /// `GET /GetCurrentDateTime`
  Future<String?> fetchServerDateTime() => _student.fetchServerDateTime();
}
