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

  Future<void> openLaundryTab(WidgetTester tester) async {
    await tester.tap(find.text('Laundry'));
    await tester.pumpAndSettle();
    await pumpUntil(
      tester,
      () => find.text('New Laundry').evaluate().isNotEmpty,
    );
  }

  Future<void> openNewLaundry(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ElevatedButton, 'New Laundry'));
    await pumpUntil(
      tester,
      () => find.text('Submit Laundry').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
  }

  Finder qtyFields() => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Qty',
      );

  Future<void> enterQty(
    WidgetTester tester,
    int index,
    String value,
  ) async {
    final field = qtyFields().at(index);
    await tester.ensureVisible(field);
    await tester.pump();
    await tester.enterText(field, value);
    await tester.pump();
  }

  Future<void> tapSubmitLaundry(WidgetTester tester) async {
    final button = find.widgetWithText(ElevatedButton, 'Submit Laundry');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleFrames(tester);
  }

  Future<void> tapCancelLaundry(WidgetTester tester, {int index = 0}) async {
    final button = find.widgetWithText(TextButton, 'Cancel laundry').at(index);
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleFrames(tester);
  }

  Map<String, dynamic> laundryItem(String id, String name) => {
        'id': id,
        'name': name,
      };

  Map<String, dynamic> laundryRecord(
    String id,
    String token, {
    String status = 'Pending',
  }) =>
      {
        'Id': id,
        'name': 'Synthetic Laundry $id',
        'hostel': 'Synthetic Hostel',
        'totalItems': '3',
        'laundryDate': '2026-12-21',
        'tokenNo': token,
        'status': status,
      };

  harness.widgetTest(
    'laundry save sends snapshot payload with trimmed positive quantities and confirmed qrCodeString closes sheet',
    {
      'laundry_items': [
        laundryItem('ITEM-1', 'Synthetic Shirt'),
        laundryItem('ITEM-2', 'Synthetic Pants'),
      ],
      'laundry_records': <dynamic>[],
    },
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) async {
        final path = options.uri.path;
        if (path.contains('/api/Vendor/SaveLaundry')) {
          return jsonBody({
            'item1': [
              {
                'qrCodeString': 'SYN-QR-SECRET-VALUE',
                'message': 'Generated',
              },
            ],
          });
        }
        if (path.contains('/api/Vendor/GetLaundryItem')) {
          return jsonBody({'item1': <dynamic>[]});
        }
        if (path.contains('/api/Vendor/StudentLaundryList')) {
          return jsonBody({'item1': <dynamic>[]});
        }
        return defaultCampusHandler(options);
      };
      await pumpScreen(tester);
      await openLaundryTab(tester);
      await openNewLaundry(tester);
      expect(qtyFields(), findsNWidgets(2));

      await enterQty(tester, 0, ' 2 ');
      await enterQty(tester, 1, '0');
      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/SaveLaundry') == 1,
      );
      await pumpUntil(
        tester,
        () => find.text('Submit Laundry').evaluate().isEmpty,
      );
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/StudentLaundryList') == 1,
      );
      await settleFrames(tester);

      final sent = harness.requestsOf('/api/Vendor/SaveLaundry').single;
      expect(sent.method, 'POST');
      expect(sent.jsonBody, {
        'deviceId': kCampusDeviceId,
        'items': [
          {'itemId': 'ITEM-1', 'itemCount': '2'},
        ],
      });
      expect(find.text(CampusSubmissionMessages.laundrySubmitted),
          findsWidgets);
      expect(find.textContaining('SYN-QR-SECRET-VALUE'), findsNothing);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
    },
  );

  harness.widgetTest(
    'laundry quantity validation preserves existing rules and makes zero requests on invalid input',
    {
      'laundry_items': [
        laundryItem('ITEM-1', 'Synthetic Shirt'),
        laundryItem('ITEM-2', 'Synthetic Pants'),
      ],
      'laundry_records': <dynamic>[],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await openLaundryTab(tester);
      await openNewLaundry(tester);

      await enterQty(tester, 0, 'abc');
      await enterQty(tester, 1, '1');
      await tapSubmitLaundry(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 0);
      expect(
        find.text('Enter a valid quantity for each selected laundry item.'),
        findsOneWidget,
      );
      expect(
        tester.widgetList<TextField>(qtyFields()).first.controller?.text,
        'abc',
      );

      await enterQty(tester, 0, '-1');
      await tapSubmitLaundry(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 0);
      expect(
        find.text('Enter a valid quantity for each selected laundry item.'),
        findsOneWidget,
      );

      await enterQty(tester, 0, '1.5');
      await tapSubmitLaundry(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 0);
      expect(
        find.text('Enter a valid quantity for each selected laundry item.'),
        findsOneWidget,
      );

      await enterQty(tester, 0, '');
      await enterQty(tester, 1, '0');
      await tapSubmitLaundry(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 0);
      expect(find.text('Please provide quantity.'), findsOneWidget);
      expect(find.text('Submit Laundry'), findsOneWidget);
      expect(qtyFields(), findsNWidgets(2));
    },
  );

  harness.widgetTest(
    'laundry duplicate taps dispatch one request and confirmed rejection preserves quantities',
    {
      'laundry_items': [
        laundryItem('ITEM-1', 'Synthetic Shirt'),
        laundryItem('ITEM-2', 'Synthetic Pants'),
      ],
      'laundry_records': <dynamic>[],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await openLaundryTab(tester);
      await openNewLaundry(tester);
      await enterQty(tester, 0, '2');
      await enterQty(tester, 1, '1');

      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/api/Vendor/SaveLaundry')) {
          return gate.future;
        }
        return defaultCampusHandler(options);
      };

      final submit = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Submit Laundry'),
      );
      submit.onPressed!.call();
      submit.onPressed!.call();
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/SaveLaundry') == 1,
      );
      await tester.pump();
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
      expect(find.widgetWithText(ElevatedButton, 'Submit Laundry'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      // Editing quantities while pending cannot mutate the dispatched snapshot.
      await enterQty(tester, 0, '9');
      final sent = harness.requestsOf('/api/Vendor/SaveLaundry').single;
      expect(sent.jsonBody['items'], [
        {'itemId': 'ITEM-1', 'itemCount': '2'},
        {'itemId': 'ITEM-2', 'itemCount': '1'},
      ]);

      gate.complete(jsonBody({'success': false}));
      await pumpUntil(
        tester,
        () =>
            find.text(CampusSubmissionMessages.laundryRejection)
                .evaluate()
                .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
      expect(find.text('Submit Laundry'), findsOneWidget);
      expect(
        tester
            .widgetList<TextField>(qtyFields())
            .map((f) => f.controller?.text)
            .toList(),
        ['9', '1'],
      );
      expect(find.text(CampusSubmissionMessages.laundryUncertain), findsNothing);
      expect(find.text('Previous laundry request unconfirmed'), findsNothing);
    },
  );

  harness.widgetTest(
    'laundry uncertain submission never auto-retries and warns before resubmission',
    {
      'laundry_items': [
        laundryItem('ITEM-1', 'Synthetic Shirt'),
        laundryItem('ITEM-2', 'Synthetic Pants'),
      ],
      'laundry_records': <dynamic>[],
    },
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('/api/Vendor/SaveLaundry')) {
          if (harness.countOf('/api/Vendor/SaveLaundry') == 1) {
            return Future<ResponseBody>.error(
              dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
          return Future<ResponseBody>.value(jsonBody({
            'item1': [
              {'qrCodeString': 'SYN-QR-VALUE'},
            ],
          }));
        }
        if (path.contains('/api/Vendor/StudentLaundryList')) {
          return Future<ResponseBody>.value(jsonBody([
            {
              'Id': 'L-CHECK',
              'name': 'Synthetic Check',
              'tokenNo': 'TOK-CHECK',
            },
          ]));
        }
        return defaultCampusHandler(options);
      };
      await pumpScreen(tester);
      await openLaundryTab(tester);
      await openNewLaundry(tester);
      await enterQty(tester, 0, '2');
      await enterQty(tester, 1, '1');

      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () =>
            find.text(CampusSubmissionMessages.laundryUncertain)
                .evaluate()
                .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
      expect(find.text('Submit Laundry'), findsOneWidget);
      expect(
        tester
            .widgetList<TextField>(qtyFields())
            .map((f) => f.controller?.text)
            .toList(),
        ['2', '1'],
      );
      expect(find.textContaining('DioException'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);

      // Cancel on duplicate warning sends nothing.
      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () => find
            .text('Previous laundry request unconfirmed')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Cancel'));
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
      expect(find.text('Previous laundry request unconfirmed'), findsNothing);

      // Check history is read-only and returns to the preserved form.
      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () => find
            .text('Previous laundry request unconfirmed')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Check laundry history'));
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/StudentLaundryList') == 1,
      );
      await pumpUntil(
        tester,
        () => find.textContaining('Laundry history refreshed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
      expect(find.text('Submit Laundry'), findsOneWidget);

      // Explicit resubmit sends exactly one new request and closes on success.
      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () => find
            .text('Previous laundry request unconfirmed')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Submit anyway'));
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/SaveLaundry') == 2,
      );
      await pumpUntil(
        tester,
        () => find.text('Submit Laundry').evaluate().isEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 2);
      expect(find.text(CampusSubmissionMessages.laundrySubmitted),
          findsWidgets);
    },
  );

  harness.widgetTest(
    'laundry cancel requires confirmation, isolates per-record guards and sends documented body',
    {
      'laundry_records': [
        laundryRecord('L-1', 'TOK-1'),
        laundryRecord('L-2', 'TOK-2'),
      ],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await openLaundryTab(tester);
      expect(find.widgetWithText(TextButton, 'Cancel laundry'), findsNWidgets(2));

      await tapCancelLaundry(tester);
      await pumpUntil(
        tester,
        () => find.text('Cancel laundry?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(find.text('Token TOK-1 will be cancelled.'), findsOneWidget);
      await tester.tap(dialogButton('No'));
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 0);

      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/api/Vendor/CancelLaundry')) {
          return gate.future;
        }
        return defaultCampusHandler(options);
      };
      final cancelButtons =
          find.widgetWithText(TextButton, 'Cancel laundry');
      final first = tester.widget<TextButton>(cancelButtons.at(0));
      first.onPressed!.call();
      first.onPressed!.call();
      await pumpUntil(
        tester,
        () => find.text('Cancel laundry?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(dialogButton('Yes'));
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/CancelLaundry') == 1,
      );
      await tester.pump();

      final sent = harness.requestsOf('/api/Vendor/CancelLaundry').single;
      expect(sent.method, 'POST');
      expect(sent.jsonBody, {
        'Id': 'L-1',
        'Remarks': 'Cancelled from LPU ReTouch',
      });
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      final remaining =
          find.widgetWithText(TextButton, 'Cancel laundry');
      expect(remaining, findsOneWidget);
      expect(tester.widget<TextButton>(remaining).onPressed, isNotNull);

      gate.complete(jsonBody({'success': true}));
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.laundryCancelled)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 1);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 0);
    },
  );

  harness.widgetTest(
    'laundry cancel uncertainty warns, checks read-only history and failed refresh never resends mutation',
    {
      'laundry_records': [
        laundryRecord('L-1', 'TOK-1'),
      ],
    },
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('/api/Vendor/CancelLaundry')) {
          if (harness.countOf('/api/Vendor/CancelLaundry') == 1) {
            return Future<ResponseBody>.error(
              dioFailure(options, DioExceptionType.connectionTimeout),
            );
          }
          return Future<ResponseBody>.value(jsonBody({'success': true}));
        }
        if (path.contains('/api/Vendor/StudentLaundryList')) {
          final listCount = harness.countOf('/api/Vendor/StudentLaundryList');
          // First check refreshes matching record; refresh after confirmed
          // cancellation fails and must not trigger another cancellation.
          if (listCount == 1) {
            return Future<ResponseBody>.value(jsonBody([
              laundryRecord('L-1', 'TOK-1'),
            ]));
          }
          return Future<ResponseBody>.error(
            dioFailure(options, DioExceptionType.connectionError),
          );
        }
        return defaultCampusHandler(options);
      };
      await pumpScreen(tester);
      await openLaundryTab(tester);

      await tapCancelLaundry(tester);
      await pumpUntil(
        tester,
        () => find.text('Cancel laundry?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Yes'));
      await pumpUntil(
        tester,
        () =>
            find.text(CampusSubmissionMessages.laundryCancelUncertain)
                .evaluate()
                .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 1);
      expect(find.text(CampusSubmissionMessages.laundryCancelled), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 1);

      // Snackbar "Check laundry" refreshes history only.
      await tester.tap(find.text('Check laundry'));
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/StudentLaundryList') == 1,
      );
      await pumpUntil(
        tester,
        () => find.text('Laundry history refreshed.').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 1);
      expect(find.text(CampusSubmissionMessages.laundryCancelled), findsNothing);

      // Re-entry requires deliberate confirmation.
      await tapCancelLaundry(tester);
      await pumpUntil(
        tester,
        () => find
            .text('Previous cancellation unconfirmed')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('No'));
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 1);

      await tapCancelLaundry(tester);
      await pumpUntil(
        tester,
        () => find
            .text('Previous cancellation unconfirmed')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Cancel anyway'));
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/CancelLaundry') == 2,
      );
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/StudentLaundryList') >= 2,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 2);
      expect(find.text(CampusSubmissionMessages.laundryCancelled),
          findsWidgets);
      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/api/Vendor/CancelLaundry'), 2);
    },
  );

  harness.widgetTest(
    'laundry pre-dispatch missing token sends zero requests and safe retry is not duplicate-scoped',
    {
      'laundry_items': [
        laundryItem('ITEM-1', 'Synthetic Shirt'),
      ],
      'laundry_records': <dynamic>[],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await openLaundryTab(tester);
      await openNewLaundry(tester);
      await enterQty(tester, 0, '2');

      CacheService().debugWriteFault = null;
      await tester.runAsync(() async {
        await CacheService().invalidate('bearer_token');
      });
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;
      harness.transport.handler = (options) async {
        if (options.uri.path.contains('/api/Vendor/SaveLaundry')) {
          return jsonBody({
            'item1': [
              {'qrCodeString': 'SYN-QR-VALUE'},
            ],
          });
        }
        return defaultCampusHandler(options);
      };

      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.signInAgain)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 0);
      expect(find.text('Submit Laundry'), findsOneWidget);
      expect(find.text('Previous laundry request unconfirmed'), findsNothing);

      CacheService().debugWriteFault = null;
      await tester.runAsync(() async {
        await CacheService().set(
          'bearer_token',
          'Bearer SYN-JWT',
          ttl: CacheService.bearerTokenTTL,
        );
      });
      CacheService().debugWriteFault = CacheWriteFault.returnFalse;

      await tapSubmitLaundry(tester);
      expect(find.text('Previous laundry request unconfirmed'), findsNothing);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/SaveLaundry') == 1,
      );
      await settleFrames(tester);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
    },
  );

  harness.widgetTest(
    'laundry submission disposal while pending is lifecycle-safe',
    {
      'laundry_items': [
        laundryItem('ITEM-1', 'Synthetic Shirt'),
      ],
      'laundry_records': <dynamic>[],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpScreen(tester);
      await openLaundryTab(tester);
      await openNewLaundry(tester);
      await enterQty(tester, 0, '1');

      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/api/Vendor/SaveLaundry')) {
          return gate.future;
        }
        return defaultCampusHandler(options);
      };
      await tapSubmitLaundry(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/api/Vendor/SaveLaundry') == 1,
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('gone'))),
      );
      await tester.pump();
      gate.complete(jsonBody({
        'item1': [
          {'qrCodeString': 'SYN-QR-VALUE'},
        ],
      }));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(harness.countOf('/api/Vendor/SaveLaundry'), 1);
      expect(find.text('gone'), findsOneWidget);
    },
  );
}
