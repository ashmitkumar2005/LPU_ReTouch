import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_touch/models/attendance_models.dart';
import 'package:lpu_touch/screens/attendance_detail_screen.dart';
import 'package:lpu_touch/screens/attendance_rectification_screen.dart';
import 'package:lpu_touch/screens/attendance_screen.dart';
import 'package:lpu_touch/screens/coming_soon_screen.dart';
import 'package:lpu_touch/screens/dashboard_screen.dart';
import 'package:lpu_touch/screens/feedback_screen.dart';
import 'package:lpu_touch/screens/quick_access_settings_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_fetch_result.dart';
import 'package:lpu_touch/services/cache_service.dart';
import 'package:lpu_touch/services/notification_service.dart';
import 'package:lpu_touch/utils/menu_router.dart';
import 'package:lpu_touch/widgets/liquid_search_overlay.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';
const String _quickAccessKey = 'custom_quick_access_v1';

ResponseBody _jsonBody(Object? body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _RecordedRequest {
  final String method;
  final String url;
  final Object? data;

  const _RecordedRequest(this.method, this.url, this.data);
}

class _FakeTransport implements HttpClientAdapter {
  final List<_RecordedRequest> requests = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  int countOf(String fragment) =>
      requests.where((r) => r.url.contains(fragment)).length;

  int countContaining(String lowerFragment) =>
      requests.where((r) => r.url.toLowerCase().contains(lowerFragment)).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(
      _RecordedRequest(options.method, options.uri.toString(), options.data),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _attendanceRow({
  String code = 'SYN101',
  String name = 'Synthetic Course',
  double percent = 82,
  double total = 82,
  String dutyLeave = '2',
}) =>
    {
      'CourseCode': code,
      'CourseName': name,
      'CourseType': 'Lecture',
      'Faculty': 'Synthetic Faculty',
      'Group': 'G1',
      'Section': 'K21',
      'Room': '26-505',
      'RollNumber': 'SYN-ROLL-1',
      'Last_Date': '2026-12-19',
      'DutyLeave': dutyLeave,
      'BatchYear': '2025',
      'Name': 'Syn Student',
      'Total_Perc': percent,
      'Total': total,
      'Total_Attd': 32,
      'Total_Delv': 40,
    };

Map<String, dynamic> _attendanceDetailRow({
  String code = 'P',
  String date = '2026-12-19',
  String blockReason = 'OK',
}) =>
    {
      'AttendanceCode': code,
      'AttendanceDate': date,
      'AttendanceType': 'Lecture',
      'AttendanceTime': '09:00 AM - 10:00 AM',
      'BlockReason': blockReason,
      'Name': 'Synthetic Faculty',
      'LoginName': 'SYN-FAC',
    };

AttendanceCourse _course({double percent = 82}) =>
    AttendanceCourse.fromJson(_attendanceRow(percent: percent));

List<Map<String, dynamic>> _syntheticMenus() => [
      {'MenuText': 'Announcements', 'RouteName': 'Announcement'},
      {'MenuText': 'Attendance', 'RouteName': 'Attendance'},
      {'MenuText': 'Appointments', 'RouteName': 'oms-appointment'},
      {'MenuText': 'Library', 'RouteName': 'Library'},
      {'MenuText': 'Exam Attendance', 'RouteName': 'ExamAttendance'},
      {'MenuText': 'Exam Tasks', 'RouteName': 'examination-tasks'},
      {'MenuText': 'Phone Directory', 'RouteName': 'call-directory'},
      {'MenuText': 'Continue Fee', 'RouteName': 'ContinueFee'},
      {
        'MenuText': 'Attendance Rectification',
        'RouteName': 'attendance-rectification'
      },
      {'MenuText': 'External', 'RouteName': 'OutAppBrowser'},
    ];

class _FakeAuthService implements AuthService {
  Map<String, dynamic>? user = {
    'ExtractedName': 'Synthetic Student',
    'RegNo': 'SYN-ROLL-1',
  };
  List<dynamic> menus = [];

  @override
  Future<Map<String, dynamic>?> getUser() async => user;

  @override
  Future<List<dynamic>> getMenus() async => menus;

  @override
  Future<List<dynamic>?> fetchTimetable({bool forceRefresh = false}) async =>
      [];

  @override
  Future<CacheFetchResult<List<dynamic>>?> fetchTimetableResult({
    bool forceRefresh = false,
  }) async =>
      const CacheFetchResult<List<dynamic>>([]);

  @override
  Future<List<dynamic>?> fetchMakeupAdjustments({
    bool forceRefresh = false,
  }) async =>
      [];

  @override
  Future<CacheFetchResult<List<dynamic>>?> fetchMakeupAdjustmentsResult({
    bool forceRefresh = false,
  }) async =>
      const CacheFetchResult<List<dynamic>>([]);

  @override
  Future<void> fetchProfile({bool forceRefresh = false}) async {}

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

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 150,
}) async {
  for (var i = 0; i < maxPumps && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> _setTallSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _triggerRefresh(WidgetTester tester) async {
  final indicator =
      tester.widget<RefreshIndicator>(find.byType(RefreshIndicator).first);
  // Do not await onRefresh() directly inside the fake-async widget zone: the
  // real Dio/Hive path needs pumps to advance its microtasks and timers.
  indicator.onRefresh().catchError((_) {});
  await tester.pump();
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pump(const Duration(milliseconds: 500));
}

Finder _visibleText(String text) => find.byWidgetPredicate(
      (w) => w is Text && w.data == text,
      description: 'Text("$text")',
    );

Finder _visibleTextContaining(String fragment) => find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').contains(fragment),
      description: 'Text containing "$fragment"',
    );

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late Future<ResponseBody> Function(RequestOptions options) baseHandler;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase05b2b_widget_');
    await CacheService().init(path: tempDir.path);
  });

  tearDownAll(() async {
    CacheService().debugResetClock();
    await CacheService().dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  setUp(() async {
    await CacheService().invalidateAll();
    CacheService().debugWriteFault = null;
    AuthService.resetForceLogout();
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': _userId,
      'lpu_token': _token,
      'lpu_deviceId': _deviceId,
    });
    await CacheService().set(
      'bearer_token',
      'Bearer SYN-JWT',
      ttl: CacheService.bearerTokenTTL,
    );
    // Avoid Hive disk writes inside widget-test fake-async zones; reads of
    // missing keys still fall through to the fake HTTP transport.
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;
    SharedPreferences.setMockInitialValues({});
    baseHandler = (options) async => _jsonBody([]);
    transport = _FakeTransport()..handler = baseHandler;
    AuthService().rawDio.httpClientAdapter = transport;
  });

  tearDown(() {
    CacheService().debugWriteFault = null;
  });

  group('Attendance eligibility widgets (29–30)', () {
    testWidgets(
        '29 AttendanceScreen shows view-only attendance, duty leave, refresh and no rectification entry or calls',
        (tester) async {
      await _setTallSurface(tester);
      var percent = 82.0;
      transport.handler = (options) async {
        if (options.uri.path.contains('/StudentAttendanceForServiceNew')) {
          return _jsonBody([
            _attendanceRow(percent: percent, total: percent),
          ]);
        }
        return _jsonBody([]);
      };

      await tester.pumpWidget(const MaterialApp(home: AttendanceScreen()));
      await tester.pump();
      await _pumpUntil(tester, () => find.text('SYN101').evaluate().isNotEmpty);
      expect(find.text('SYN101'), findsOneWidget);
      expect(find.text('Overall Attendance'), findsOneWidget);
      expect(find.text('82%'), findsWidgets);
      expect(find.textContaining('Duty Leave'), findsOneWidget);
      expect(find.byIcon(Icons.edit_calendar_rounded), findsNothing);
      expect(find.textContaining('Rectification'), findsNothing);
      expect(find.byType(AttendanceRectificationScreen), findsNothing);
      expect(transport.countOf('StudentAttendanceForServiceNew'), 1);
      expect(transport.countContaining('rectif'), 0);

      percent = 91.0;
      await _triggerRefresh(tester);
      await _pumpUntil(tester, () => find.text('91%').evaluate().isNotEmpty);
      expect(find.text('91%'), findsWidgets);
      expect(transport.countOf('StudentAttendanceForServiceNew'), 2);
      expect(transport.countContaining('rectif'), 0);
    });

    testWidgets(
        '30 AttendanceDetailScreen renders records/summary, refreshes and never requests rectification',
        (tester) async {
      await _setTallSurface(tester);
      transport.handler = (options) async {
        if (options.uri.path.contains('/StudentAttendanceDetailForService')) {
          return _jsonBody([
            _attendanceDetailRow(code: 'P', date: '2026-12-19'),
            _attendanceDetailRow(
              code: 'A',
              date: '2026-12-18',
              blockReason: 'Late',
            ),
          ]);
        }
        return _jsonBody([]);
      };

      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceDetailScreen(course: _course(percent: 82)),
        ),
      );
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.byType(RefreshIndicator).evaluate().isNotEmpty,
      );
      expect(find.text('Present'), findsOneWidget);
      expect(find.text('Absent'), findsOneWidget);
      expect(find.text('Percent'), findsOneWidget);
      expect(find.text('82%'), findsOneWidget);
      expect(find.textContaining('Block Reason : Late'), findsOneWidget);
      expect(
        find.textContaining('Faculty : Synthetic Faculty'),
        findsWidgets,
      );
      expect(transport.countOf('StudentAttendanceDetailForService'), 1);
      expect(transport.countContaining('rectif'), 0);

      await _triggerRefresh(tester);
      expect(transport.countOf('StudentAttendanceDetailForService'), 2);
      expect(transport.countContaining('rectif'), 0);
      expect(find.textContaining('Rectification'), findsNothing);
    });
  });

  group('Feedback eligibility widgets (31)', () {
    testWidgets(
        '31 FeedbackScreen shows student/conditional tabs and hides ODL categories with no ODL category request',
        (tester) async {
      await _setTallSurface(tester);
      transport.handler = (options) async {
        final path = options.uri.path;
        if (path.contains('/GetStudentFeedbackData')) {
          return _jsonBody({
            'Questions': [
              {
                'Id': 'Q1',
                'Question': 'Synthetic student question',
                'Type': 'Lecture'
              },
            ],
            'Schedule': [
              {
                'Id': 'S1',
                'CourseCode': 'SYN101',
                'FacultyLogin': 'SYN-FAC',
                'date': '2026-12-19',
                'AttendanceType': 'Lecture',
              },
            ],
          });
        }
        if (path.contains('/api/Student/GetGLFeedbackQues')) {
          return _jsonBody({
            'guestLectures': [
              {
                'id': 'GL1',
                'glName': 'Synthetic Guest Lecture',
                'description': 'Synthetic lecture description',
              },
            ],
            'feedbackQuestions': [
              {
                'pid': 'P1',
                'qno': '1',
                'controlType': 'R',
                'question': 'Synthetic GL question',
              },
            ],
          });
        }
        if (path.contains('/api/Student/SelectfeedbackCategory')) {
          return _jsonBody([
            {'Id': 'C1', 'Description': 'SYNTHETIC ODL CATEGORY'},
          ]);
        }
        if (path.contains('/api/LTFeedback/ListQuestions')) {
          return _jsonBody({
            'item1': [
              {'question': 'Synthetic LT question'},
            ],
          });
        }
        if (path.contains('/api/Student/GetQuestionCluesByReg')) {
          return _jsonBody({
            'item1': [
              {
                'clueID': 'TD1',
                'clue': 'Synthetic TD clue',
                'courseCode': 'SYN101',
                'section': 'K21',
                'coins': '5',
              },
            ],
          });
        }
        if (path.contains('/api/Student/GetSDCCourses')) {
          return _jsonBody({
            'item1': [
              {'courseCode': 'SYN101', 'courseName': 'Synthetic SDC course'},
            ],
          });
        }
        if (path.contains('/api/Student/GetQuestion')) {
          return _jsonBody({
            'item1': [
              {'pid': '100000', 'description': 'Synthetic SDC question'},
            ],
          });
        }
        if (path.contains('/api/Student/GetStudentRefDsr')) {
          return _jsonBody({
            'item1': [
              {
                'refNo': 'REF-1',
                'concernDept': 'Synthetic Dept',
              },
            ],
          });
        }
        return _jsonBody(<dynamic>[]);
      };

      await tester.pumpWidget(const MaterialApp(home: FeedbackScreen()));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Student Feedback').evaluate().isNotEmpty,
      );
      expect(_visibleText('Student Feedback'), findsOneWidget);
      expect(_visibleText('GL Feedback'), findsOneWidget);
      expect(_visibleText('Guest Lecture'), findsOneWidget);
      expect(
        _visibleTextContaining('1. Synthetic GL question'),
        findsOneWidget,
      );
      expect(_visibleText('Submit GL Feedback'), findsOneWidget);
      expect(_visibleText('Feedback Categories'), findsNothing);
      expect(_visibleText('SYNTHETIC ODL CATEGORY'), findsNothing);
      expect(_visibleTextContaining('ODL'), findsNothing);
      expect(_visibleText('Feedback by Reference'), findsOneWidget);
      expect(_visibleText('SDC / Skill Feedback'), findsOneWidget);
      expect(_visibleText('TD Clues'), findsOneWidget);
      expect(_visibleTextContaining('Synthetic TD clue'), findsOneWidget);
      expect(_visibleText('LT Feedback Questions'), findsOneWidget);
      expect(_visibleTextContaining('Synthetic LT question'), findsOneWidget);
      expect(transport.countOf('GetStudentFeedbackData'), 1);
      expect(transport.countOf('GetGLFeedbackQues'), 1);
      expect(transport.countOf('GetStudentRefDsr'), 1);
      expect(transport.countOf('GetSDCCourses'), 1);
      expect(transport.countOf('SelectfeedbackCategory'), 0);
    });
  });

  group('Dashboard, search and settings widgets (32–35)', () {
    testWidgets(
        '32 DashboardScreen filters hidden UMS and stale Quick Access entries non-destructively',
        (tester) async {
      await _setTallSurface(tester);
      final rawSelection = [
        'Attendance',
        'Exam Tasks',
        'Phone Directory',
        'Continue Fee',
        'Attendance Rectification',
        'Appointments',
        'Library',
        'Attendance',
        'Unknown Stale Feature',
      ];
      SharedPreferences.setMockInitialValues({
        _quickAccessKey: rawSelection,
      });
      final auth = _FakeAuthService()..menus = _syntheticMenus();
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            authService: auth,
            notificationService: _FakeNotificationService(),
          ),
        ),
      );
      await _pumpUntil(
        tester,
        () => find.text('Attendance').evaluate().isNotEmpty,
      );
      expect(find.text('Attendance'), findsOneWidget);
      expect(find.text('Appointments'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Exam Tasks'), findsNothing);
      expect(find.text('Phone Directory'), findsNothing);
      expect(find.text('Continue Fee'), findsNothing);
      expect(find.text('Attendance Rectification'), findsNothing);
      expect(find.text('Unknown Stale Feature'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_quickAccessKey), rawSelection);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        '33 LiquidSearchOverlay omits hidden menus from suggestions/results and selects visible entries',
        (tester) async {
      dynamic selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LiquidSearchOverlay(
                          origin: const Offset(100, 100),
                          menus: _syntheticMenus(),
                          onItemSelected: (item) => selected = item,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Search'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Search'));
      await tester.pumpAndSettle();

      // Empty query shows only eligible menus.
      expect(_visibleText('Attendance'), findsOneWidget);
      expect(_visibleText('Appointments'), findsOneWidget);
      expect(_visibleText('Exam Attendance'), findsOneWidget);
      expect(_visibleText('Exam Tasks'), findsNothing);
      expect(_visibleText('Phone Directory'), findsNothing);
      expect(_visibleText('Continue Fee'), findsNothing);
      expect(_visibleText('Attendance Rectification'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Exam');
      await tester.pump();
      expect(_visibleText('Exam Attendance'), findsOneWidget);
      expect(_visibleText('Exam Tasks'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Rectification');
      await tester.pump();
      expect(_visibleText('No results found'), findsOneWidget);
      expect(_visibleText('Attendance Rectification'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Appointments');
      await tester.pump();
      expect(_visibleText('Appointments'), findsOneWidget);
      await tester.tap(_visibleText('Appointments'));
      await tester.pumpAndSettle();
      expect(selected, isNotNull);
      expect(selected['RouteName'], 'oms-appointment');
    });

    testWidgets(
        '34 QuickAccessSettingsScreen hides hidden entries and persists sanitized toggles',
        (tester) async {
      await _setTallSurface(tester);
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': _userId,
        'lpu_token': _token,
        'lpu_deviceId': _deviceId,
        'lpu_menus': jsonEncode(_syntheticMenus()),
      });
      SharedPreferences.setMockInitialValues({
        _quickAccessKey: [
          'Library',
          'Exam Tasks',
          'Attendance',
          'Continue Fee',
          'Appointments',
          'Library',
        ],
      });
      await tester.pumpWidget(
        const MaterialApp(home: QuickAccessSettingsScreen()),
      );
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.textContaining('/ 8 pinned').evaluate().isNotEmpty,
      );
      expect(find.text('3 / 8 pinned'), findsOneWidget);
      await _pumpUntil(
        tester,
        () =>
            find.text('Transport').evaluate().isNotEmpty ||
            find.byType(ListView).evaluate().isNotEmpty,
      );

      // Hidden entries cannot be discovered through the settings search.
      for (final hidden in [
        'Continue Fee',
        'Phone Directory',
        'Rectification'
      ]) {
        await tester.enterText(find.byType(TextField), hidden);
        await tester.pump();
        expect(_visibleText(hidden), findsNothing, reason: hidden);
      }
      await tester.enterText(find.byType(TextField), 'Exam');
      await tester.pump();
      expect(_visibleText('Exam Attendance'), findsOneWidget);
      expect(_visibleText('Exam Tasks'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Transport');
      await tester.pump();
      await tester.tap(_visibleText('Transport'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('4 / 8 pinned'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_quickAccessKey);
      expect(saved,
          containsAll(['Library', 'Attendance', 'Appointments', 'Transport']));
      expect(saved, isNot(contains('Exam Tasks')));
      expect(saved, isNot(contains('Continue Fee')));
    });

    testWidgets(
        '35 QuickAccessSettingsScreen enforces the 8-pinned cap without writing hidden entries',
        (tester) async {
      await _setTallSurface(tester);
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': _userId,
        'lpu_token': _token,
        'lpu_deviceId': _deviceId,
        'lpu_menus': jsonEncode([
          ..._syntheticMenus(),
          {'MenuText': 'Result', 'RouteName': 'Result'},
          {'MenuText': 'Events', 'RouteName': 'Events'},
          {'MenuText': 'Time table', 'RouteName': 'TimeTable'},
          {'MenuText': 'View Marks', 'RouteName': 'ViewMarks'},
          {'MenuText': 'Fee Statement', 'RouteName': 'FeeStatement'},
          {'MenuText': 'Transport', 'RouteName': 'Transport'},
          {'MenuText': 'No Dues', 'RouteName': 'NoDues'},
        ]),
      });
      final eight = [
        'Attendance',
        'Appointments',
        'Result',
        'Events',
        'Time table',
        'View Marks',
        'Fee Statement',
        'No Dues',
      ];
      SharedPreferences.setMockInitialValues({_quickAccessKey: eight});
      await tester.pumpWidget(
        const MaterialApp(home: QuickAccessSettingsScreen()),
      );
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('8 / 8 pinned').evaluate().isNotEmpty,
      );
      expect(find.text('8 / 8 pinned'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Transport');
      await tester.pump();
      expect(_visibleText('Transport'), findsOneWidget);
      await tester.tap(_visibleText('Transport'));
      await tester.pump();
      expect(
        _visibleText('Max 8 items allowed for Quick Access'),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 300));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(_quickAccessKey), eight);
      expect(find.text('8 / 8 pinned'), findsOneWidget);
    });
  });

  group('Routing and regression widgets (36–37)', () {
    testWidgets(
        '36 MenuRouter.open no-ops hidden employee/ODL/rectification aliases and opens visible fallback',
        (tester) async {
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const Center(child: Text('Host'));
              },
            ),
          ),
        ),
      );

      for (final hidden in [
        'Attendance Rectification',
        'attendance-rectification',
        'Rectification',
        'Exam Tasks',
        'examination-tasks',
        'Phone Directory',
        'call-directory',
        'Continue Fee',
        'ContinueFee',
        'ODL Fee Payment',
        'GetDEContinueFee',
      ]) {
        MenuRouter.open(hostContext, hidden);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(AttendanceRectificationScreen), findsNothing);
        expect(find.byType(ComingSoonScreen), findsNothing);
        expect(find.text('Feature Coming Soon'), findsNothing);
        expect(find.text('Host'), findsOneWidget);
      }

      MenuRouter.open(hostContext, 'Future Lab Booking');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ComingSoonScreen), findsOneWidget);
      expect(
        _visibleTextContaining('Future Lab Booking is under development'),
        findsOneWidget,
      );
    });

    testWidgets(
        '37 hidden stale shortcuts stay blocked with zero network calls; visible student routes remain intact',
        (tester) async {
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const Center(child: Text('Host'));
              },
            ),
          ),
        ),
      );

      for (final alias in [
        'attendancerectification',
        'attendance rectification',
        'Attendance Rectification',
        'rectification',
        'call-directory',
        'odl-feepayment',
      ]) {
        expect(MenuRouter.screenFor(alias), isNull, reason: alias);
        await MenuRouter.open(hostContext, alias);
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(AttendanceRectificationScreen), findsNothing);
        expect(find.text('Host'), findsOneWidget);
      }
      await tester.pump();
      expect(transport.requests, isEmpty);
      expect(MenuRouter.screenFor('Attendance'), isA<AttendanceScreen>());
      expect(MenuRouter.screenFor('SeatingPlan'), isNotNull);
      expect(MenuRouter.screenFor('sittingplan'), isNotNull);
    });
  });
}
