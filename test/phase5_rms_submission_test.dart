import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/engagement/engagement_submission.dart';
import 'package:lpu_touch/screens/rms_screen.dart';
import 'package:lpu_touch/services/auth_service.dart';
import 'package:lpu_touch/services/cache_service.dart';

const String _userId = 'SYN-USER';
const String _token = 'SYN-TOKEN';
const String _deviceId = 'flutter-syn-device';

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

  Object? get decodedBody {
    final raw = data;
    if (raw is String) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return raw;
      }
    }
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return raw;
  }
}

class _FakeTransport implements HttpClientAdapter {
  final List<_RecordedRequest> requests = [];
  late Future<ResponseBody> Function(RequestOptions options) handler;

  int countOf(String fragment) =>
      requests.where((r) => r.url.contains(fragment)).length;

  List<_RecordedRequest> requestsOf(String fragment) =>
      requests.where((r) => r.url.contains(fragment)).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(_RecordedRequest(
      options.method,
      options.uri.toString(),
      options.data,
    ));
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 200,
}) async {
  for (var i = 0; i < maxPumps && !condition(); i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> _pumpDialogOpen(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 12 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -250));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(finder);
}

void main() {
  late Directory tempDir;
  late _FakeTransport transport;
  late Future<ResponseBody> Function(RequestOptions) createHandler;
  late Future<ResponseBody> Function(RequestOptions) ratingHandler;
  late List<Map<String, dynamic>> historyRows;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('lpu_phase5_rms_');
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
    CacheService().debugWriteFault = CacheWriteFault.returnFalse;

    historyRows = [
      {
        'Id': 'HIST1',
        'Subject': 'Synthetic history entry',
        'Remarks': 'Synthetic'
      }
    ];
    createHandler =
        (_) async => _jsonBody({'status': true, 'message': 'Request created'});
    ratingHandler =
        (_) async => _jsonBody({'status': true, 'message': 'Rating saved'});

    transport = _FakeTransport();
    transport.handler = (options) async {
      final path = options.uri.path;
      if (path.contains('RMSMtsInsertMessage')) return createHandler(options);
      if (path.contains('SaveRating')) return ratingHandler(options);
      if (path.contains('GetRMSViewResponseForService')) {
        return _jsonBody({
          'item1': [
            {
              'Id': 'MSG1',
              'Subject': 'Synthetic Request',
              'Description': 'Synthetic request description',
              'Remarks': '',
              'OrginDate': '2026-12-21',
            }
          ]
        });
      }
      if (path.contains('GetRMSByUserId')) return _jsonBody(historyRows);
      if (path.contains('RMSMasterCategory')) {
        return _jsonBody({
          'item1': [
            {'Id': 'CAT1', 'Name': 'Electrical'},
            {'Id': 'CAT2', 'Name': 'Plumbing'},
          ]
        });
      }
      if (path.contains('GetRMSCategories')) {
        return _jsonBody({
          'item1': [
            {'Id': 'CAT1', 'Name': 'Electrical'}
          ]
        });
      }
      if (path.contains('RMSSubCategoryAll')) {
        final id = options.uri.queryParameters['categoryid'];
        return _jsonBody({
          'item1': [
            {
              'Id': id == 'CAT2' ? 'SUB2' : 'SUB1',
              'Name': id == 'CAT2' ? 'Leak' : 'Fan',
            }
          ]
        });
      }
      if (path.contains('RMSGetRooms')) {
        return _jsonBody({
          'item1': [
            {'RoomNo': 'R1'}
          ]
        });
      }
      if (path.contains('LowRatingReasons')) {
        return _jsonBody({
          'item1': [
            {'Reason': 'Too slow'},
            {'Reason': 'Other'},
          ]
        });
      }
      return _jsonBody(<dynamic>[]);
    };
    AuthService().rawDio.httpClientAdapter = transport;
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(home: RmsScreen()));
    await tester.pump();
    await _pumpUntil(
      tester,
      () => find.text('Synthetic Request').evaluate().isNotEmpty,
    );
  }

  Future<void> openNewRequestSheet(WidgetTester tester) async {
    await _tapVisible(tester, find.text('New RMS Request'));
    await _pumpDialogOpen(tester);
    await _pumpUntil(
      tester,
      () => find.text('Message Type *').evaluate().isNotEmpty,
    );
  }

  Future<void> fillNewRequestForm(WidgetTester tester) async {
    await tester.enterText(
        find.widgetWithText(TextField, 'Message Type *'), 'Complaint');
    await tester.enterText(
        find.widgetWithText(TextField, 'Subject *'), 'Synthetic subject');
    await tester.enterText(find.widgetWithText(TextField, 'Description *'),
        'Synthetic description');
    await tester.enterText(
        find.widgetWithText(TextField, 'Contact No *'), '0000000000');
    await tester.enterText(find.widgetWithText(TextField, 'Block'), 'B1');
    await tester.enterText(find.widgetWithText(TextField, 'Room No'), 'R1');

    final dropdowns = find.byType(DropdownButtonFormField<String>);
    await tester.tap(dropdowns.first);
    await _pumpDialogOpen(tester);
    await _tapVisible(tester, find.text('Electrical').last);
    await _pumpDialogOpen(tester);
    await _pumpUntil(
      tester,
      () => find.text('Fan').evaluate().isNotEmpty,
    );
    await _tapVisible(
        tester, find.byType(DropdownButtonFormField<String>).last);
    await _pumpDialogOpen(tester);
    await _tapVisible(tester, find.text('Fan').last);
    await _pumpDialogOpen(tester);
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'High'));
    await tester.pump();
  }

  group('RMS request creation safety', () {
    testWidgets(
        'validation blocks dispatch; uncertain response preserves drafts and history recovery requires deliberate confirmation',
        (tester) async {
      final postCompleter = Completer<ResponseBody>();
      var createCalls = 0;
      createHandler = (options) {
        createCalls++;
        if (createCalls == 1) return postCompleter.future;
        return Future.value(
            _jsonBody({'status': true, 'message': 'Request created'}));
      };

      await pumpScreen(tester);
      await openNewRequestSheet(tester);

      // Empty form is rejected locally without dispatch.
      await _tapVisible(tester, find.text('Submit Request'));
      await tester.pump();
      expect(find.text('Please fill in all required fields.'), findsOneWidget);
      expect(transport.countOf('RMSMtsInsertMessage'), 0);

      // Scroll the sheet back to the first fields before filling the form.
      await tester.drag(find.byType(ListView).last, const Offset(0, 1200));
      await tester.pump(const Duration(milliseconds: 100));
      await fillNewRequestForm(tester);
      await _tapVisible(tester, find.text('Submit Request'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('RMSMtsInsertMessage') == 1,
      );
      final firstBody = transport
          .requestsOf('RMSMtsInsertMessage')
          .single
          .decodedBody as Map<String, dynamic>;
      expect(firstBody['messagetype'], 'Complaint');
      expect(firstBody['subject'], 'Synthetic subject');
      expect(firstBody['description'], 'Synthetic description');
      expect(firstBody['contactno'], '0000000000');
      expect(firstBody['categoryid'], 'CAT1');
      expect(firstBody['catsubcatId'], 'SUB1');
      expect(firstBody['block'], 'B1');
      expect(firstBody['roomno'], 'R1');
      expect(firstBody['priority'], 'H');

      final historyBefore = transport.countOf('GetRMSByUserId');
      // Uncertain message-only response must not pop the sheet or clear drafts.
      postCompleter.complete(_jsonBody({'message': 'Saved successfully'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kRmsUncertainMessage).evaluate().isNotEmpty,
      );
      expect(find.text('Submit Request'), findsOneWidget);
      expect(find.text('Synthetic subject'), findsOneWidget);
      expect(find.text('Synthetic description'), findsOneWidget);
      expect(transport.countOf('RMSMtsInsertMessage'), 1);

      // Retry requires deliberate confirmation; history is read-only evidence.
      await _tapVisible(tester, find.text('Submit Request'));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Check history'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Request history').evaluate().isNotEmpty,
      );
      expect(transport.countOf('GetRMSByUserId'), greaterThan(historyBefore));
      expect(find.text('Synthetic history entry'), findsWidgets);
      expect(transport.countOf('RMSMtsInsertMessage'), 1);

      await tester.tap(find.widgetWithText(TextButton, 'Close'));
      await tester.pump();
      await _pumpDialogOpen(tester);
      // The confirmation is presented again after history; cancel is safe.
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pump();
      await _pumpDialogOpen(tester);
      expect(transport.countOf('RMSMtsInsertMessage'), 1);
      expect(find.text('Synthetic subject'), findsOneWidget);

      await _tapVisible(tester, find.text('Submit Request'));
      await _pumpDialogOpen(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => transport.countOf('RMSMtsInsertMessage') == 2,
      );
      await _pumpUntil(
        tester,
        () => find.text('Request created').evaluate().isNotEmpty,
      );
      expect(transport.countOf('RMSMtsInsertMessage'), 2);
      expect(find.text('Message Type *'), findsNothing);
      expect(find.text('Submit Request'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('stale subcategory response cannot overwrite newer category',
        (tester) async {
      final cat1Sub = Completer<ResponseBody>();
      transport.handler = (options) async {
        final path = options.uri.path;
        if (path.contains('RMSMtsInsertMessage')) return createHandler(options);
        if (path.contains('GetRMSViewResponseForService')) {
          return _jsonBody({
            'item1': [
              {'Id': 'MSG1', 'Subject': 'Synthetic Request'}
            ]
          });
        }
        if (path.contains('RMSMasterCategory')) {
          return _jsonBody({
            'item1': [
              {'Id': 'CAT1', 'Name': 'Electrical'},
              {'Id': 'CAT2', 'Name': 'Plumbing'},
            ]
          });
        }
        if (path.contains('RMSSubCategoryAll')) {
          final id = options.uri.queryParameters['categoryid'];
          if (id == 'CAT1') return cat1Sub.future;
          return _jsonBody({
            'item1': [
              {'Id': 'SUB2', 'Name': 'Leak'}
            ]
          });
        }
        if (path.contains('LowRatingReasons')) {
          return _jsonBody({
            'item1': [
              {'Reason': 'Too slow'}
            ]
          });
        }
        return _jsonBody(<dynamic>[]);
      };

      await pumpScreen(tester);
      await openNewRequestSheet(tester);

      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).first);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.text('Electrical').last);
      await _pumpDialogOpen(tester);
      // Switch to the second category while CAT1's request is still pending.
      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).first);
      await _pumpDialogOpen(tester);
      await _tapVisible(tester, find.text('Plumbing').last);
      await _pumpDialogOpen(tester);
      await _pumpUntil(
        tester,
        () => find.text('Leak').evaluate().isNotEmpty,
      );
      cat1Sub.complete(_jsonBody({
        'item1': [
          {'Id': 'SUB1', 'Name': 'Fan'}
        ]
      }));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Stale CAT1 subcategory must not replace the newer CAT2 list.
      await _tapVisible(
          tester, find.byType(DropdownButtonFormField<String>).last);
      await _pumpDialogOpen(tester);
      expect(find.text('Leak'), findsWidgets);
      expect(find.text('Fan'), findsNothing);
    });
  });

  group('RMS rating safety', () {
    testWidgets(
        'low-rating Other validation, delayed duplicate taps, preserved draft and confirmed resubmission',
        (tester) async {
      final pending = Completer<ResponseBody>();
      var ratingCalls = 0;
      ratingHandler = (options) {
        ratingCalls++;
        if (ratingCalls == 1) return pending.future;
        return Future.value(
            _jsonBody({'status': true, 'message': 'Rating saved'}));
      };

      await pumpScreen(tester);
      await _tapVisible(tester, find.text('Rate / Feedback'));
      await _pumpDialogOpen(tester);
      await _pumpUntil(
        tester,
        () => find.text('Rate Request #MSG1').evaluate().isNotEmpty,
      );

      await tester.tap(find.widgetWithText(ChoiceChip, '1').first);
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text('Other').evaluate().isNotEmpty,
      );
      await _tapVisible(tester, find.text('Other').last);
      await tester.pump();

      // Selecting Other requires non-empty free text (legacy empty-value bug).
      await _tapVisible(tester, find.text('Submit Rating'));
      await tester.pump();
      expect(find.text('Please enter a reason for Other.'), findsOneWidget);
      expect(transport.countOf('SaveRating'), 0);

      await tester.enterText(
          find.widgetWithText(TextField, 'Other reason'), 'Synthetic custom');
      await tester.enterText(
          find.widgetWithText(TextField, 'Remarks / suggestions'),
          'Synthetic remarks');

      // Two rapid taps with a pending request dispatch only once.
      await tester.ensureVisible(find.text('Submit Rating'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Submit Rating'));
      await tester.tap(find.text('Submit Rating'));
      await tester.pump();
      await _pumpUntil(tester, () => transport.countOf('SaveRating') == 1);
      expect(transport.countOf('SaveRating'), 1);

      pending.complete(_jsonBody({'message': 'Saved successfully'}));
      await tester.pump();
      await _pumpUntil(
        tester,
        () => find.text(kRmsRatingUncertainMessage).evaluate().isNotEmpty,
      );
      expect(find.text('Rate Request #MSG1'), findsOneWidget);
      expect(find.text('Synthetic custom'), findsOneWidget);
      expect(find.text('Synthetic remarks'), findsOneWidget);

      // Cancel resubmission keeps the form intact and sends nothing further.
      await _tapVisible(tester, find.text('Submit Rating'));
      await _pumpDialogOpen(tester);
      expect(find.text('Previous submission unconfirmed'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pump();
      await _pumpDialogOpen(tester);
      expect(transport.countOf('SaveRating'), 1);

      await _tapVisible(tester, find.text('Submit Rating'));
      await _pumpDialogOpen(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Submit anyway'));
      await tester.pump();
      await _pumpUntil(tester, () => transport.countOf('SaveRating') == 2);
      await _pumpUntil(
        tester,
        () => find.text('Rating saved').evaluate().isNotEmpty,
      );
      final requests = transport.requestsOf('SaveRating');
      expect(requests, hasLength(2));
      expect(requests.last.decodedBody, {
        'messageId': 'MSG1',
        'rating': '1',
        'lowReason': 'Synthetic custom',
        'remarks': 'Synthetic remarks',
      });
      expect(find.text('Rate Request #MSG1'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('rating sheet open is deduplicated on rapid taps',
        (tester) async {
      await pumpScreen(tester);
      final reasonsBefore = transport.countOf('LowRatingReasons');
      await tester.ensureVisible(find.text('Rate / Feedback'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text('Rate / Feedback'));
      // The first tap pushes the modal route before the second can activate
      // the underlying button; the synchronous sheet guard also blocks
      // programmatic re-entry.
      await tester.tap(find.text('Rate / Feedback'), warnIfMissed: false);
      await _pumpDialogOpen(tester);
      await _pumpUntil(
        tester,
        () => find.text('Rate Request #MSG1').evaluate().isNotEmpty,
      );
      expect(find.text('Rate Request #MSG1'), findsOneWidget);
      expect(transport.countOf('LowRatingReasons'), reasonsBefore);
    });
  });
}
