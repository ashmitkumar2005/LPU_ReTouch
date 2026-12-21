import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

const String kCampusUserId = 'SYN-USER';
const String kCampusToken = 'SYN-TOKEN';
const String kCampusDeviceId = 'flutter-syn-device';

ResponseBody jsonBody(Object? body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

ResponseBody textBody(String body, {int status = 200}) =>
    ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['text/plain'],
      },
    );

DioException dioFailure(RequestOptions options, DioExceptionType type) =>
    DioException(
      requestOptions: options,
      type: type,
      error: type.name,
    );

class RecordedRequest {
  final String method;
  final String url;
  final Object? data;

  const RecordedRequest(this.method, this.url, this.data);

  String get path => Uri.parse(url).path;

  Map<String, dynamic> get jsonBody {
    final value = data;
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String) {
      final decoded = jsonDecode(value);
      return Map<String, dynamic>.from(decoded as Map);
    }
    fail('Request body is not a JSON map: $value');
  }
}

class FakeCampusTransport implements HttpClientAdapter {
  final List<RecordedRequest> requests = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  FakeCampusTransport() {
    handler = defaultCampusHandler;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(
      RecordedRequest(options.method, options.uri.toString(), options.data),
    );
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<ResponseBody> defaultCampusHandler(RequestOptions options) async {
  final path = options.uri.path;
  if (path.contains('/GetDoctors')) {
    return jsonBody(<dynamic>[]);
  }
  if (path.contains('/GetDoctorData')) {
    return jsonBody([
      {
        'Day': 'Monday',
        'FromTime': '10:00',
        'ToTime': '10:30',
        'Name': 'Synthetic Slot',
      },
    ]);
  }
  if (path.contains('/GetScheduleAppointment')) {
    return jsonBody(<dynamic>[]);
  }
  if (path.contains('/GetVisitorPassCategory')) {
    return jsonBody([
      {
        'CategoryId': 'CAT-1',
        'CategoryName': 'Synthetic Category',
      },
    ]);
  }
  if (path.contains('/GetVisitorPassSubCategory')) {
    return jsonBody([
      {
        'SubCategoryId': 'SUB-1',
        'SubCategoryName': 'Synthetic Sub Category',
      },
    ]);
  }
  if (path.contains('/GetVisitorPassListing')) {
    return jsonBody(<dynamic>[]);
  }
  if (path.contains('/api/Mess/GetMeals')) {
    return jsonBody({'item1': <dynamic>[]});
  }
  if (path.contains('/api/Mess/Log')) {
    return jsonBody({'item1': <dynamic>[]});
  }
  if (path.contains('/api/Vendor/GetLaundryItem')) {
    return jsonBody({'item1': <dynamic>[]});
  }
  if (path.contains('/api/Vendor/StudentLaundryList')) {
    return jsonBody({'item1': <dynamic>[]});
  }
  if (path.contains('/GetVisitorPassListing')) {
    return jsonBody(<dynamic>[]);
  }
  return jsonBody({'success': true});
}

class CampusHarness {
  late Directory tempDir;
  late FakeCampusTransport transport;

  int countOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).length;

  List<RecordedRequest> requestsOf(String fragment) =>
      transport.requests.where((r) => r.url.contains(fragment)).toList();

  void install() {
    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('lpu_phase05b4_campus_');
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
        'lpu_userId': kCampusUserId,
        'lpu_token': kCampusToken,
        'lpu_deviceId': kCampusDeviceId,
        'lpu_user': jsonEncode({
          'StudentName': 'Synthetic Student',
          'Name': 'Synthetic Student',
        }),
      });
      await CacheService().set(
        'bearer_token',
        'Bearer SYN-JWT',
        ttl: CacheService.bearerTokenTTL,
      );

      // Empty fresh seeds let each screen's initial cached load resolve without
      // touching Hive inside the widget-test fake-async zone.
      await seedCache('doctors', <dynamic>[]);
      await seedCache('visitor_passes', <dynamic>[]);
      await seedCache('mess_meals', {'item1': <dynamic>[]});
      await seedCache('mess_log', {'item1': <dynamic>[]});
      await seedCache('laundry_items', {'item1': <dynamic>[]});
      await seedCache('laundry_records', <dynamic>[]);

      CacheService().debugWriteFault = CacheWriteFault.returnFalse;
      transport = FakeCampusTransport();
      AuthService().rawDio.httpClientAdapter = transport;
    });
  }

  /// Registers a widget test whose cache seeds are written in a nested setUp
  /// (outside the widget-test fake-async zone) before the screen is pumped.
  void widgetTest(
    String description,
    Map<String, dynamic> seeds,
    WidgetTesterCallback body,
  ) {
    group(description, () {
      setUp(() async {
        for (final entry in seeds.entries) {
          await seedCache(entry.key, entry.value);
        }
      });
      testWidgets(description, body);
    });
  }

  Future<void> seedCache(String name, dynamic value) async {
    final previousFault = CacheService().debugWriteFault;
    CacheService().debugWriteFault = null;
    try {
      final stored = await CacheService().set(
        'u:$kCampusUserId:$name',
        value,
        ttl: CacheService.generalTTL,
      );
      expect(stored, isTrue, reason: 'failed to seed cache "$name"');
    } finally {
      CacheService().debugWriteFault = previousFault;
    }
  }
}

void useLargeSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 120,
}) async {
  for (var i = 0; i < maxPumps && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(condition(), isTrue,
      reason: 'Condition was not met after $maxPumps pumps');
}

Future<void> settleFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Finder fieldByHint(String hint) => find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint,
    );

String textOfHint(WidgetTester tester, String hint) {
  final field = fieldByHint(hint);
  return tester.widget<TextField>(field).controller?.text ?? '';
}

Finder dialogButton(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(label),
    );

Future<void> enterHint(
  WidgetTester tester,
  String hint,
  String value,
) async {
  final field = fieldByHint(hint);
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.enterText(field, value);
  await tester.pump();
}

ButtonStyleButton buttonWithText<T extends ButtonStyleButton>(
  WidgetTester tester,
  String label,
) {
  final finder = find.widgetWithText(T, label);
  return tester.widget<T>(finder);
}
