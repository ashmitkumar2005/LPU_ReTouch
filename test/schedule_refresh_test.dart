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
import 'package:lpu_touch/widgets/schedule_notice.dart';
import 'package:lpu_touch/widgets/shimmer_loading.dart';

// Synthetic fixtures only; no network, credentials or real student data.

Map<String, dynamic> _row({
  required String day,
  required String code,
  String room = '26-505',
  String time = '09:00 AM - 10:00 AM',
}) =>
    {
      'AttendanceDay': day,
      'Day': kWeekdays.indexOf(day) + 1,
      'AttendanceTime': time,
      'Description': 'Lecture/C:$code /G:G1 /R:$room',
    };

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Map<String, dynamic> _makeup({
  required String code,
  required DateTime date,
}) =>
    {
      'CourseCode': code,
      'GroupNo': 'G1',
      'AttendanceType': 'Lecture',
      'Category': 'Makeup',
      'LectureTime': '02:00 PM - 03:00 PM',
      'RoomNo': '14-305',
      'SectionNo': 'K20',
      'MakeupAdjustmentBy': 'Faculty',
      'MakeupAdjustmentDate': _isoDate(date),
    };

class _FakeAuthService implements AuthService {
  Map<String, dynamic>? user = {
    'ExtractedName': 'Test Student',
    'RegNo': 'SYN-001',
  };
  bool getUserFails = false;
  List<dynamic> menus = [];

  List<dynamic>? timetable = [];
  bool timetableFails = false;
  bool timetableThrows = false;
  int timetableCalls = 0;
  final List<bool> timetableForceFlags = [];
  final List<Completer<List<dynamic>?>> timetableQueue = [];
  Completer<List<dynamic>?>? timetableGate;

  List<dynamic>? makeups = [];
  bool makeupFails = false;
  bool makeupThrows = false;
  int makeupCalls = 0;
  final List<bool> makeupForceFlags = [];
  final List<Completer<List<dynamic>?>> makeupQueue = [];
  Completer<List<dynamic>?>? makeupGate;

  int validateSessionCalls = 0;

