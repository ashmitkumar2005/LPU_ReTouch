import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_touch/screens/appointments_screen.dart';
import 'package:lpu_touch/screens/attendance_rectification_screen.dart';
import 'package:lpu_touch/screens/attendance_screen.dart';
import 'package:lpu_touch/screens/continue_fee_screen.dart';
import 'package:lpu_touch/screens/directory_screen.dart';
import 'package:lpu_touch/screens/edurev_screen.dart';
import 'package:lpu_touch/screens/exam_tasks_screen.dart';
import 'package:lpu_touch/screens/feedback_screen.dart';
import 'package:lpu_touch/screens/inventory_screen.dart';
import 'package:lpu_touch/screens/library_screen.dart';
import 'package:lpu_touch/screens/seating_plan_screen.dart';
import 'package:lpu_touch/services/quick_access_service.dart';
import 'package:lpu_touch/utils/feature_eligibility.dart';
import 'package:lpu_touch/utils/menu_router.dart';

const String _quickAccessKey = 'custom_quick_access_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Feature eligibility policy (01–09)', () {
    test('01 core student features are classified and visible to students', () {
      const titles = [
        'Announcements',
        'Messages',
        'Attendance',
        'Time table',
        'Result',
        'View Marks',
        'Report Card',
        'Admit Card',
        'Exam Attendance',
        'Events',
        'Fee Statement',
        'Fees',
        'Fee Receipt',
        'Feedback',
        'Assignment (CA)',
        'Make Up Adjustment',
        'student-attendance',
        'student-result',
        'student-timetable',
        'fee-statement',
        'student-feedback',
      ];
      for (final title in titles) {
        expect(
          StudentFeatureEligibility.eligibilityOf(title).classification,
          FeatureClassification.coreStudent,
          reason: title,
        );
        expect(StudentFeatureEligibility.isVisibleForStudent(title), isTrue,
            reason: title);
      }
    });

    test(
        '02 conditional student features remain visible without eligibility calls',
        () {
      const titles = [
        'Seating Plan',
        'Sitting Plan',
        'Quick Quiz',
        'Fee Extension',
        'Fee Undertaking',
        'Library',
        'Hostel & Leave',
        'Placement',
        'Transport',
        'Doctor Appointment',
        'Visitor Gate Pass',
        'No Dues',
        'Certificates',
        'Mess & Laundry',
        'RMS',
        'Log RMS Request',
        'RMS Request Status',
        'Teacher on Leave',
        'Minor Polling',
        'EduRev',
        'Student EduRevolution',
        'Gamification',
        'TenToThrive',
        'Sample Papers',
        'E-Content',
        'E-Books',
        'BackToBasics',
        'Holidays',
        'LT Feedback',
        'Student Query Feedback',
        'Skill Feedback',
        'Inspection Feedback',
        'doctor-appointment',
        'book-appointment',
      ];
      for (final title in titles) {
        expect(
          StudentFeatureEligibility.eligibilityOf(title).classification,
          FeatureClassification.conditionalStudent,
          reason: title,
        );
        expect(StudentFeatureEligibility.isVisibleForStudent(title), isTrue,
            reason: title);
      }
    });

    test('03 shared and application-local entries are visible to every role',
        () {
      for (final title in ['Help Desk', 'help-desk']) {
        final e = StudentFeatureEligibility.eligibilityOf(title);
        expect(e.classification, FeatureClassification.shared);
        for (final role in FeatureRole.values) {
          expect(
              StudentFeatureEligibility.isVisible(title, role: role), isTrue);
        }
      }
      for (final title in ['Quick Access', 'Settings']) {
        final e = StudentFeatureEligibility.eligibilityOf(title);
        expect(e.classification, FeatureClassification.applicationLocal);
        for (final role in FeatureRole.values) {
          expect(
              StudentFeatureEligibility.isVisible(title, role: role), isTrue);
        }
      }
    });

    test('04 confirmed faculty/employee workflows are hidden from students',
        () {
      const titles = [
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
        'examination-tasks',
        'Phone Directory',
        'Directory',
        'Contact Directory',
        'Call Directory',
        'call-directory',
      ];
      for (final title in titles) {
        final e = StudentFeatureEligibility.eligibilityOf(title);
        expect(e.classification, FeatureClassification.facultyEmployee,
            reason: title);
        expect(StudentFeatureEligibility.isVisibleForStudent(title), isFalse,
            reason: title);
        expect(
          StudentFeatureEligibility.isVisible(title,
              role: FeatureRole.employee),
          isTrue,
          reason: title,
        );
        expect(
          StudentFeatureEligibility.isVisible(title, role: FeatureRole.odl),
          isFalse,
          reason: title,
        );
      }
    });

    test('05 ODL/other-role workflows are hidden from regular students', () {
      const titles = [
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
      ];
      for (final title in titles) {
        final e = StudentFeatureEligibility.eligibilityOf(title);
        expect(e.classification, FeatureClassification.otherRole,
            reason: title);
        expect(StudentFeatureEligibility.isVisibleForStudent(title), isFalse,
            reason: title);
        expect(
          StudentFeatureEligibility.isVisible(title, role: FeatureRole.odl),
          isTrue,
          reason: title,
        );
        expect(
          StudentFeatureEligibility.isVisible(title,
              role: FeatureRole.employee),
          isFalse,
          reason: title,
        );
      }
    });

    test('06 unverified inventory/appointment workflows stay visible', () {
      const titles = [
        'Inventory',
        'Inventory Report',
        'inventory-report',
        'Appointments',
        'Schedule Appointment',
        'Online Appointment',
        'Online Appointment Schedule',
        'OMS Appointment',
        'OMS Appointments',
        'Appointment',
        'oms-appointment',
        'online-appointment-schedule',
      ];
      for (final title in titles) {
        final e = StudentFeatureEligibility.eligibilityOf(title);
        expect(e.classification, FeatureClassification.unverified,
            reason: title);
        for (final role in FeatureRole.values) {
          expect(StudentFeatureEligibility.isVisible(title, role: role), isTrue,
              reason: '$title/$role');
        }
      }
    });

    test('07 feedback tabs separate core student and ODL-only categories', () {
      for (final tab in [
        FeedbackTab.student,
        FeedbackTab.gl,
        FeedbackTab.sdc,
        FeedbackTab.td,
        FeedbackTab.lt,
        FeedbackTab.reference,
      ]) {
        expect(StudentFeatureEligibility.isFeedbackTabVisible(tab), isTrue,
            reason: tab.name);
      }
      expect(
        StudentFeatureEligibility.feedbackTabEligibility(FeedbackTab.student)
            .classification,
        FeatureClassification.coreStudent,
      );
      for (final tab in [
        FeedbackTab.gl,
        FeedbackTab.sdc,
        FeedbackTab.td,
        FeedbackTab.lt,
        FeedbackTab.reference,
      ]) {
        expect(
          StudentFeatureEligibility.feedbackTabEligibility(tab).classification,
          FeatureClassification.conditionalStudent,
          reason: tab.name,
        );
      }
      expect(StudentFeatureEligibility.isFeedbackTabVisible(FeedbackTab.odl),
          isFalse);
      expect(
        StudentFeatureEligibility.isFeedbackTabVisible(FeedbackTab.odl,
            role: FeatureRole.odl),
        isTrue,
      );
      expect(
        StudentFeatureEligibility.feedbackTabEligibility(FeedbackTab.odl)
            .classification,
        FeatureClassification.otherRole,
      );
    });

    test(
        '08 normalized aliases resolve identically and unknown titles default unverified',
        () {
      expect(
        StudentFeatureEligibility.normalize('  Attendance-Rectification!! '),
        'attendancerectification',
      );
      for (final variant in [
        'Attendance Rectification',
        'attendance-rectification',
        'AttendanceRectification',
        'attendance rectification',
      ]) {
        expect(
          StudentFeatureEligibility.eligibilityOf(variant).classification,
          FeatureClassification.facultyEmployee,
        );
      }
      expect(StudentFeatureEligibility.isVisible('Time  Table'), isTrue);
      expect(StudentFeatureEligibility.isVisible('Time-table'), isTrue);
      expect(
          StudentFeatureEligibility.isVisible('Student Fee Payment'), isFalse);
      expect(
          StudentFeatureEligibility.isVisible('student-fee-payment'), isFalse);
      final unknown =
          StudentFeatureEligibility.eligibilityOf('Some Future Feature');
      expect(unknown.classification, FeatureClassification.unverified);
      expect(
          StudentFeatureEligibility.isVisible('Some Future Feature'), isTrue);
      expect(
          StudentFeatureEligibility.isVisible('Another-Feature',
              role: FeatureRole.odl),
          isTrue);
      expect(
          StudentFeatureEligibility.sanitizeQuickAccessTitles(const [
            ' Attendance ',
            'Attendance',
            'Exam Tasks',
            'Appointments',
            '',
            7,
            null,
          ]),
          ['Attendance', 'Appointments']);
      expect(
        StudentFeatureEligibility.sanitizeQuickAccessTitles(
          ['Exam Tasks', 'Continue Fee', 'Attendance'],
          role: FeatureRole.employee,
        ),
        ['Exam Tasks'],
      );
    });

    test('09 role defaults are student and roles are explicit parameters', () {
      expect(StudentFeatureEligibility.isVisible('Attendance'), isTrue);
      expect(
        StudentFeatureEligibility.isVisibleForStudent('Attendance'),
        StudentFeatureEligibility.isVisible('Attendance',
            role: FeatureRole.student),
      );
      expect(
        StudentFeatureEligibility.isVisible('Attendance',
            role: FeatureRole.employee),
        isFalse,
      );
      expect(
        StudentFeatureEligibility.isVisible('Attendance',
            role: FeatureRole.odl),
        isFalse,
      );
      expect(MenuRouter.screenFor('Attendance'), isA<AttendanceScreen>());
      expect(
        MenuRouter.screenFor('Attendance', role: FeatureRole.employee),
        isNull,
      );
    });
  });

  group('MenuRouter visibility and routing (10–22)', () {
    test(
        '10 catalog filters hidden UMS and built-in workflows without mutation',
        () {
      final source = <dynamic>[
        {'MenuText': 'Announcements', 'RouteName': 'Announcement'},
        {'MenuText': 'Continue Fee', 'RouteName': 'ContinueFee'},
        {'MenuText': 'Appointments', 'RouteName': 'oms-appointment'},
        {'MenuText': 'Attendance', 'RouteName': 'attendance'},
        {'MenuText': 'Attendance', 'RouteName': 'duplicate'},
        {'MenuText': 'Inventory', 'RouteName': 'inventory-report'},
        {'MenuText': 'Exam Tasks', 'RouteName': 'examination-tasks'},
        {'MenuText': 'Phone Directory', 'RouteName': 'call-directory'},
        {'MenuText': 'Hidden route', 'RouteName': 'attendance-rectification'},
        {'MenuText': 'External', 'RouteName': 'OutAppBrowser'},
        {'MenuText': '', 'RouteName': 'Empty'},
        'not-a-map',
      ];
      final snapshot = source.map((e) => e is Map ? Map.of(e) : e).toList();
      final result = MenuRouter.catalog(source);
      final titles = result.map((m) => m['MenuText'].toString()).toList();

      expect(titles.take(4).toList(), [
        'Announcements',
        'Appointments',
        'Attendance',
        'Inventory',
      ]);
      expect(titles, isNot(contains('Continue Fee')));
      expect(titles, isNot(contains('Exam Tasks')));
      expect(titles, isNot(contains('Phone Directory')));
      expect(titles, isNot(contains('Hidden route')));
      expect(titles, isNot(contains('External')));
      expect(titles, isNot(contains('')));
      expect(source, snapshot);

      final normalized =
          titles.map(StudentFeatureEligibility.normalize).toList();
      expect(normalized.toSet().length, normalized.length);
    });

    test(
        '11 catalog applies the requested role consistently to UMS and built-ins',
        () {
      final source = <dynamic>[
        {'MenuText': 'Exam Tasks', 'RouteName': 'examination-tasks'},
        {'MenuText': 'Continue Fee', 'RouteName': 'ContinueFee'},
        {'MenuText': 'Attendance', 'RouteName': 'attendance'},
        {'MenuText': 'Appointments', 'RouteName': 'oms-appointment'},
      ];
      final employee = MenuRouter.catalog(source, role: FeatureRole.employee)
          .map((m) => m['MenuText'].toString())
          .toList();
      expect(employee, contains('Exam Tasks'));
      expect(employee, contains('Phone Directory'));
      expect(employee, contains('Appointments'));
      expect(employee, isNot(contains('Attendance')));
      expect(employee, isNot(contains('Continue Fee')));
      expect(employee, isNot(contains('Feedback')));

      final odl = MenuRouter.catalog(source, role: FeatureRole.odl)
          .map((m) => m['MenuText'].toString())
          .toList();
      expect(odl, contains('Continue Fee'));
      expect(odl, isNot(contains('Exam Tasks')));
      expect(odl, isNot(contains('Attendance')));
    });

    test('12 visibleMenus filters an existing list without adding or mutating',
        () {
      final source = <dynamic>[
        {'MenuText': 'Exam Tasks', 'RouteName': 'examination-tasks'},
        {'MenuText': 'Attendance', 'RouteName': 'attendance'},
        {'MenuText': 'Appointments', 'RouteName': 'oms-appointment'},
        {'MenuText': 'External', 'RouteName': 'OutAppBrowser'},
        {'MenuText': '', 'RouteName': 'Empty'},
        'not-a-map',
      ];
      final before = List<dynamic>.from(source);
      final visible =
          MenuRouter.visibleMenus(source).map((m) => m['MenuText']).toList();
      expect(visible, ['Attendance', 'Appointments']);
      expect(source, before);
      final employee =
          MenuRouter.visibleMenus(source, role: FeatureRole.employee)
              .map((m) => m['MenuText'])
              .toList();
      expect(employee, ['Exam Tasks', 'Appointments']);
      expect(
        MenuRouter.visibleMenus(source).map((m) => m['MenuText']).toList(),
        isNot(contains('Report Card')),
      );
    });

    test('13 screenFor blocks hidden student aliases and stale routes', () {
      const hidden = [
        'Attendance Rectification',
        'attendance-rectification',
        'Rectification',
        'Previous Attendance Rectification',
        'Exam Tasks',
        'examination-tasks',
        'GetExminationTasks',
        'Phone Directory',
        'call-directory',
        'Continue Fee',
        'ContinueFee',
        'ODL Fee Payment',
        'odl-feepayment',
        'GetDEContinueFee',
        'Student Fee Payment',
        'student-fee-payment',
        'ODL Feedback',
        'odl-feedback',
        'odl-tabs',
      ];
      for (final title in hidden) {
        expect(MenuRouter.screenFor(title), isNull, reason: title);
      }
    });

    test('14 preserved staff/ODL screens resolve only for their roles', () {
      expect(
        MenuRouter.screenFor('Attendance Rectification',
            role: FeatureRole.employee),
        isA<AttendanceRectificationScreen>(),
      );
      expect(
        MenuRouter.screenFor('Exam Tasks', role: FeatureRole.employee),
        isA<ExamTasksScreen>(),
      );
      expect(
        MenuRouter.screenFor('Phone Directory', role: FeatureRole.employee),
        isA<DirectoryScreen>(),
      );
      expect(
        MenuRouter.screenFor('Continue Fee', role: FeatureRole.odl),
        isA<ContinueFeeScreen>(),
      );
      expect(
        MenuRouter.screenFor('ODL Feedback', role: FeatureRole.odl),
        isA<FeedbackScreen>(),
      );
      expect(
        MenuRouter.screenFor('Attendance', role: FeatureRole.employee),
        isNull,
      );
    });

    test(
        '15 visible implemented and unverified routes resolve; unknown returns null',
        () {
      expect(MenuRouter.screenFor('Attendance'), isA<AttendanceScreen>());
      expect(MenuRouter.screenFor('Library'), isA<LibraryScreen>());
      expect(MenuRouter.screenFor('Appointments'), isA<AppointmentsScreen>());
      expect(MenuRouter.screenFor('Inventory'), isA<InventoryScreen>());
      expect(MenuRouter.screenFor('Something Unknown'), isNull);
      expect(MenuRouter.screenFor(''), isNull);
    });

    test('16 conflicting normalized aliases route to one correct screen', () {
      expect(MenuRouter.screenFor('Seating Plan'), isA<SeatingPlanScreen>());
      expect(MenuRouter.screenFor('sittingplan'), isA<SeatingPlanScreen>());
      expect(MenuRouter.screenFor('Sitting-Plan'), isA<SeatingPlanScreen>());
      expect(MenuRouter.screenFor('sitting plan'), isA<SeatingPlanScreen>());
      expect(MenuRouter.screenFor('Exam Tasks'), isNull);
      expect(
          MenuRouter.screenFor('Student EduRevolution'), isA<EduRevScreen>());
      expect(
          MenuRouter.screenFor('Student EduRevolution'), isA<EduRevScreen>());
      expect(MenuRouter.screenFor('studentedrev2'), isA<EduRevScreen>());
      expect(MenuRouter.screenFor('studentedrev3'), isA<EduRevScreen>());
    });

    test(
        '17 filterQuickAccess filters hidden/stale titles, preserves order and caps at 8',
        () {
      final menus = MenuRouter.catalog(const [
        {'MenuText': 'Attendance', 'RouteName': 'Attendance'},
        {'MenuText': 'Appointments', 'RouteName': 'appointments'},
        {'MenuText': 'Inventory', 'RouteName': 'inventory-report'},
        {'MenuText': 'Library', 'RouteName': 'Library'},
      ]);
      final selected = [
        'Library',
        'Exam Tasks',
        'Attendance',
        'Clock Tower',
        'Attendance',
        'Continue Fee',
        'Appointments',
        'Inventory',
      ];
      final selectedSnapshot = List<String>.from(selected);
      final result = MenuRouter.filterQuickAccess(menus, selected)
          .map((m) => m['MenuText'])
          .toList();
      expect(result, [
        'Library',
        'Attendance',
        'Appointments',
        'Inventory',
      ]);
      expect(selected, selectedSnapshot);

      final nine = [
        'Report Card',
        'Admit Card',
        'Exam Attendance',
        'Quick Quiz',
        'Fee Extension',
        'Fee Undertaking',
        'Library',
        'Hostel & Leave',
        'Transport',
      ];
      final capped = MenuRouter.filterQuickAccess(menus, nine);
      expect(capped.length, 8);
      expect(capped.map((m) => m['MenuText']).toList(), nine.take(8).toList());
    });

    test('18 filterQuickAccess empty selection returns eligible defaults', () {
      final menus = <dynamic>[
        {'MenuText': 'Announcements', 'RouteName': 'Announcement'},
        {'MenuText': 'Messages', 'RouteName': 'Messages'},
        {'MenuText': 'Exam Tasks', 'RouteName': 'examination-tasks'},
        {'MenuText': 'Attendance', 'RouteName': 'Attendance'},
        {'MenuText': 'Appointments', 'RouteName': 'oms-appointment'},
        {'MenuText': 'Library', 'RouteName': 'Library'},
        {'MenuText': 'Result', 'RouteName': 'Result'},
        {'MenuText': 'Events', 'RouteName': 'Events'},
        {'MenuText': 'Transport', 'RouteName': 'Transport'},
        {'MenuText': 'Feedback', 'RouteName': 'Feedback'},
      ];
      final defaults = MenuRouter.filterQuickAccess(menus, const [])
          .map((m) => m['MenuText'])
          .toList();
      expect(defaults, [
        'Attendance',
        'Appointments',
        'Library',
        'Result',
        'Events',
        'Transport',
      ]);
      expect(defaults, isNot(contains('Exam Tasks')));
      expect(defaults.length, lessThanOrEqualTo(6));
    });

    test('19 filterQuickAccess safely ignores unknown/malformed entries', () {
      final menus = <dynamic>[
        'not-a-map',
        {'RouteName': 'NoTitle'},
        {'MenuText': '', 'RouteName': 'Empty'},
        {'MenuText': 'Attendance', 'RouteName': 'Attendance'},
        {'MenuText': 'Inventory', 'RouteName': 'inventory-report'},
      ];
      final result = MenuRouter.filterQuickAccess(menus, [
        'Missing Feature',
        'Attendance',
        'Unknown',
        'Inventory',
      ]).map((m) => m['MenuText']).toList();
      expect(result, ['Attendance', 'Inventory']);
    });

    test('20 catalog and filter dedupe normalized title variants', () {
      final menus = MenuRouter.catalog([
        {'MenuText': 'Time  table', 'RouteName': 'TimeTable'},
        {'MenuText': 'timetable', 'RouteName': 'Duplicate'},
        {'MenuText': 'Report card', 'RouteName': 'DuplicateBuiltin'},
      ]);
      final titles = menus.map((m) => m['MenuText']).toList();
      expect(
        titles.where(
            (t) => StudentFeatureEligibility.normalize(t) == 'timetable'),
        hasLength(1),
      );
      expect(
        titles.where(
            (t) => StudentFeatureEligibility.normalize(t) == 'reportcard'),
        hasLength(1),
      );
      final selected = MenuRouter.filterQuickAccess(menus, [
        'Time table',
        'timetable',
        'Report Card',
        'Report Card',
      ]).map((m) => m['MenuText']).toList();
      expect(selected, ['Time  table', 'Report card']);
    });

    test('21 catalog keeps unknown server titles visible as unverified', () {
      final menus = MenuRouter.catalog([
        {'MenuText': 'Future Lab Booking', 'RouteName': 'future-lab-booking'},
      ]);
      final titles = menus.map((m) => m['MenuText']).toList();
      expect(titles, contains('Future Lab Booking'));
      expect(
        StudentFeatureEligibility.eligibilityOf('Future Lab Booking')
            .classification,
        FeatureClassification.unverified,
      );
    });

    test(
        '22 hidden legacy aliases remain blocked with case/punctuation variants',
        () {
      for (final title in [
        'ATTENDANCE-RECTIFICATION',
        ' attendance rectification ',
        'Exam-Tasks',
        'PHONE-DIRECTORY',
        'continue-fee',
        'ODL-FEEPAYMENT',
        'STUDENT-FEE-PAYMENT',
      ]) {
        expect(MenuRouter.screenFor(title), isNull, reason: title);
      }
      expect(MenuRouter.screenFor('Attendance', role: FeatureRole.student),
          isA<AttendanceScreen>());
    });
  });

  group('Persisted Quick Access safety (23–28)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
        '23 init filters hidden/duplicate/oversized saved titles in memory only',
        () async {
      final raw = [
        'Appointments',
        'Exam Tasks',
        'Attendance',
        'Continue Fee',
        'Attendance',
        'Inventory',
        'Phone Directory',
        'Library',
        'Result',
        'Time table',
        'Events',
      ];
      SharedPreferences.setMockInitialValues({_quickAccessKey: raw});
      final prefs = await SharedPreferences.getInstance();
      await QuickAccessService().init();
      expect(QuickAccessService().selectedItemsNotifier.value, [
        'Appointments',
        'Attendance',
        'Inventory',
        'Library',
        'Result',
        'Time table',
        'Events',
      ]);
      expect(prefs.getStringList(_quickAccessKey), raw);
    });

    test('24 init falls back to defaults safely for malformed prefs', () async {
      SharedPreferences.setMockInitialValues({
        _quickAccessKey: 'not-a-list',
      });
      await QuickAccessService().init();
      expect(QuickAccessService().selectedItemsNotifier.value, [
        'Attendance',
        'Time table',
        'View Marks',
        'Fee Statement',
        'Result',
        'Assignment (CA)',
      ]);
    });

    test('25 init filters invalid list entries and falls back when none remain',
        () async {
      SharedPreferences.setMockInitialValues({
        _quickAccessKey: <Object?>[
          'Attendance',
          7,
          null,
          '',
          'Exam Tasks',
          'Appointments',
        ],
      });
      await QuickAccessService().init();
      expect(QuickAccessService().selectedItemsNotifier.value,
          ['Attendance', 'Appointments']);

      SharedPreferences.setMockInitialValues({
        _quickAccessKey: ['Continue Fee', 'Phone Directory', 'Exam Tasks'],
      });
      final prefs = await SharedPreferences.getInstance();
      await QuickAccessService().init();
      expect(
          QuickAccessService().selectedItemsNotifier.value.first, 'Attendance');
      expect(QuickAccessService().selectedItemsNotifier.value.length, 6);
      expect(prefs.getStringList(_quickAccessKey),
          ['Continue Fee', 'Phone Directory', 'Exam Tasks']);
    });

    test('26 saveItems sanitizes and persists eligible ordered selection',
        () async {
      await QuickAccessService().init();
      final input = [
        'Library',
        'Exam Tasks',
        'Attendance',
        'Library',
        '',
        'Appointments',
      ];
      await QuickAccessService().saveItems(input);
      final expected = ['Library', 'Attendance', 'Appointments'];
      expect(QuickAccessService().selectedItemsNotifier.value, expected);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_quickAccessKey), expected);
      expect(input, [
        'Library',
        'Exam Tasks',
        'Attendance',
        'Library',
        '',
        'Appointments',
      ]);
    });

    test('27 saveItems enforces the 8-item cap and drops hidden aliases',
        () async {
      await QuickAccessService().saveItems([
        'Report Card',
        'Admit Card',
        'Exam Attendance',
        'Quick Quiz',
        'Fee Extension',
        'Fee Undertaking',
        'Library',
        'Hostel & Leave',
        'Transport',
        'No Dues',
        'Exam Tasks',
        'Continue Fee',
      ]);
      final saved = QuickAccessService().selectedItemsNotifier.value;
      expect(saved.length, 8);
      expect(saved, [
        'Report Card',
        'Admit Card',
        'Exam Attendance',
        'Quick Quiz',
        'Fee Extension',
        'Fee Undertaking',
        'Library',
        'Hostel & Leave',
      ]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_quickAccessKey), saved);
    });

    test('28 resetToDefault restores sanitized defaults and persists them',
        () async {
      await QuickAccessService().saveItems(['Library', 'Appointments']);
      await QuickAccessService().resetToDefault();
      final defaults = [
        'Attendance',
        'Time table',
        'View Marks',
        'Fee Statement',
        'Result',
        'Assignment (CA)',
      ];
      expect(QuickAccessService().selectedItemsNotifier.value, defaults);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_quickAccessKey), defaults);
    });
  });
}
