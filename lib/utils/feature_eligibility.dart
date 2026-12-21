/// Centralized student feature eligibility policy (Phase 05B.2B).
///
/// This file is intentionally pure Dart: no Flutter imports, storage, network,
/// role-flag reads or persisted state. The app currently has no verified role
/// field stored in its session, so callers use the default [FeatureRole.student].
/// The role parameter exists so the policy can be tested and reused without
/// fabricating a user role or adding eligibility network calls.
library;

/// The caller role used for visibility decisions.
enum FeatureRole { student, employee, odl }

/// Evidence-based classification for a feature/workflow.
enum FeatureClassification {
  coreStudent,
  conditionalStudent,
  shared,
  facultyEmployee,
  otherRole,
  unverified,
  applicationLocal,
}

/// Individual sections of the Feedback hub, classified separately because the
/// hub is student-visible while one workflow inside it (ODL categories) is for
/// a different audience.
enum FeedbackTab { student, gl, sdc, td, lt, reference, odl }

/// One eligibility decision for an alias/title.
class FeatureEligibility {
  final FeatureClassification classification;
  final Set<FeatureRole> allowedRoles;
  final String evidence;

  const FeatureEligibility({
    required this.classification,
    required this.allowedRoles,
    required this.evidence,
  });

  bool allows(FeatureRole role) => allowedRoles.contains(role);
}

/// Normalized title/route lookup and filtering helpers.
class StudentFeatureEligibility {
  StudentFeatureEligibility._();

  static const Set<FeatureRole> _studentOnly = {FeatureRole.student};
  static const Set<FeatureRole> _employeeOnly = {FeatureRole.employee};
  static const Set<FeatureRole> _odlOnly = {FeatureRole.odl};
  static const Set<FeatureRole> _allRoles = {
    FeatureRole.student,
    FeatureRole.employee,
    FeatureRole.odl,
  };

  static const FeatureEligibility _coreStudent = FeatureEligibility(
    classification: FeatureClassification.coreStudent,
    allowedRoles: _studentOnly,
    evidence: 'Official student dashboard/tabs expose this workflow to regular '
        'students; keep it visible in student navigation.',
  );
  static const FeatureEligibility _conditionalStudent = FeatureEligibility(
    classification: FeatureClassification.conditionalStudent,
    allowedRoles: _studentOnly,
    evidence: 'Student-facing workflow that applies only to some programmes, '
        'courses, hostellers or cohorts; keep it visible with its own empty '
        'state, without fabricating eligibility data.',
  );
  static const FeatureEligibility _shared = FeatureEligibility(
    classification: FeatureClassification.shared,
    allowedRoles: _allRoles,
    evidence: 'Evidence shows a shared workflow with no student-excluding role '
        'restriction; keep it visible.',
  );
  static const FeatureEligibility _facultyEmployee = FeatureEligibility(
    classification: FeatureClassification.facultyEmployee,
    allowedRoles: _employeeOnly,
    evidence:
        'Official bundle evidence shows a staff/faculty workflow; hide it '
        'from student navigation while preserving its implementation.',
  );
  static const FeatureEligibility _otherRole = FeatureEligibility(
    classification: FeatureClassification.otherRole,
    allowedRoles: _odlOnly,
    evidence: 'Official bundle evidence routes this workflow to a different '
        'audience (ODL/eStudent or another role); hide it from regular '
        'students while preserving its implementation.',
  );
  static const FeatureEligibility _unverified = FeatureEligibility(
    classification: FeatureClassification.unverified,
    allowedRoles: _allRoles,
    evidence:
        'Role gating cannot be confirmed from current static evidence; keep '
        'the existing feature visible rather than destructively hiding it.',
  );
  static const FeatureEligibility _applicationLocal = FeatureEligibility(
    classification: FeatureClassification.applicationLocal,
    allowedRoles: _allRoles,
    evidence: 'Local app behaviour with no university role restriction.',
  );

  static final Map<String, FeatureEligibility> _index = _buildIndex();