  @override
  Future<List<dynamic>?> fetchTimetable({bool forceRefresh = false}) async {
    timetableCalls++;
    timetableForceFlags.add(forceRefresh);
    if (timetableQueue.isNotEmpty) {
      return await timetableQueue.removeAt(0).future;
    }
    final gate = timetableGate;
    if (gate != null) return await gate.future;
    if (timetableThrows) throw Exception('timetable failure');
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
    makeupForceFlags.add(forceRefresh);
    if (makeupQueue.isNotEmpty) {
      return await makeupQueue.removeAt(0).future;
    }
    final gate = makeupGate;
    if (gate != null) return await gate.future;
    if (makeupThrows) throw Exception('makeup failure');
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
  Future<Map<String, dynamic>?> getUser() async {
    if (getUserFails) throw Exception('user failure');
    return user;
  }

  @override
  Future<List<dynamic>> getMenus() async => menus;

  @override
  Future<void> fetchProfile({bool forceRefresh = false}) async {}

  @override
  Future<bool> validateSession() async {
    validateSessionCalls++;
    return true;
  }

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

String _todayName() => kWeekdays[DateTime.now().weekday - 1];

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

Future<void> _refreshFuture(WidgetTester tester) {
  final indicator = tester.widget<RefreshIndicator>(
    find.byType(RefreshIndicator),
  );
  return indicator.onRefresh();
}

Future<void> _triggerRefresh(WidgetTester tester) async {
  await _refreshFuture(tester);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('refresh propagation', () {
    testWidgets(
        '01/03/04 dashboard initial load is normal; manual refresh passes '
        'forceRefresh true to timetable and makeups', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE101')]
        ..makeups = [];
      await _pumpDashboard(tester, auth);

      expect(auth.timetableForceFlags, [false]);
      expect(auth.makeupForceFlags, [false]);
      expect(find.text('CSE101'), findsOneWidget);

      await _triggerRefresh(tester);

      expect(auth.timetableForceFlags, [false, true]);
      expect(auth.makeupForceFlags, [false, true]);
      expect(auth.timetableCalls, 2);
      expect(auth.makeupCalls, 2);
    });

    testWidgets(
        '02/05/06 timetable initial load is normal; manual refresh passes '
        'forceRefresh true to timetable and makeups without session preflight',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE102')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      expect(auth.timetableForceFlags, [false]);
      expect(auth.makeupForceFlags, [false]);
      expect(auth.validateSessionCalls, 0);

      await _triggerRefresh(tester);

      expect(auth.timetableForceFlags, [false, true]);
      expect(auth.makeupForceFlags, [false, true]);
      expect(auth.timetableCalls, 2);
      expect(auth.makeupCalls, 2);
      expect(auth.validateSessionCalls, 0);
    });

    testWidgets('07 explicit timetable Try Again requests fresh data',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(find.text('Timetable unavailable'), findsOneWidget);

      auth
        ..timetableFails = false
        ..timetable = [_row(day: _todayName(), code: 'CSE103')];
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      expect(find.text('CSE103'), findsOneWidget);
      expect(auth.timetableForceFlags, [false, true]);
      expect(auth.makeupForceFlags, [false, true]);
      expect(auth.timetableCalls, 2);
    });

    testWidgets('08 explicit dashboard Try Again requests fresh data',
        (tester) async {
      final auth = _FakeAuthService()
        ..getUserFails = true
        ..timetable = [];
      await _pumpDashboard(tester, auth);
      expect(find.text('Try Again'), findsOneWidget);

      auth
        ..getUserFails = false
        ..timetable = [_row(day: _todayName(), code: 'CSE104')];
      await tester.tap(find.text('Try Again'));
      await tester.pumpAndSettle();

      expect(find.text('CSE104'), findsOneWidget);
      expect(auth.timetableForceFlags, [false, true]);
      expect(auth.makeupForceFlags, [false, true]);
    });
  });

  group('data preservation and messaging', () {
    testWidgets(
        '17 makeup-only dashboard classes remain visible during refresh',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [_makeup(code: 'CSE320', date: DateTime.now())];
      await _pumpDashboard(tester, auth);
      expect(find.text('CSE320'), findsOneWidget);

      final ttGate = Completer<List<dynamic>?>();
      final mkGate = Completer<List<dynamic>?>();
      auth
        ..timetableGate = ttGate
        ..makeupGate = mkGate;
      final future = _refreshFuture(tester);
      await tester.pump();

      expect(find.text('CSE320'), findsOneWidget);
      expect(find.byType(ShimmerLoading), findsNothing);

      ttGate.complete(null);
      mkGate.complete([_makeup(code: 'CSE320', date: DateTime.now())]);
      await future;
      await tester.pumpAndSettle();
      expect(find.text('CSE320'), findsOneWidget);
    });

    testWidgets(
        '17 makeup-only timetable classes remain visible during refresh',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [_makeup(code: 'CSE321', date: DateTime.now())];
      await _pumpTimetable(tester, auth);
      expect(find.text('CSE321'), findsOneWidget);

      final ttGate = Completer<List<dynamic>?>();
      final mkGate = Completer<List<dynamic>?>();
      auth
        ..timetableGate = ttGate
        ..makeupGate = mkGate;
      final future = _refreshFuture(tester);
      await tester.pump();

      expect(find.text('CSE321'), findsOneWidget);
      expect(find.byType(ShimmerLoading), findsNothing);

      ttGate.complete(null);
      mkGate.complete([_makeup(code: 'CSE321', date: DateTime.now())]);
      await future;
      await tester.pumpAndSettle();
      expect(find.text('CSE321'), findsOneWidget);
    });

    testWidgets(
        '18 makeup-only classes survive refresh failure on dashboard and '
        'timetable', (tester) async {
      final dashAuth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [_makeup(code: 'CSE322', date: DateTime.now())];
      await _pumpDashboard(tester, dashAuth);
      expect(find.text('CSE322'), findsOneWidget);

      dashAuth.makeupFails = true;
      await _triggerRefresh(tester);
      expect(find.text('CSE322'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
      expect(find.text('No classes today'), findsNothing);

      final ttAuth = _FakeAuthService()
        ..timetableFails = true
        ..makeups = [_makeup(code: 'CSE323', date: DateTime.now())];
      await _pumpTimetable(tester, ttAuth);
      expect(find.text('CSE323'), findsOneWidget);

      ttAuth.makeupFails = true;
      await _triggerRefresh(tester);
      expect(find.text('CSE323'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
      expect(find.textContaining('No classes scheduled'), findsNothing);
    });

    testWidgets(
        '19 regular classes survive makeup refresh failure on dashboard and '
        'timetable', (tester) async {
      final dashAuth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE324')]
        ..makeups = [];
      await _pumpDashboard(tester, dashAuth);
      expect(find.text('CSE324'), findsOneWidget);

      dashAuth.makeupFails = true;
      await _triggerRefresh(tester);
      expect(find.text('CSE324'), findsOneWidget);
      expect(find.text(ScheduleNotice.makeupUnavailableMessage), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsNothing);

      final ttAuth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE325')]
        ..makeups = [];
      await _pumpTimetable(tester, ttAuth);
      expect(find.text('CSE325'), findsOneWidget);

      ttAuth.makeupFails = true;
      await _triggerRefresh(tester);
      expect(find.text('CSE325'), findsOneWidget);
      expect(find.text(ScheduleNotice.makeupUnavailableMessage), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsNothing);
    });

    testWidgets('21 successful retry clears previous refresh failure notice',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE326')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(find.text('CSE326'), findsOneWidget);

      auth.timetableFails = true;
      await _triggerRefresh(tester);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
      expect(find.text('CSE326'), findsOneWidget);

      auth
        ..timetableFails = false
        ..timetable = [_row(day: _todayName(), code: 'CSE327')];
      await _triggerRefresh(tester);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsNothing);
      expect(find.text('CSE327'), findsOneWidget);
      expect(find.text('CSE326'), findsNothing);
    });

    testWidgets(
        '22 empty regular schedule with failed makeup does not claim a free '
        'day (dashboard and timetable)', (tester) async {
      final dashAuth = _FakeAuthService()
        ..timetable = []
        ..makeupFails = true;
      await _pumpDashboard(tester, dashAuth);

      expect(find.text('No regular classes found'), findsOneWidget);
      expect(find.text('Makeup schedule is unavailable.'), findsOneWidget);
      expect(find.text('No classes today'), findsNothing);
      expect(find.text('Your schedule is clear for today.'), findsNothing);
      expect(
          find.text(ScheduleNotice.makeupUnavailableMessage), findsNothing);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final normalDashAuth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpDashboard(tester, normalDashAuth);
      expect(find.text('No classes today'), findsOneWidget);
      expect(find.text('Your schedule is clear for today.'), findsOneWidget);

      final ttAuth = _FakeAuthService()
        ..timetable = []
        ..makeupFails = true;
      await _pumpTimetable(tester, ttAuth);
      expect(
        find.text('No regular classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );
      expect(find.text('Makeup schedule is unavailable.'), findsOneWidget);
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsNothing,
      );

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final normalTtAuth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpTimetable(tester, normalTtAuth);
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );
    });

    testWidgets(
        'successful empty refresh clears previously populated schedule',
        (tester) async {
      final dashAuth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE400')]
        ..makeups = [];
      await _pumpDashboard(tester, dashAuth);
      expect(find.text('CSE400'), findsOneWidget);

      dashAuth.timetable = [];
      await _triggerRefresh(tester);
      expect(find.text('CSE400'), findsNothing);
      expect(find.text('No classes today'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      final ttAuth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE401')]
        ..makeups = [];
      await _pumpTimetable(tester, ttAuth);
      expect(find.text('CSE401'), findsOneWidget);

      ttAuth.timetable = [];
      await _triggerRefresh(tester);
      expect(find.text('CSE401'), findsNothing);
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );
    });
  });

  group('concurrency and lifecycle', () {
    testWidgets(
        '23 rapid duplicate refresh requests await one operation',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE330')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(auth.timetableCalls, 1);
      expect(auth.makeupCalls, 1);

      final ttGate = Completer<List<dynamic>?>();
      final mkGate = Completer<List<dynamic>?>();
      auth
        ..timetableGate = ttGate
        ..makeupGate = mkGate;

      final first = _refreshFuture(tester);
      final second = _refreshFuture(tester);
      await tester.pump();

      expect(auth.timetableCalls, 2);
      expect(auth.makeupCalls, 2);

      ttGate.complete([_row(day: _todayName(), code: 'CSE331')]);
      mkGate.complete([]);
      await Future.wait([first, second]);
      await tester.pumpAndSettle();

      expect(auth.timetableCalls, 2);
      expect(auth.makeupCalls, 2);
      expect(find.text('CSE331'), findsOneWidget);
    });

    testWidgets(
        '23b rapid duplicate dashboard refresh requests await one operation',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE332')]
        ..makeups = [];
      await _pumpDashboard(tester, auth);
      expect(auth.timetableCalls, 1);
      expect(auth.makeupCalls, 1);

      final ttGate = Completer<List<dynamic>?>();
      final mkGate = Completer<List<dynamic>?>();
      auth
        ..timetableGate = ttGate
        ..makeupGate = mkGate;

      final first = _refreshFuture(tester);
      final second = _refreshFuture(tester);
      await tester.pump();

      expect(auth.timetableCalls, 2);
      expect(auth.makeupCalls, 2);

      ttGate.complete([_row(day: _todayName(), code: 'CSE333')]);
      mkGate.complete([]);
      await Future.wait([first, second]);
      await tester.pumpAndSettle();

      expect(auth.timetableCalls, 2);
      expect(auth.makeupCalls, 2);
      expect(find.text('CSE333'), findsOneWidget);
    });

    testWidgets(
        '24/28 forced refresh during initial load is not ignored and delayed '
        'initial response cannot overwrite newer data', (tester) async {
      final initialGate = Completer<List<dynamic>?>();
      final forcedGate = Completer<List<dynamic>?>();
      final auth = _FakeAuthService()..makeups = [];
      auth.timetableQueue.addAll([initialGate, forcedGate]);

      await _pumpTimetable(tester, auth, settle: false);
      await tester.pump();
      expect(auth.timetableCalls, 1);
      expect(auth.timetableForceFlags, [false]);

      final state = tester.state<TimetableScreenState>(
        find.byType(TimetableScreen),
      );
      final forced = state.reload(forceRefresh: true);
      await tester.pump();
      expect(auth.timetableCalls, 2);
      expect(auth.timetableForceFlags, [false, true]);

      forcedGate.complete([_row(day: _todayName(), code: 'CSE416')]);
      await forced;
      await tester.pumpAndSettle();
      expect(find.text('CSE416'), findsOneWidget);
      expect(find.text('CSE414'), findsNothing);

      initialGate.complete([_row(day: _todayName(), code: 'CSE414')]);
      await tester.pumpAndSettle();
      expect(find.text('CSE416'), findsOneWidget);
      expect(find.text('CSE414'), findsNothing);
    });

    testWidgets(
        '25 refresh flags reset after exceptions and later refresh succeeds',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE340')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(find.text('CSE340'), findsOneWidget);

      auth.timetableThrows = true;
      await _triggerRefresh(tester);
      expect(find.text('CSE340'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);

      auth
        ..timetableThrows = false
        ..timetable = [_row(day: _todayName(), code: 'CSE341')];
      await _triggerRefresh(tester);
      expect(find.text('CSE341'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsNothing);
      expect(auth.timetableCalls, 3);
    });

    testWidgets('26 disposing screen during refresh does not setState after '
        'dispose', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE350')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      final ttGate = Completer<List<dynamic>?>();
      final mkGate = Completer<List<dynamic>?>();
      auth
        ..timetableGate = ttGate
        ..makeupGate = mkGate;
      final future = _refreshFuture(tester);
      await tester.pump();

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      ttGate.complete([_row(day: _todayName(), code: 'CSE351')]);
      mkGate.complete([]);
      await future;
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('27 selected weekday is preserved across refresh',
        (tester) async {
      final wednesday = _row(day: 'Wednesday', code: 'CSE360');
      final auth = _FakeAuthService()
        ..timetable = [wednesday]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      await tester.tap(find.text('WED'));
      await tester.pumpAndSettle();
      expect(find.text('CSE360'), findsOneWidget);

      auth.timetable = [_row(day: 'Wednesday', code: 'CSE361')];
      await _triggerRefresh(tester);

      expect(find.text('CSE361'), findsOneWidget);
      expect(find.text('CSE360'), findsNothing);
    });
  });

  group('interaction', () {
    testWidgets('30 pull-to-refresh gesture works on empty timetable',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpTimetable(tester, auth);
      expect(
        find.text('No classes scheduled for ${_todayName()}'),
        findsOneWidget,
      );

      auth.timetable = [_row(day: _todayName(), code: 'CSE370')];
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, 350),
      );
      await tester.pumpAndSettle();

      expect(find.text('CSE370'), findsOneWidget);
      expect(auth.timetableCalls, greaterThanOrEqualTo(2));
      expect(auth.timetableForceFlags.last, isTrue);
    });

    testWidgets('30 pull-to-refresh gesture works on empty dashboard',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = []
        ..makeups = [];
      await _pumpDashboard(tester, auth);
      expect(find.text('No classes today'), findsOneWidget);

      auth.timetable = [_row(day: _todayName(), code: 'CSE371')];
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, 350),
      );
      await tester.pumpAndSettle();

      expect(find.text('CSE371'), findsOneWidget);
      expect(auth.timetableCalls, greaterThanOrEqualTo(2));
      expect(auth.timetableForceFlags.last, isTrue);
    });

    testWidgets('31 refresh indicator remains active while request unresolved',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE380')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      final gate = Completer<List<dynamic>?>();
      auth.timetableGate = gate;
      await tester.drag(find.byType(GridView), const Offset(0, 350));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(RefreshProgressIndicator), findsOneWidget);
      expect(auth.timetableCalls, 2);

      gate.complete([_row(day: _todayName(), code: 'CSE381')]);
      await tester.pumpAndSettle();
      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(find.text('CSE381'), findsOneWidget);
    });

    testWidgets('32 refresh indicator completes after failure', (tester) async {
      final auth = _FakeAuthService()
        ..timetable = [_row(day: _todayName(), code: 'CSE390')]
        ..makeups = [];
      await _pumpTimetable(tester, auth);

      auth.timetableFails = true;
      await tester.drag(find.byType(GridView), const Offset(0, 350));
      await tester.pumpAndSettle();

      expect(find.byType(RefreshProgressIndicator), findsNothing);
      expect(find.text('CSE390'), findsOneWidget);
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
    });
  });
}
