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

// Synthetic widget tests for Phase 04B freshness indicators and stale schedule
// fallback rendering. No network, credentials or real student data are used.

String _todayName() => kWeekdays[DateTime.now().weekday - 1];

Map<String, dynamic> _row({
  required String day,
  required String code,
  String time = '09:00 AM - 10:00 AM',
}) =>
    {
      'AttendanceDay': day,
      'Day': kWeekdays.indexOf(day) + 1,
      'AttendanceTime': time,
      'Description': 'Lecture/C:$code /G:G1 /R:26-505',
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
  List<dynamic> menus = [];

  CacheFetchResult<List<dynamic>>? timetableResult;
  CacheFetchResult<List<dynamic>>? makeupResult;
  Future<CacheFetchResult<List<dynamic>>?> Function(bool forceRefresh)?
      onTimetable;
  Future<CacheFetchResult<List<dynamic>>?> Function(bool forceRefresh)?
      onMakeups;

  int timetableCalls = 0;
  int makeupCalls = 0;
  final List<bool> timetableForceFlags = [];
  final List<bool> makeupForceFlags = [];

  @override
  Future<CacheFetchResult<List<dynamic>>?> fetchTimetableResult({
    bool forceRefresh = false,
  }) async {
    timetableCalls++;
    timetableForceFlags.add(forceRefresh);
    final handler = onTimetable;
    if (handler != null) return handler(forceRefresh);
    return timetableResult;
  }

  @override
  Future<CacheFetchResult<List<dynamic>>?> fetchMakeupAdjustmentsResult({
    bool forceRefresh = false,
  }) async {
    makeupCalls++;
    makeupForceFlags.add(forceRefresh);
    final handler = onMakeups;
    if (handler != null) return handler(forceRefresh);
    return makeupResult;
  }

  @override
  Future<List<dynamic>?> fetchTimetable({bool forceRefresh = false}) async =>
      (await fetchTimetableResult(forceRefresh: forceRefresh))?.data;

  @override
  Future<List<dynamic>?> fetchMakeupAdjustments({
    bool forceRefresh = false,
  }) async =>
      (await fetchMakeupAdjustmentsResult(forceRefresh: forceRefresh))?.data;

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

Future<void> _pumpDashboard(WidgetTester tester, _FakeAuthService auth) async {
  await tester.pumpWidget(
    MaterialApp(
      home: DashboardScreen(
        authService: auth,
        notificationService: _FakeNotificationService(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpTimetable(WidgetTester tester, _FakeAuthService auth) async {
  await tester.pumpWidget(
    MaterialApp(home: TimetableScreen(authService: auth)),
  );
  await tester.pumpAndSettle();
}

Future<void> _triggerRefresh(WidgetTester tester) async {
  final indicator = tester.widget<RefreshIndicator>(
    find.byType(RefreshIndicator),
  );
  await indicator.onRefresh();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('dashboard freshness', () {
    testWidgets('retained stale timetable is shown with a labelled notice',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final auth = _FakeAuthService()
        ..timetableResult = CacheFetchResult<List<dynamic>>(
          [_row(day: _todayName(), code: 'CSE601')],
          isStale: true,
          writtenAt: writtenAt,
        )
        ..makeupResult = const CacheFetchResult<List<dynamic>>([]);

      await _pumpDashboard(tester, auth);

      expect(find.text('CSE601'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsNothing);
      expect(find.text('Timetable unavailable'), findsNothing);
      expect(auth.timetableForceFlags, [false]);
      expect(auth.makeupForceFlags, [false]);
    });

    testWidgets('stale empty timetable is labelled as saved, not unavailable',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final auth = _FakeAuthService()
        ..timetableResult = CacheFetchResult<List<dynamic>>(
          const <dynamic>[],
          isStale: true,
          writtenAt: writtenAt,
        )
        ..makeupResult = const CacheFetchResult<List<dynamic>>([]);

      await _pumpDashboard(tester, auth);

      expect(find.text('No classes today'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);
    });

    testWidgets('stale makeup-only schedule is labelled and visible',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final auth = _FakeAuthService()
        ..timetableResult = null
        ..makeupResult = CacheFetchResult<List<dynamic>>(
          [_makeup(code: 'CSE602', date: DateTime.now())],
          isStale: true,
          writtenAt: writtenAt,
        );

      await _pumpDashboard(tester, auth);

      expect(find.text('CSE602'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);
    });

    testWidgets('fresh schedule has no offline/saved notice', (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final auth = _FakeAuthService()
        ..timetableResult = CacheFetchResult<List<dynamic>>(
          [_row(day: _todayName(), code: 'CSE603')],
        )
        ..makeupResult = const CacheFetchResult<List<dynamic>>([]);

      await _pumpDashboard(tester, auth);

      expect(find.text('CSE603'), findsOneWidget);
      expect(find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
          findsNothing);
      expect(find.byType(ScheduleNotice), findsNothing);
    });

    testWidgets('no cached schedule on failure shows unavailable without stale notice',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableResult = null
        ..makeupResult = null;

      await _pumpDashboard(tester, auth);

      expect(find.text('Timetable unavailable'), findsOneWidget);
      expect(find.textContaining('Showing saved schedule'), findsNothing);
    });

    testWidgets('failed manual refresh preserves stale data and labels both',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final staleResult = CacheFetchResult<List<dynamic>>(
        [_row(day: _todayName(), code: 'CSE604')],
        isStale: true,
        writtenAt: writtenAt,
      );
      final auth = _FakeAuthService()
        ..timetableResult = staleResult
        ..makeupResult = const CacheFetchResult<List<dynamic>>([])
        ..onTimetable = (forceRefresh) async =>
            forceRefresh ? null : staleResult;

      await _pumpDashboard(tester, auth);
      expect(find.text('CSE604'), findsOneWidget);
      expect(auth.timetableForceFlags, [false]);

      await _triggerRefresh(tester);

      expect(auth.timetableForceFlags, [false, true]);
      expect(find.text('CSE604'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
    });
  });

  group('timetable freshness', () {
    testWidgets('retained stale timetable day is shown with a labelled notice',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final auth = _FakeAuthService()
        ..timetableResult = CacheFetchResult<List<dynamic>>(
          [_row(day: _todayName(), code: 'CSE611')],
          isStale: true,
          writtenAt: writtenAt,
        )
        ..makeupResult = const CacheFetchResult<List<dynamic>>([]);

      await _pumpTimetable(tester, auth);

      expect(find.text('CSE611'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text('Timetable unavailable'), findsNothing);
    });

    testWidgets('stale makeup-only timetable is labelled and visible',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final auth = _FakeAuthService()
        ..timetableResult = null
        ..makeupResult = CacheFetchResult<List<dynamic>>(
          [_makeup(code: 'CSE612', date: DateTime.now())],
          isStale: true,
          writtenAt: writtenAt,
        );

      await _pumpTimetable(tester, auth);

      expect(find.text('CSE612'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text(ScheduleNotice.timetableUnavailableMessage),
          findsOneWidget);
    });

    testWidgets('fresh timetable has no saved-schedule notice', (tester) async {
      final auth = _FakeAuthService()
        ..timetableResult = CacheFetchResult<List<dynamic>>(
          [_row(day: _todayName(), code: 'CSE613')],
        )
        ..makeupResult = const CacheFetchResult<List<dynamic>>([]);

      await _pumpTimetable(tester, auth);

      expect(find.text('CSE613'), findsOneWidget);
      expect(find.byType(ScheduleNotice), findsNothing);
    });

    testWidgets('failed manual refresh keeps stale schedule and notices',
        (tester) async {
      final writtenAt = DateTime(2026, 12, 21, 10, 30);
      final staleResult = CacheFetchResult<List<dynamic>>(
        [_row(day: _todayName(), code: 'CSE614')],
        isStale: true,
        writtenAt: writtenAt,
      );
      final auth = _FakeAuthService()
        ..timetableResult = staleResult
        ..makeupResult = const CacheFetchResult<List<dynamic>>([])
        ..onTimetable = (forceRefresh) async =>
            forceRefresh ? null : staleResult;

      await _pumpTimetable(tester, auth);
      expect(find.text('CSE614'), findsOneWidget);

      await _triggerRefresh(tester);

      expect(auth.timetableForceFlags, [false, true]);
      expect(find.text('CSE614'), findsOneWidget);
      expect(
        find.text(ScheduleNotice.staleScheduleMessage(writtenAt)),
        findsOneWidget,
      );
      expect(find.text(ScheduleNotice.refreshFailedMessage), findsOneWidget);
    });

    testWidgets('unavailable timetable with no stale data shows retry state',
        (tester) async {
      final auth = _FakeAuthService()
        ..timetableResult = null
        ..makeupResult = null;

      await _pumpTimetable(tester, auth);

      expect(find.text('Timetable unavailable'), findsOneWidget);
      expect(find.textContaining('Showing saved schedule'), findsNothing);
    });
  });

  testWidgets('stale notice message includes the saved timestamp', (tester) async {
    final writtenAt = DateTime(2026, 12, 21, 10, 30);
    final message = ScheduleNotice.staleScheduleMessage(writtenAt);
    expect(message, contains('21/12 10:30'));
    expect(message, contains('saved schedule'));
    expect(message, contains('Pull down to refresh'));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ScheduleNotice(message: message)),
      ),
    );
    expect(find.text(message), findsOneWidget);
  });
}
