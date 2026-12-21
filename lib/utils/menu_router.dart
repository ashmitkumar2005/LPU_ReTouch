import 'package:flutter/material.dart';

import '../screens/admit_card_screen.dart';
import '../screens/announcements_screen.dart';
import '../screens/attendance_rectification_screen.dart';
import '../screens/appointments_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/back_to_basics_screen.dart';
import '../screens/certificate_screen.dart';
import '../screens/continue_fee_screen.dart';
import '../screens/coming_soon_screen.dart';
import '../screens/doctor_screen.dart';
import '../screens/directory_screen.dart';
import '../screens/edurev_screen.dart';
import '../screens/exam_tasks_screen.dart';
import '../screens/feedback_screen.dart';
import '../screens/gamification_screen.dart';
import '../screens/holidays_screen.dart';
import '../screens/events_screen.dart';
import '../screens/exam_attendance_screen.dart';
import '../screens/fee_extension_screen.dart';
import '../screens/fee_undertaking_screen.dart';
import '../screens/fees_screen.dart';
import '../screens/hostel_screen.dart';
import '../screens/inventory_screen.dart';
import '../screens/library_screen.dart';
import '../screens/mess_laundry_screen.dart';
import '../screens/no_dues_screen.dart';
import '../screens/placement_screen.dart';
import '../screens/messages_screen.dart';
import '../screens/minor_polling_screen.dart';
import '../screens/quiz_screen.dart';
import '../screens/report_card_screen.dart';
import '../screens/rms_screen.dart';
import '../screens/sample_papers_screen.dart';
import '../screens/results_screen.dart';
import '../screens/seating_plan_screen.dart';
import '../screens/teacher_on_leave_screen.dart';
import '../screens/thrive_screen.dart';
import '../screens/timetable_screen.dart';
import '../screens/transport_screen.dart';
import '../screens/visitor_pass_screen.dart';
import 'feature_eligibility.dart';

/// Maps a UMS `MenuText` to the screen that implements it.
///
/// Features that are not built yet open [ComingSoonScreen] with the same name
/// and icon so the tile never silently does nothing.
class MenuRouter {
  MenuRouter._();

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static const Map<String, IconData> featureIcons = {
    'Announcements': Icons.campaign_outlined,
    'Attendance': Icons.how_to_reg_outlined,
    'Assignment (CA)': Icons.assignment_outlined,
    'Events': Icons.celebration_outlined,
    'Fee Statement': Icons.receipt_long_outlined,
    'Messages': Icons.message_outlined,
    'Result': Icons.emoji_events_outlined,
    'Seating Plan': Icons.event_seat_outlined,
    'Time table': Icons.calendar_month_outlined,
    'Teacher on Leave': Icons.directions_run_outlined,
    'View Marks': Icons.bar_chart_outlined,
    'Inventory': Icons.inventory_2_outlined,
    'Make Up Adjustment': Icons.autorenew_outlined,
    'Log RMS Request': Icons.add_task_outlined,
    'RMS Request Status': Icons.search_outlined,
    'Placement Drive': Icons.work_outline,
    'Visitor Gate Pass': Icons.confirmation_number_outlined,
    'Doctor Appointment': Icons.local_hospital_outlined,
    // Built-in entries added by the app (not always present in UMS MenuList).
    'Report Card': Icons.description_outlined,
    'Admit Card': Icons.badge_outlined,
    'Exam Attendance': Icons.fact_check_outlined,
    'Quick Quiz': Icons.quiz_outlined,
    'Fee Extension': Icons.event_repeat_rounded,
    'Fee Undertaking': Icons.edit_note_rounded,
    'Fee Receipt': Icons.receipt_outlined,
    'Library': Icons.local_library_outlined,
    'Hostel & Leave': Icons.hotel_outlined,
    'Leave': Icons.hotel_outlined,
    'Transport': Icons.directions_bus_outlined,
    'No Dues': Icons.fact_check_outlined,
    'Certificates': Icons.workspace_premium_outlined,
    'Mess & Laundry': Icons.local_laundry_service_outlined,
    'Laundry': Icons.local_laundry_service_outlined,
    'Mess': Icons.restaurant_outlined,
    'RMS': Icons.build_circle_outlined,
    'Minor Polling': Icons.how_to_vote_outlined,
    'EduRev': Icons.school_outlined,
    'Gamification': Icons.emoji_events_outlined,
    'TenToThrive': Icons.self_improvement_outlined,
    'Feedback': Icons.rate_review_outlined,
    'Sample Papers': Icons.menu_book_outlined,
    'Continue Fee': Icons.payments_outlined,
    'BackToBasics': Icons.auto_stories_outlined,
    'Exam Tasks': Icons.assignment_turned_in_outlined,
    'Phone Directory': Icons.contact_phone_outlined,
    'Holidays': Icons.beach_access_outlined,
    'Appointments': Icons.event_available_outlined,
  };