  static String normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static Map<String, FeatureEligibility> _buildIndex() {
    final map = <String, FeatureEligibility>{};
    void add(FeatureEligibility entry, List<String> aliases) {
      for (final alias in aliases) {
        final key = normalize(alias);
        if (key.isEmpty) continue;
        final previous = map[key];
        if (previous != null && !identical(previous, entry)) {
          throw StateError('Conflicting eligibility alias: $alias');
        }
        map[key] = entry;
      }
    }

    add(_coreStudent, [
      'Announcements',
      'Announcement',
      'Messages',
      'Message',
      'Attendance',
      'Time table',
      'Timetable',
      'Result',
      'Results',
      'View Marks',
      'Student Result',
      'Report Card',
      'Admit Card',
      'Exam Attendance',
      'Events',
      'Fee Statement',
      'Fee Status',
      'Assignment (CA)',
      'student-assignment-marks',
      'Make Up Adjustment',
      'Makeup Adjustment',
      'makeup-adjustment',
      'Makeup',
      'Fees',
      'Fee Balance',
      'Fee Receipt',
      'Fee Receipts',
      'Feedback',
      'Student Feedback',
      // Official student dashboard/tabs and mandatory feedback prompt.
      'student-feedback',
      'student-attendance',
      'student-result',
      'student-timetable',
      'fee-statement',
    ]);

    add(_conditionalStudent, [
      'Seating Plan',
      'Sitting Plan',
      'SeatingPlan',
      'SittingPlan',
      'Quick Quiz',
      'Quiz',
      'Quiz Subject List',
      'Fee Extension',
      'Fee Extention',
      'FeeExt',
      'Fee Undertaking',
      'Undertaking',
      'Library',
      'Library Record',
      'Hostel & Leave',
      'Hostel',
      'Hostel Leave',
      'Leave',
      'Hostel Leave Apply',
      'Placement',
      'Placement Drive',
      'Transport',
      'Doctor Appointment',
      'Uni Hospital',
      'Doctors',
      'Visitor Gate Pass',
      'Visitor Pass',
      'No Dues',
      'Certificates',
      'Certificate Request',
      'Mess & Laundry',
      'Mess',
      'Laundry',
      'Mess Laundry',
      'Mess and Laundry',
      'RMS',
      'Log RMS Request',
      'RMS Request Status',
      'RMS Log',
      'RMS Maintenance',
      'Native RMS',
      'RMSMaintainence',
      'Teacher on Leave',
      'Minor Polling',
      'Open Minor',
      'Student Open Minor Polling Policy',
      'Elective Polling',
      'EduRev',
      'Student EduRevolution',
      'EduRevolution',
      'Student EduRev 2',
      'Student EduRev 3',
      'studentedrev2',
      'studentedrev3',
      'Gamification',
      'Game Dashboard',
      'Game Coins Ledger',
      'Game Leadboard',
      'Game Parameters',
      'Game Points Detail',
      'Student Thrive Dashboard',
      'Student Thrive',
      'TenToThrive',
      'Thrive',
      'Thrive Dashboard',
      'Sample Papers',
      'Sample Paper',
      'E-Content',
      'E-Books',
      'BackToBasics',
      'Student BackToBasics',
      'BackToBasics Test',
      'BackToBasics Topics',
      'BackToBasics Dashboard',
      'BackToBasics Topic Test',
      'Back to Basics',
      'LT Feedback',
      'Student Query Feedback',
      'Skill Feedback',
      'Inspection Feedback',
      'doctor-appointment',
      'book-appointment',
      'Holidays',
      'Holiday List',
      'holiday-list',
      'Holidays List',
      'Native RMS 1',
      'Native RMS 2',
      'Native RMS 3',
      'nativerrms',
    ]);

    add(_shared, [
      'Help Desk',
      'help-desk',
    ]);

    add(_facultyEmployee, [
      'Attendance Rectification',
      'AttendanceRectification',
      'Rectification',
      'Previous Attendance Rectification',
      'attendance-rectification',
      'previous-attendance-rectification',
      'Exam Tasks',
      'Examination Tasks',
      'Examination Task',
      'Exam Task',
      'GetExminationTasks',
      'GetExminationData',
      'examination-tasks',
      'examination-data',
      'Phone Directory',
      'Directory',
      'Contact Directory',
      'Call Directory',
      'call-directory',
    ]);

    add(_otherRole, [
      'Continue Fee',
      'Continue Fees',
      'DEApp',
      'ODL Fee Payment',
      'Fee Payment',
      'Student Fee Payment',
      'odl-feepayment',
      'student-fee-payment',
      'GetDEContinueFee',
      'ODL Feedback',
      'odl-feedback',
      'odl-tabs',
      'odl-mycourses',
      'odl-rms',
      'odl-viewgrads',
      'odl-viewmarks',
    ]);

    add(_unverified, [
      'Inventory',
      'Inventory Report',
      'inventory-report',
      'GetInventoryReport',
      'Appointments',
      'Schedule Appointment',
      'Online Appointment',
      'Online Appointment Schedule',
      'OMS Appointment',
      'OMS Appointments',
      'Appointment',
      'oms-appointment',
      'online-appointment-schedule',
    ]);

    add(_applicationLocal, [
      'Quick Access',
      'Settings',
    ]);

    return Map<String, FeatureEligibility>.unmodifiable(map);
  }

