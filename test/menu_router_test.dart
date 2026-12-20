import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_touch/utils/menu_router.dart';
import 'package:lpu_touch/screens/results_screen.dart';
import 'package:lpu_touch/screens/fees_screen.dart';
import 'package:lpu_touch/screens/rms_screen.dart';
import 'package:lpu_touch/screens/sample_papers_screen.dart';
import 'package:lpu_touch/screens/continue_fee_screen.dart';
import 'package:lpu_touch/screens/feedback_screen.dart';

void main() {
  group('MenuRouter.catalog', () {
    test('merges UMS menus with built-ins and dedupes by normalised title', () {
      final ums = [
        {'MenuText': 'Announcements', 'RouteName': 'Announcement'},
        {'MenuText': 'Time table', 'RouteName': 'TimeTable'},
        {'MenuText': 'Result', 'RouteName': 'Result'},
        {'MenuText': 'External', 'RouteName': 'OutAppBrowser'},
        {'MenuText': '', 'RouteName': 'Empty'},
        {'RouteName': 'NoTitle'},
        'not-a-map',
      ];
      final result = MenuRouter.catalog(ums);
      final titles = result.map((m) => m['MenuText'].toString()).toList();

      expect(titles, contains('Announcements'));
      expect(titles, contains('Time table'));
      expect(titles, contains('Result'));
      expect(titles, isNot(contains('External')));
      expect(titles, isNot(contains('')));

      // Built-ins are appended when missing.
      expect(titles, containsAll(['Report Card', 'Admit Card', 'Library', 'Sample Papers', 'Continue Fee', 'Feedback']));

      // Deduped: no title appears twice (normalised).
      final norm = titles.map((t) => t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')).toList();
      expect(norm.toSet().length, norm.length);
    });

    test('does not duplicate a built-in that UMS already provides (case/punctuation variants)', () {
      final ums = [
        {'MenuText': 'Report  card', 'RouteName': 'X'},
      ];
      final result = MenuRouter.catalog(ums);
      final count = result.where((m) => m['MenuText'].toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') == 'reportcard').length;
      expect(count, 1);
    });
  });

  group('MenuRouter.screenFor', () {
    test('maps known titles to screens', () {
      expect(MenuRouter.screenFor('Result'), isA<ResultsScreen>());
      expect(MenuRouter.screenFor('View Marks'), isA<ResultsScreen>());
      expect(MenuRouter.screenFor('Fee Statement'), isA<FeesScreen>());
      expect(MenuRouter.screenFor('Log RMS Request'), isA<RmsScreen>());
      expect(MenuRouter.screenFor('Sample Papers'), isA<SamplePapersScreen>());
      expect(MenuRouter.screenFor('Continue Fee'), isA<ContinueFeeScreen>());
      expect(MenuRouter.screenFor('Student Feedback'), isA<FeedbackScreen>());
    });

    test('unknown titles return null (caller opens ComingSoon)', () {
      expect(MenuRouter.screenFor('Something Unknown'), isNull);
    });
  });

  test('iconFor falls back to the grid icon for unknown titles', () {
    expect(MenuRouter.iconFor('Library'), MenuRouter.featureIcons['Library']);
    expect(MenuRouter.iconFor('Nope'), isNotNull);
  });
}
