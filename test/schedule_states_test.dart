import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_touch/screens/dashboard_screen.dart';
import 'package:lpu_touch/screens/timetable_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_fetch_result.dart';
import 'package:lpu_touch/services/notification_service.dart';
import 'package:lpu_touch/utils/timetable_parser.dart';
import 'package:lpu_touch/widgets/error_retry_widget.dart';
import 'package:lpu_touch/widgets/schedule_notice.dart';
import 'package:lpu_touch/widgets/shimmer_loading.dart';

// ─── Synthetic fixtures (no live API, no real student data) ──────────────────

Map<String, dynamic> _row({
  required String day,
  required String code,
  String room = '26-505',
  String time = '09:00 AM - 10:00 AM',
  String type = 'Lecture',
  String group = 'G1',
}) =>
    {
      'AttendanceDay': day,
      'Day': kWeekdays.indexOf(day) + 1,
      'AttendanceTime': time,
      'Description': '$type/C:$code /G:$group /R:$room',
    };

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _makeup({
  required String code,
  required DateTime date,
  String room = '14-305',
  String time = '02:00 PM - 03:00 PM',
}) =>
    {
      'CourseCode': code,
      'GroupNo': 'G1',
      'AttendanceType': 'Lecture',
      'Category': 'Makeup',
      'LectureTime': time,
      'RoomNo': room,
      'SectionNo': 'K20',
      'MakeupAdjustmentBy': 'Faculty',
      'MakeupAdjustmentDate': _isoDate(date),
    };

const Map<String, dynamic> _placeholderRow = {
  'AttendanceDay': 'NA',
  'AttendanceTime': '',
  'Day': 0,
  'Description': 'Dear Student, Your Timetable Will be available Shortly',
};

class _FakeAuthService implements AuthService {
  Map<String, dynamic>? user = {
    'ExtractedName': 'Test Student',
    'RegNo': 'SYN-001',
  };
  List<dynamic> menus = [];

  List<dynamic>? timetable = [];
  bool timetableFails = false;
  Completer<List<dynamic>?>? timetableGate;
  int timetableCalls = 0;

  List<dynamic>? makeups = [];
  bool makeupFails = false;
  int makeupCalls = 0;

  @override
  Future<List<dynamic>?> fetchTimetable({bool forceRefresh = false}) async {
    timetableCalls++;
    final gate = timetableGate;
    if (gate != null) return gate.future;
    if (timetableFails) return null;
    return timetable;
  }

  @override
  Future<CacheFetchResult<List<dynamic>>?> fetchTimetableResult({
    bool forceRefresh = false,
  }) async {
    final data = await fetchTimetable(forceRefresh: forceRefresh);
    if (data == null) return null;
    return CacheFetchResult<List<dynamic>>(data);
  }

  @override
  Future<List<dynamic>?> fetchMakeupAdjustments({
    bool forceRefresh = false,
  }) async {
    makeupCalls++;
    if (makeupFails) return null;
    return makeups;
  }

  @override
  Future<CacheFetchResult<List<dynamic>>?> fetchMakeupAdjustmentsResult({
    bool forceRefresh = false,
  }) async {
    final data =
        await fetchMakeupAdjustments(forceRefresh: forceRefresh);
    if (data == null) return null;
    return CacheFetchResult<List<dynamic>>(data);
  }

  @override
  Future<Map<String, dynamic>?> getUser() async => user;

  @override
  Future<List<dynamic>> getMenus() async => menus;

  @override
  Future<void> fetchProfile({bool forceRefresh = false}) async {}

  @override
  Future<bool> validateSession() async => true;

  @override
  Future<List<dynamic>?> fetchAnnouncements({bool forceRefresh = false}) async =>
      [];