  /// Returns the evidence-based eligibility for [titleOrAlias].
  ///
  /// Unknown titles are kept visible and reported as [unverified] so adding a
  /// new server menu never silently removes functionality.
  static FeatureEligibility eligibilityOf(String titleOrAlias) {
    final key = normalize(titleOrAlias);
    return _index[key] ?? _unverified;
  }

  /// Whether [titleOrAlias] may be shown/opened for [role].
  static bool isVisible(
    String titleOrAlias, {
    FeatureRole role = FeatureRole.student,
  }) =>
      eligibilityOf(titleOrAlias).allows(role);

  static bool isVisibleForStudent(String titleOrAlias) =>
      isVisible(titleOrAlias, role: FeatureRole.student);

  static FeatureEligibility feedbackTabEligibility(FeedbackTab tab) {
    switch (tab) {
      case FeedbackTab.student:
        return const FeatureEligibility(
          classification: FeatureClassification.coreStudent,
          allowedRoles: _studentOnly,
          evidence: 'Official student dashboard opens student-feedback and the '
              'mandatory feedback prompt links here.',
        );
      case FeedbackTab.gl:
      case FeedbackTab.sdc:
      case FeedbackTab.td:
      case FeedbackTab.lt:
      case FeedbackTab.reference:
        return const FeatureEligibility(
          classification: FeatureClassification.conditionalStudent,
          allowedRoles: _studentOnly,
          evidence: 'Student-facing feedback workflow tied to courses, guest '
              'lectures or reference numbers; visible with empty state when '
              'no records apply.',
        );
      case FeedbackTab.odl:
        return const FeatureEligibility(
          classification: FeatureClassification.otherRole,
          allowedRoles: _odlOnly,
          evidence:
              'Official odl-feedback route and ODL feedback category calls '
              'belong to the ODL/eStudent client; hidden from regular student '
              'feedback while preserved for its audience.',
        );
    }
  }

  static bool isFeedbackTabVisible(
    FeedbackTab tab, {
    FeatureRole role = FeatureRole.student,
  }) =>
      feedbackTabEligibility(tab).allows(role);

  /// Non-destructive Quick Access title sanitizer.
  ///
  /// Drops hidden/empty/non-string entries, removes duplicates while keeping
  /// first-seen order, and caps the selection at [maxItems] (default 8). It
  /// never mutates or persists the input and never throws on malformed prefs.
  static List<String> sanitizeQuickAccessTitles(
    Iterable<Object?> raw, {
    FeatureRole role = FeatureRole.student,
    int maxItems = 8,
  }) {
    final out = <String>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! String) continue;
      final title = item.trim();
      if (title.isEmpty) continue;
      if (!isVisible(title, role: role)) continue;
      final key = normalize(title);
      if (key.isEmpty || !seen.add(key)) continue;
      out.add(title);
      if (out.length >= maxItems) break;
    }
    return out;
  }
}