  /// Menu entries the app adds when the UMS MenuList does not include them.
  static const List<Map<String, String>> builtInMenus = [
    {'MenuText': 'Report Card', 'RouteName': 'ReportCard'},
    {'MenuText': 'Admit Card', 'RouteName': 'AdmitCard'},
    {'MenuText': 'Exam Attendance', 'RouteName': 'ExamAttendance'},
    {'MenuText': 'Quick Quiz', 'RouteName': 'QuickQuiz'},
    {'MenuText': 'Fee Extension', 'RouteName': 'FeeExtension'},
    {'MenuText': 'Fee Undertaking', 'RouteName': 'FeeUndertaking'},
    {'MenuText': 'Library', 'RouteName': 'Library'},
    {'MenuText': 'Hostel & Leave', 'RouteName': 'Hostel'},
    {'MenuText': 'Transport', 'RouteName': 'Transport'},
    {'MenuText': 'No Dues', 'RouteName': 'NoDues'},
    {'MenuText': 'Certificates', 'RouteName': 'Certificates'},
    {'MenuText': 'Mess & Laundry', 'RouteName': 'MessLaundry'},
    {'MenuText': 'Minor Polling', 'RouteName': 'MinorPolling'},
    {'MenuText': 'EduRev', 'RouteName': 'EduRev'},
    {'MenuText': 'Gamification', 'RouteName': 'Gamification'},
    {'MenuText': 'TenToThrive', 'RouteName': 'TenToThrive'},
    {'MenuText': 'Feedback', 'RouteName': 'Feedback'},
    {'MenuText': 'Sample Papers', 'RouteName': 'SamplePapers'},
    {'MenuText': 'Continue Fee', 'RouteName': 'ContinueFee'},
    {'MenuText': 'BackToBasics', 'RouteName': 'BackToBasics'},
    {'MenuText': 'Exam Tasks', 'RouteName': 'ExamTasks'},
    {'MenuText': 'Phone Directory', 'RouteName': 'PhoneDirectory'},
    {'MenuText': 'Holidays', 'RouteName': 'Holidays'},
    {'MenuText': 'Appointments', 'RouteName': 'Appointments'},
  ];

  static IconData iconFor(String title) =>
      featureIcons[title] ?? Icons.grid_view_rounded;

  static bool _isMenuVisible(
    Map<dynamic, dynamic> menu, {
    FeatureRole role = FeatureRole.student,
  }) {
    final title = menu['MenuText']?.toString() ?? '';
    final routeName = menu['RouteName']?.toString() ?? '';
    if (title.trim().isEmpty) return false;
    if (routeName == 'OutAppBrowser') return false;
    if (!StudentFeatureEligibility.isVisible(title, role: role)) {
      return false;
    }
    if (routeName.isNotEmpty &&
        !StudentFeatureEligibility.isVisible(routeName, role: role)) {
      return false;
    }
    return true;
  }