  @override
  Future<List<dynamic>?> fetchMyMessages({bool forceRefresh = false}) async =>
      [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotificationService implements NotificationService {
  @override
  final ValueNotifier<bool> hasUnreadAnnouncements = ValueNotifier(false);

  @override
  final ValueNotifier<bool> hasUnreadMessages = ValueNotifier(false);

  @override
  Future<void> init() async {}

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ─── Pump helpers ────────────────────────────────────────────────────────────

Future<void> _pumpDashboard(
  WidgetTester tester,
  _FakeAuthService auth, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DashboardScreen(
        authService: auth,
        notificationService: _FakeNotificationService(),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _pumpTimetable(
  WidgetTester tester,
  _FakeAuthService auth, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(home: TimetableScreen(authService: auth)),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _triggerRefresh(WidgetTester tester) async {
  final indicator = tester.widget<RefreshIndicator>(
    find.byType(RefreshIndicator),
  );
  await indicator.onRefresh();
  await tester.pumpAndSettle();
}

String _todayName() => kWeekdays[DateTime.now().weekday - 1];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('empty schedules (successful load)', () {
    testWidgets('01 dashboard shows empty-today state', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(find.text('No classes today'), findsOneWidget);
      expect(find.text('Your schedule is clear for today.'), findsOneWidget);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });

    testWidgets('02 timetable shows empty schedule for selected day',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });

    testWidgets('06 empty Sunday schedule is not treated as an error',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      await tester.tap(find.text('SUN'));
      await tester.pumpAndSettle();

      expect(find.text('No classes scheduled for Sunday'), findsOneWidget);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });
  });

  group('timetable fetch failure', () {
    testWidgets('03 dashboard shows timetable unavailable state',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(find.text('Timetable unavailable'), findsOneWidget);
      expect(
        find.text('Pull down to refresh and try again.'),
        findsOneWidget,
      );
      expect(find.text('No classes today'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });

    testWidgets('04 timetable shows unavailable error/retry state',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      expect(find.text('Timetable unavailable'), findsOneWidget);
      expect(
        find.text('Pull down to refresh and try again.'),
        findsOneWidget,
      );
      expect(find.byType(ErrorRetryWidget), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.textContaining('No classes scheduled'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });
  });

  group('real classes and weekend classes', () {
    testWidgets('05 timetable renders real classes', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE410')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      expect(find.text('CSE410'), findsOneWidget);
      expect(find.text('26-505'), findsOneWidget);
      expect(find.text('09:00–10:00 AM'), findsOneWidget);
    });

    testWidgets('05 dashboard renders real classes for today', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE410')]
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(find.text('CSE410'), findsOneWidget);
      expect(find.text('26-505'), findsOneWidget);
    });

    testWidgets('07 actual Sunday classes remain visible', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: 'Sunday', code: 'CSE701')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      await tester.tap(find.text('SUN'));
      await tester.pumpAndSettle();

      expect(find.text('CSE701'), findsOneWidget);
      expect(find.textContaining('No classes scheduled'), findsNothing);
    });

    testWidgets('08 actual Saturday classes remain visible', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: 'Saturday', code: 'CSE702')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      await tester.tap(find.text('SAT'));
      await tester.pumpAndSettle();

      expect(find.text('CSE702'), findsOneWidget);
      expect(find.textContaining('No classes scheduled'), findsNothing);
    });
  });

  group('make-up classes and partial availability', () {
    testWidgets('09 makeup-only schedule renders on dashboard',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [
          _makeup(code: 'CSE320', date: DateTime.now()),
        ];
      await _pumpDashboard(tester, auth);

      expect(find.text('CSE320'), findsOneWidget);
      expect(find.textContaining('Makeup · '), findsOneWidget);
      expect(find.text('No classes today'), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
    });

    testWidgets('09 makeup-only schedule renders on timetable screen',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [
          _makeup(code: 'CSE320', date: DateTime.now()),
        ];
      await _pumpTimetable(tester, auth);

      expect(find.text('CSE320'), findsOneWidget);
      expect(find.textContaining('Makeup · '), findsOneWidget);
      expect(find.textContaining('No classes scheduled'), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
    });

    testWidgets('10 regular classes survive failed makeup loading',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE411')]
        ..makeupFails = true;

      await _pumpDashboard(tester, auth);
      expect(find.text('CSE411'), findsOneWidget);
      expect(find.text(ScheduleNotice.makeupUnavailableMessage), findsOneWidget);
      expect(find.text('Timetable unavailable'), findsNothing);

      await _pumpTimetable(tester, auth);
      expect(find.text('CSE411'), findsOneWidget);
      expect(find.text(ScheduleNotice.makeupUnavailableMessage), findsOneWidget);
      expect(find.byType(ErrorRetryWidget), findsNothing);
    });

    testWidgets('11 failed regular schedule keeps valid makeups',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [
          _makeup(code: 'CSE321', date: DateTime.now()),
        ];

      await _pumpDashboard(tester, auth);
      expect(find.text('CSE321'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.timetableUnavailableMessage),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);

      await _pumpTimetable(tester, auth);
      expect(find.text('CSE321'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.timetableUnavailableMessage),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);
    });
  });

  group('refresh behaviour', () {
    testWidgets('12 dashboard failed refresh preserves existing data',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE412')]
        ..makeups = [];
      await _pumpDashboard(tester, auth);
      expect(find.text('CSE412'), findsOneWidget);

      auth.timetableFails = true;
      await _triggerRefresh(tester);

      expect(find.text('CSE412'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
      expect(find.text('No classes today'), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });

    testWidgets('12 timetable failed refresh preserves existing data',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE413')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(find.text('CSE413'), findsOneWidget);

      auth.timetableFails = true;
      await _triggerRefresh(tester);

      expect(find.text('CSE413'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
      expect(find.textContaining('No classes scheduled'), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });

    testWidgets('13 empty dashboard supports pull-to-refresh',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpDashboard(tester, auth);
      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(find.text('No classes today'), findsOneWidget);

      auth
        ..timetable = [_row(day: _todayName(), code: 'CSE414')]
        ..timetableFails = false;
      await _triggerRefresh(tester);

      expect(find.text('CSE414'), findsOneWidget);
      expect(auth.timetableCalls, greaterThanOrEqualTo(2));
    });

    testWidgets('13 empty timetable supports pull-to-refresh',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );

      auth
        ..timetable = [_row(day: _todayName(), code: 'CSE415')]
        ..timetableFails = false;
      await _triggerRefresh(tester);

      expect(find.text('CSE415'), findsOneWidget);
      expect(auth.timetableCalls, greaterThanOrEqualTo(2));
    });

    testWidgets('13 short non-empty timetable grid supports pull-to-refresh',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE414')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(find.text('CSE414'), findsOneWidget);
      expect(find.byType(GridView), findsOneWidget);

      auth
        ..timetable = [_row(day: _todayName(), code: 'CSE416')]
        ..timetableFails = false;
      await tester.drag(find.byType(GridView), const Offset(0, 350));
      await tester.pumpAndSettle();

      expect(find.text('CSE416'), findsOneWidget);
      expect(find.text('CSE414'), findsNothing);
      expect(auth.timetableCalls, greaterThanOrEqualTo(2));
    });
  });

  group('loading state', () {
    testWidgets('14 dashboard loading shows skeleton only', (tester) async {
      final gate = Completer<List<dynamic>?>();
      final auth = _FakeAuthService()
        ..timetableGate = gate
        ..makeups = [];
      await _pumpDashboard(tester, auth, settle: false);

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ShimmerLoading), findsWidgets);
      expect(find.text('No classes today'), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);

      gate.complete([]);
      await tester.pumpAndSettle();
      expect(find.text('No classes today'), findsOneWidget);
    });

    testWidgets('14 timetable loading shows skeleton only', (tester) async {
      final gate = Completer<List<dynamic>?>();
      final auth = _FakeAuthService()
        ..timetableGate = gate
        ..makeups = [];
      await _pumpTimetable(tester, auth, settle: false);
      await tester.pump();

      expect(find.byType(ShimmerLoading), findsWidgets);
      expect(find.textContaining('No classes scheduled'), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);

      gate.complete([]);
      await tester.pumpAndSettle();
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );
    });
  });

  group('data distinction and parsing compatibility', () {
    testWidgets('15 legitimate codes matching former demo fixtures render',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [
          _row(day: _todayName(), code: 'CSE202'),
          _row(day: _todayName(), code: 'CSE205', room: '34-602'),
          _row(day: _todayName(), code: 'CSE276', time: '02:00 PM - 03:00 PM'),
          _row(day: _todayName(), code: 'CSE301', room: '34-604'),
        ]
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(find.text('CSE202'), findsOneWidget);
      expect(find.text('CSE205'), findsOneWidget);
      expect(find.text('CSE276'), findsOneWidget);
      expect(find.text('CSE301'), findsOneWidget);
      // Portfolio/demo attendance badges are not invented for real rows.
      expect(find.text('Present'), findsNothing);
      expect(find.text('Absent'), findsNothing);

      await _pumpTimetable(tester, auth);
      expect(find.text('CSE202'), findsOneWidget);
      expect(find.text('CSE205'), findsOneWidget);
      expect(find.text('CSE276'), findsOneWidget);
      expect(find.text('CSE301'), findsOneWidget);
    });

    testWidgets('16 multiple real lectures with the same code render',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [
          _row(
            day: _todayName(),
            code: 'CSE202',
            room: '26-505',
            time: '09:00 AM - 10:00 AM',
          ),
          _row(
            day: _todayName(),
            code: 'CSE202',
            room: '34-602',
            time: '02:00 PM - 03:00 PM',
          ),
        ]
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(find.text('CSE202'), findsNWidgets(2));
      expect(find.text('26-505'), findsOneWidget);
      expect(find.text('34-602'), findsOneWidget);

      await _pumpTimetable(tester, auth);
      expect(find.text('CSE202'), findsNWidgets(2));
      expect(find.text('26-505'), findsOneWidget);
      expect(find.text('34-602'), findsOneWidget);
    });

    testWidgets('17 placeholder-only response shows successful empty state',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_placeholderRow]
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(find.text('No classes today'), findsOneWidget);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);

      await _pumpTimetable(tester, auth);
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(find.text('CSE202'), findsNothing);
    });
  });
}
