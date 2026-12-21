import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/utils/feature_eligibility.dart';
import 'package:lpu_touch/utils/menu_router.dart';
import 'package:lpu_touch/screens/back_to_basics_screen.dart';
import 'package:lpu_touch/screens/exam_tasks_screen.dart';
import 'package:lpu_touch/screens/directory_screen.dart';
import 'package:lpu_touch/screens/holidays_screen.dart';
import 'package:lpu_touch/screens/appointments_screen.dart';

void main() {
  test('newly wired student screens resolve from titles; staff workflows hide', () {
    expect(MenuRouter.screenFor('BackToBasics'), isA<BackToBasicsScreen>());
    expect(MenuRouter.screenFor('Back to Basics'), isA<BackToBasicsScreen>());
    expect(MenuRouter.screenFor('Exam Tasks'), isNull);
    expect(MenuRouter.screenFor('Phone Directory'), isNull);
    expect(
      MenuRouter.screenFor('Exam Tasks', role: FeatureRole.employee),
      isA<ExamTasksScreen>(),
    );
    expect(
      MenuRouter.screenFor('Phone Directory', role: FeatureRole.employee),
      isA<DirectoryScreen>(),
    );
    // Unverified workflows stay visible for students.
    expect(MenuRouter.screenFor('Holidays'), isA<HolidaysScreen>());
    expect(MenuRouter.screenFor('Appointments'), isA<AppointmentsScreen>());
  });

  test('filterQuickAccess works on the typed catalogue (regression: orElse null crash)', () {
    final typed = MenuRouter.catalog([
      {'MenuText': 'Announcements', 'RouteName': 'A'},
      {'MenuText': 'Messages', 'RouteName': 'M'},
      {'MenuText': 'Attendance', 'RouteName': 'Att'},
    ]);
    // `catalog` returns List<Map<String, dynamic>> at runtime.
    expect(typed, isA<List<Map<String, dynamic>>>());

    final selected = MenuRouter.filterQuickAccess(typed, ['Attendance', 'Library', 'Unknown']);
    expect(selected.map((m) => m['MenuText']).toList(), ['Attendance', 'Library']);

    // Selection is server-order/title based, not menu order.
    final reversed = MenuRouter.filterQuickAccess(typed, ['Library', 'Attendance']);
    expect(reversed.map((m) => m['MenuText']).toList(), ['Library', 'Attendance']);

    // Empty selection → first 6 items excluding Announcements/Messages.
    final defaults = MenuRouter.filterQuickAccess(typed, const []);
    expect(defaults.length, lessThanOrEqualTo(6));
    expect(defaults.every((m) => m['MenuText'] != 'Announcements' && m['MenuText'] != 'Messages'), isTrue);
  });

  test('built-in catalogue contains the new entries with icons', () {
    final titles = MenuRouter.catalog(const []).map((m) => m['MenuText'].toString()).toList();
    for (final t in ['BackToBasics', 'Holidays', 'Appointments']) {
      expect(titles, contains(t));
      expect(MenuRouter.featureIcons.containsKey(t), isTrue);
    }
    for (final t in ['Exam Tasks', 'Phone Directory', 'Continue Fee']) {
      expect(titles, isNot(contains(t)));
      expect(MenuRouter.featureIcons.containsKey(t), isTrue);
    }
  });
}