  /// Merges the UMS `MenuList` with the built-in feature entries (deduped by
  /// normalised title) so every eligible implemented screen is discoverable in
  /// the dashboard, search overlay and Quick Access settings. Hidden
  /// employee/other-role workflows are filtered from both sources.
  static List<Map<String, dynamic>> catalog(
    List<dynamic> umsMenus, {
    FeatureRole role = FeatureRole.student,
  }) {
    final out = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final m in umsMenus) {
      if (m is! Map) continue;
      final title = m['MenuText']?.toString();
      if (title == null || title.isEmpty) continue;
      if (m['RouteName'] == 'OutAppBrowser') continue;
      if (!_isMenuVisible(m, role: role)) continue;
      final key = _norm(title);
      if (seen.add(key)) out.add(Map<String, dynamic>.from(m));
    }
    for (final b in builtInMenus) {
      if (!_isMenuVisible(b, role: role)) continue;
      final key = _norm(b['MenuText']!);
      if (seen.add(key)) out.add(Map<String, dynamic>.from(b));
    }
    return out;
  }

  /// Filters an already-built menu list without adding built-ins or mutating
  /// the input. Used by the search overlay so hidden workflows cannot appear
  /// even if a caller passes an unfiltered list.
  static List<dynamic> visibleMenus(
    List<dynamic> menus, {
    FeatureRole role = FeatureRole.student,
  }) =>
      menus.where((m) => m is Map && _isMenuVisible(m, role: role)).toList();

  static const int _maxQuickAccessItems = 8;

  /// Quick Access item selection used by the dashboard.
  ///
  /// Uses a loop instead of `firstWhere(orElse: () => null)`: the list returned
  /// by [catalog] is a typed `List<Map<String, dynamic>>` at runtime, and
  /// `firstWhere` on that type throws when `orElse` returns null.
  static List<dynamic> filterQuickAccess(
    List<dynamic> menus,
    List<String> selected, {
    FeatureRole role = FeatureRole.student,
  }) {
    final visible = <Map<dynamic, dynamic>>[
      for (final item in menus)
        if (item is Map &&
            _isMenuVisible(item, role: role) &&
            StudentFeatureEligibility.isVisible(
              item['MenuText']?.toString() ?? '',
              role: role,
            ))
          item,
    ];
    if (selected.isEmpty) {
      return visible
          .where((item) =>
              item['MenuText'] != 'Announcements' &&
              item['MenuText'] != 'Messages')
          .take(6)
          .toList();
    }
    final out = <dynamic>[];
    final seen = <String>{};
    for (final title in selected) {
      if (!StudentFeatureEligibility.isVisible(title, role: role)) continue;
      final key = StudentFeatureEligibility.normalize(title);
      if (key.isEmpty || !seen.add(key)) continue;
      for (final m in visible) {
        final menuTitle = m['MenuText']?.toString() ?? '';
        if (menuTitle == title || _norm(menuTitle) == key) {
          out.add(m);
          break;
        }
      }
      if (out.length >= _maxQuickAccessItems) break;
    }
    return out;
  }

  /// Returns the destination widget for [title], or null if not implemented
  /// or not eligible for [role]. Hidden workflows remain in the codebase but
  /// cannot be opened by a student through direct/stale shortcuts.
  static Widget? screenFor(
    String title, {
    FeatureRole role = FeatureRole.student,
  }) {
    if (!StudentFeatureEligibility.isVisible(title, role: role)) return null;
    switch (_norm(title)) {
      case 'announcements':
      case 'announcement':
        return const AnnouncementsScreen();
      case 'messages':
      case 'message':
        return const MessagesScreen();
      case 'attendance':
        return const AttendanceScreen();
      case 'attendancerectification':
      case 'rectification':
        return const AttendanceRectificationScreen();
      case 'timetable':
      case 'makeupadjustment':
      case 'makeup':
        return const TimetableScreen();
      case 'result':
      case 'results':
      case 'viewmarks':
      case 'studentresult':
        return const ResultsScreen();
      case 'reportcard':
        return const ReportCardScreen();
      case 'seatingplan':
      case 'sittingplan':
        return const SeatingPlanScreen();
      case 'admitcard':
        return const AdmitCardScreen();
      case 'examattendance':
        return const ExamAttendanceScreen();
      case 'quickquiz':
      case 'quiz':
      case 'quizsubjectlist':
        return const QuizScreen();
      case 'events':
        return const EventsScreen();
      case 'feestatement':
      case 'feestatus':
      case 'fees':
      case 'feebalance':
        return const FeesScreen();
      case 'feereceipt':
      case 'feereceipts':
        return const FeesScreen(initialTab: 3);
      case 'feeextension':
      case 'feeextention':
      case 'feeext':
        return const FeeExtensionScreen();
      case 'feeundertaking':
      case 'undertaking':
        return const FeeUndertakingScreen();
      case 'library':
      case 'libraryrecord':
        return const LibraryScreen();
      case 'hostel':
      case 'hostelleave':
      case 'leave':
      case 'hostelleaveapply':
        return const HostelScreen();
      case 'placement':
      case 'placementdrive':
        return const PlacementScreen();
      case 'transport':
        return const TransportScreen();
      case 'doctorappointment':
      case 'unihospital':
      case 'doctors':
        return const DoctorScreen();
      case 'visitorgatepass':
      case 'visitorpass':
        return const VisitorPassScreen();
      case 'nodues':
        return const NoDuesScreen();
      case 'inventory':
        return const InventoryScreen();
      case 'certificates':
      case 'certificaterequest':
        return const CertificateScreen();
      case 'mess':
      case 'laundry':
      case 'messlaundry':
      case 'messandlaundry':
        return const MessLaundryScreen();
      case 'rms':
      case 'logrmsrequest':
      case 'rmsrequeststatus':
      case 'rmslog':
      case 'rmsmaintainence':
      case 'nativerrms':
      case 'nativerms':
      case 'nativerms1':
      case 'nativerms2':
      case 'nativerms3':
      case 'rmsmaintenance':
        return const RmsScreen();
      case 'teacheronleave':
        return const TeacherOnLeaveScreen();
      case 'minorpolling':
      case 'openminor':
      case 'studentopenminorpollingpolicy':
      case 'electivepolling':
        return const MinorPollingScreen();
      case 'edurev':
      case 'studentedurevolution':
      case 'edurevolution':
      case 'studentedrev2':
      case 'studentedrev3':
        return const EduRevScreen();
      case 'gamification':
      case 'gamedashboard':
      case 'gamecoinsledger':
      case 'gameleadboard':
      case 'gameparameters':
      case 'gamepointsdetail':
      case 'studentthrivedashboard':
      case 'studentthrive':
        return const GamificationScreen();
      case 'tentothrive':
      case 'thrive':
      case 'thrivedashboard':
        return const ThriveScreen();
      case 'feedback':
      case 'studentfeedback':
      case 'odlfeedback':
      case 'ltfeedback':
      case 'studentqueryfeedback':
      case 'skillfeedback':
      case 'inspectionfeedback':
        return const FeedbackScreen();
      case 'samplepaper':
      case 'samplepapers':
      case 'econtent':
      case 'ebooks':
        return const SamplePapersScreen();
      case 'continuefee':
      case 'deapp':
      case 'feepayment':
      case 'studentfeepayment':
      case 'odlfeepayment':
        return const ContinueFeeScreen();
      case 'backtobasics':
      case 'studentbacktobasics':
      case 'backtobasicstest':
      case 'backtobasicstopics':
      case 'backtobasicsdashboard':
      case 'backtobasicstopictest':
        return const BackToBasicsScreen();
      case 'examtasks':
      case 'examinationtasks':
      case 'examinationtask':
      case 'examtask':
      case 'getexminationtasks':
        return const ExamTasksScreen();
      case 'phonedirectory':
      case 'directory':
      case 'contactdirectory':
        return const DirectoryScreen();
      case 'holidays':
      case 'holidaylist':
      case 'holidayslist':
        return const HolidaysScreen();
      case 'appointments':
      case 'scheduleappointment':
      case 'onlineappointment':
      case 'onlineappointmentschedule':
      case 'omsappointment':
      case 'omsappointments':
      case 'appointment':
        return const AppointmentsScreen();
      default:
        return null;
    }
  }

  /// Opens the destination for a UMS menu entry.
  ///
  /// Hidden workflows intentionally no-op for the current role (including
  /// stale saved shortcuts); they are not replaced with a ComingSoon screen.
  static Future<void> open(
    BuildContext context,
    String title, {
    FeatureRole role = FeatureRole.student,
  }) async {
    if (!StudentFeatureEligibility.isVisible(title, role: role)) return;
    final page = screenFor(title, role: role) ??
        ComingSoonScreen(featureName: title, icon: iconFor(title));
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }
}
