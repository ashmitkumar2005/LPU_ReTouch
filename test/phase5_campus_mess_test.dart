import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/campus/campus_submission_support.dart';
import 'package:lpu_touch/screens/mess_laundry_screen.dart';
import 'package:lpu_touch/services/cache_service.dart';

import 'phase5_campus_harness.dart';

void main() {
  final harness = CampusHarness();
  harness.install();

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: MessLaundryScreen()));
    await pumpUntil(
      tester,
      () => find.text('Mark Meal').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
  }

  Future<void> tapSubmitMess(WidgetTester tester) async {
    final button = find.widgetWithText(ElevatedButton, 'Submit');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleFrames(tester);
  }

  harness.widgetTest(
    'mess scan sends documented payload, confirms only documented row evidence and failed history refresh never resends',
    {'mess_log': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) async {
        final path = options.uri.path;
        if (path.contains('/api/Mess/MessResponseQR')) {
          return jsonBody({
            'item1': [
              {
                'mealDate': '2026-12-21',
                'mealTime': '13:00',
                'studentName': 'Synthetic Student',
                'privateMealId': 'SYN-MEAL-ID',
              },
            ],
            'rawSecret': 'never-render',
          });
        }
        if (path.contains('/api/Mess/Log')) {
          return jsonBody({'error': 'refresh failed'}, status: 500);
        }
        return defaultCampusHandler(options);
      };
      await pumpScreen(tester);
      await tester.tap(find.text('Dinner'));
      await tester.pump();
      await enterHint(tester, 'Mess name / QR value', '  SYN-RAW-QR-ALPHA  ');
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 1,
      );
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.messSuccess)
            .evaluate()
            .isNotEmpty,
      );
      await pumpUntil(tester, () => harness.countOf('/api/Mess/Log') == 1);
      await settleFrames(tester);

      final sent = harness.requestsOf('/api/Mess/MessResponseQR').single;
      expect(sent.method, 'POST');
      expect(sent.jsonBody, {
        'MealName': 'Dinner',
        'MessName': 'SYN-RAW-QR-ALPHA',
        'DeviceId': kCampusDeviceId,
      });
      expect(find.text(CampusSubmissionMessages.messSuccess), findsWidgets);
      expect(find.textContaining('Synthetic Student'), findsNothing);
      expect(find.textContaining('2026-12-21'), findsNothing);
      expect(find.textContaining('13:00'), findsNothing);
      expect(find.textContaining('SYN-MEAL-ID'), findsNothing);
      expect(find.textContaining('never-render'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
    },
  );

  harness.widgetTest(
    'empty mess scan is rejected locally with zero requests',
    {'mess_log': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => find.text('Enter the mess name / QR value.')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 0);
      expect(harness.countOf('/api/Mess/Log'), 0);
      expect(find.widgetWithText(ElevatedButton, 'Submit'), findsOneWidget);
    },
  );

  harness.widgetTest(
    'mess repeated callbacks dispatch once and confirmed rejection preserves scan input',
    {'mess_log': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await enterHint(tester, 'Mess name / QR value', 'SYN-SCAN-ONE');

      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/api/Mess/MessResponseQR')) {
          return gate.future;
        }
        return defaultCampusHandler(options);
      };

      final submit = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Submit'),
      );
      submit.onPressed!.call();
      submit.onPressed!.call();
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 1,
      );
      await tester.pump();
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(find.widgetWithText(ElevatedButton, 'Submit'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      // Editing the field while pending cannot mutate the dispatched payload.
      await enterHint(tester, 'Mess name / QR value', 'SYN-SCAN-EDITED');
      final sent = harness.requestsOf('/api/Mess/MessResponseQR').single;
      expect(sent.jsonBody['MessName'], 'SYN-SCAN-ONE');

      gate.complete(jsonBody({'success': false}));
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.messRejection)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(textOfHint(tester, 'Mess name / QR value'), 'SYN-SCAN-EDITED');
      expect(find.widgetWithText(ElevatedButton, 'Submit'), findsOneWidget);
      expect(find.text('Previous scan unconfirmed'), findsNothing);
      expect(find.text(CampusSubmissionMessages.messSuccess), findsNothing);
    },
  );

  harness.widgetTest(
    'uncertain mess scan warns per same scan, supports read-only history and allows future scans without permanent suppression',
    {'mess_log': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('/api/Mess/MessResponseQR')) {
          final data = options.data;
          final messName = data is Map
              ? (data['MessName'] ?? '').toString()
              : '';
          if (messName == 'SYN-RAW-QR-ALPHA') {
            return Future<ResponseBody>.error(
              dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
          return Future<ResponseBody>.value(jsonBody({
            'item1': [
              {'mealDate': '2026-12-21', 'mealTime': '13:00'},
            ],
          }));
        }
        return defaultCampusHandler(options);
      };
      await pumpScreen(tester);
      await enterHint(tester, 'Mess name / QR value', 'SYN-RAW-QR-ALPHA');
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.messUncertain)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(textOfHint(tester, 'Mess name / QR value'), 'SYN-RAW-QR-ALPHA');
      expect(find.textContaining('DioException'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);

      // Same-scan retry requires an explicit choice; Cancel sends nothing.
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => find.text('Previous scan unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Cancel'));
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(find.text('Previous scan unconfirmed'), findsNothing);

      // Check mess history is read-only and keeps the original scan value.
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => find.text('Previous scan unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Check mess history'));
      await pumpUntil(tester, () => harness.countOf('/api/Mess/Log') == 1);
      await pumpUntil(
        tester,
        () => find.textContaining('Mess history refreshed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(textOfHint(tester, 'Mess name / QR value'), 'SYN-RAW-QR-ALPHA');

      // "Scan anyway" is a deliberate new same-scan request.
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => find.text('Previous scan unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Scan anyway'));
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 2,
      );
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.messUncertain)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 2);

      // A different scan while still uncertain is not treated as duplicate.
      await enterHint(tester, 'Mess name / QR value', 'SYN-RAW-QR-BETA');
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 3,
      );
      expect(find.text('Previous scan unconfirmed'), findsNothing);
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.messSuccess)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 3);

      // After confirmed success, scanning again is allowed and not suppressed.
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 4,
      );
      expect(find.text('Previous scan unconfirmed'), findsNothing);
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 4);
    },
  );

  harness.widgetTest(
    'mess pre-dispatch missing token sends zero requests and safe retry is not duplicate-scoped',
    {'mess_log': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await enterHint(tester, 'Mess name / QR value', 'SYN-SCAN-PRE');
      CacheService().debugWriteFault = null;
      await tester.runAsync(() async {
        await CacheService().invalidate('bearer_token');
      });
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;
      harness.transport.handler = (options) async {
        if (options.uri.path.contains('/api/Mess/MessResponseQR')) {
          return jsonBody({
            'item1': [
              {'mealDate': '2026-12-21', 'mealTime': '13:00'},
            ],
          });
        }
        return defaultCampusHandler(options);
      };

      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.signInAgain)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 0);
      expect(textOfHint(tester, 'Mess name / QR value'), 'SYN-SCAN-PRE');
      expect(find.text('Previous scan unconfirmed'), findsNothing);

      CacheService().debugWriteFault = null;
      await tester.runAsync(() async {
        await CacheService().set(
          'bearer_token',
          'Bearer SYN-JWT',
          ttl: CacheService.bearerTokenTTL,
        );
      });
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;

      await tapSubmitMess(tester);
      expect(find.text('Previous scan unconfirmed'), findsNothing);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 1,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(find.text(CampusSubmissionMessages.messSuccess), findsWidgets);
    },
  );

  harness.widgetTest(
    'mess pending submission is disposal-safe and never replays',
    {'mess_log': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await enterHint(tester, 'Mess name / QR value', 'SYN-SCAN-LIFE');
      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/api/Mess/MessResponseQR')) {
          return gate.future;
        }
        return defaultCampusHandler(options);
      };
      await tapSubmitMess(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Mess/MessResponseQR') == 1,
      );

      // Rebuilding while pending preserves the guard and adds no request.
      await tester.pumpWidget(const MaterialApp(home: MessLaundryScreen()));
      await tester.pump();
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(find.widgetWithText(ElevatedButton, 'Submit'), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('gone'))),
      );
      await tester.pump();
      gate.complete(jsonBody({
        'item1': [
          {'mealDate': '2026-12-21', 'mealTime': '13:00'},
        ],
      }));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(harness.countOf('/api/Mess/MessResponseQR'), 1);
      expect(find.text('gone'), findsOneWidget);
    },
  );
}
