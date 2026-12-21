import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/campus/campus_submission_support.dart';
import 'package:lpu_touch/screens/visitor_pass_screen.dart';

import 'phase5_campus_harness.dart';

void main() {
  final harness = CampusHarness();
  harness.install();

  Future<void> pumpVisitor(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: VisitorPassScreen()));
    await pumpUntil(
      tester,
      () => find.text('New Gate Pass').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
  }

  Future<void> openNewPass(WidgetTester tester) async {
    await tester.tap(find.text('New Gate Pass'));
    await pumpUntil(
      tester,
      () => find.text('New Visitor Gate Pass').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
  }

  Future<void> selectCategoryAndSub(WidgetTester tester) async {
    final dropdowns = find.byType(DropdownButtonFormField<String>);
    expect(dropdowns.evaluate().length, greaterThanOrEqualTo(2));
    await tester.tap(dropdowns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Synthetic Category').last);
    await tester.pumpAndSettle();
    await pumpUntil(
      tester,
      () => find.byType(DropdownButtonFormField<String>).evaluate().length >= 3,
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Synthetic Sub Category').last);
    await tester.pumpAndSettle();
  }

  Future<void> fillRequiredVisitorFields(WidgetTester tester) async {
    await enterHint(tester, 'Visitor Name', 'Synthetic Visitor');
    await enterHint(tester, 'Visitor Phone', 'SYN-PHONE');
    await enterHint(tester, 'Purpose of Visit', 'Synthetic purpose');
  }

  Future<void> tapSubmitRequest(WidgetTester tester) async {
    final button = find.widgetWithText(ElevatedButton, 'Submit Request');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleFrames(tester);
  }

  Future<void> tapCancelPass(WidgetTester tester, {int index = 0}) async {
    final button = find.widgetWithText(TextButton, 'Cancel pass').at(index);
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleFrames(tester);
  }

  harness.widgetTest(
    'creation sends documented payload, enforces date formats and closes after confirmed success',
    {'visitor_passes': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) async {
        if (options.uri.path.contains('/SaveVisitorGatePassRequest')) {
          return jsonBody({
            'success': true,
            'rawPayload': {'secret': 'never-render'},
          });
        }
        return defaultCampusHandler(options);
      };
      await pumpVisitor(tester);
      await openNewPass(tester);
      await selectCategoryAndSub(tester);
      await enterHint(tester, 'Visitor Name', '  Synthetic Visitor  ');
      await enterHint(tester, 'Visitor Address', 'Synthetic Address');
      await enterHint(tester, 'Visitor Phone', ' SYN-PHONE ');
      await enterHint(tester, 'Visitor Email', 'visitor@example.test');
      await enterHint(tester, 'Vehicle No', 'SYN-0001');
      await enterHint(tester, 'Vehicle Model', 'Synthetic Model');
      await enterHint(tester, 'Purpose of Visit', ' Synthetic purpose ');
      await enterHint(tester, 'To Whom Visit', 'Synthetic Host');
      await enterHint(tester, 'Number of Persons', '2');
      await enterHint(tester, 'Earlier Visit', 'No');
      await enterHint(tester, 'Misc Category Detail', 'Synthetic Misc');
      await enterHint(tester, 'Misc Sub Category Detail', 'Synthetic Misc Sub');

      await tapSubmitRequest(tester);
      await pumpUntil(
        tester,
        () => harness.countOf('/SaveVisitorGatePassRequest') == 1,
      );
      await pumpUntil(
        tester,
        () =>
            find.text('New Visitor Gate Pass').evaluate().isEmpty &&
            find.text('My Gate Passes').evaluate().isNotEmpty,
      );
      await settleFrames(tester);

      final sent = harness.requestsOf('/SaveVisitorGatePassRequest').single;
      expect(sent.method, 'POST');
      final body = sent.jsonBody;
      expect(body.keys.toSet(), {
        'AccessToken',
        'deviceId',
        'LoginID',
        'ScheduledDate',
        'VisitorName',
        'VisitorAddress',
        'VisitorPhone',
        'VehicleType',
        'VehicleNo',
        'PurposeVisit',
        'ScheduledTime',
        'ToWhomVisit',
        'EarlierVisit',
        'VehicleModel',
        'NumberOfPersons',
        'SubCategoryId',
        'MiscCategoryDetail',
        'MiscSubCategoryDetail',
        'VisitorEmail',
        'UserType',
        'ValidUpTo',
        'IsGuestRoom',
        'GuestRoomDetail',
      });
      expect(body['AccessToken'], 'Bearer SYN-JWT');
      expect(body['deviceId'], kCampusDeviceId);
      expect(body['LoginID'], kCampusUserId);
      expect(body['VisitorName'], 'Synthetic Visitor');
      expect(body['VisitorAddress'], 'Synthetic Address');
      expect(body['VisitorPhone'], 'SYN-PHONE');
      expect(body['VisitorEmail'], 'visitor@example.test');
      expect(body['PurposeVisit'], 'Synthetic purpose');
      expect(body['ToWhomVisit'], 'Synthetic Host');
      expect(body['VehicleNo'], 'SYN-0001');
      expect(body['VehicleModel'], 'Synthetic Model');
      expect(body['NumberOfPersons'], '2');
      expect(body['EarlierVisit'], 'No');
      expect(body['VehicleType'], '');
      expect(body['SubCategoryId'], 'SUB-1');
      expect(body['MiscCategoryDetail'], 'Synthetic Misc');
      expect(body['MiscSubCategoryDetail'], 'Synthetic Misc Sub');
      expect(body['UserType'], 'S');
      expect(body['IsGuestRoom'], 'No');
      expect(body['GuestRoomDetail'], '');
      expect(body['ScheduledDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(body['ValidUpTo'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(body['ScheduledTime'], matches(RegExp(r'^\d{2}:\d{2}$')));

      expect(find.text(CampusSubmissionMessages.visitorCreated), findsWidgets);
      expect(find.textContaining('never-render'), findsNothing);
      expect(find.textContaining('rawPayload'), findsNothing);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
      expect(harness.countOf('/GetVisitorPassListing'), 1);
    },
  );

  harness.widgetTest(
    'creation validation failures make zero requests and keep entered values',
    {'visitor_passes': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      await openNewPass(tester);

      await tapSubmitRequest(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 0);
      expect(find.text('Visitor name and phone are required.'), findsOneWidget);

      await enterHint(tester, 'Visitor Name', 'Synthetic Visitor');
      await enterHint(tester, 'Visitor Phone', 'SYN-PHONE');
      await tapSubmitRequest(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 0);
      expect(find.text('Select category and sub-category.'), findsOneWidget);

      await selectCategoryAndSub(tester);
      await tapSubmitRequest(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 0);
      expect(find.text('Purpose of visit is required.'), findsOneWidget);
      expect(textOfHint(tester, 'Visitor Name'), 'Synthetic Visitor');
      expect(textOfHint(tester, 'Visitor Phone'), 'SYN-PHONE');
      expect(find.text('New Visitor Gate Pass'), findsOneWidget);
    },
  );

  harness.widgetTest(
    'creation duplicate taps send one request and keep form on confirmed rejection',
    {'visitor_passes': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      await openNewPass(tester);
      await selectCategoryAndSub(tester);
      await fillRequiredVisitorFields(tester);

      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/SaveVisitorGatePassRequest')) {
          return gate.future;
        }
        return defaultCampusHandler(options);
      };

      final submit = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Submit Request'),
      );
      submit.onPressed!.call();
      submit.onPressed!.call();
      await pumpUntil(
        tester,
        () => harness.countOf('/SaveVisitorGatePassRequest') == 1,
      );
      await tester.pump();
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
      expect(find.widgetWithText(ElevatedButton, 'Submit Request'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      // Editing while pending cannot mutate the already dispatched payload.
      await enterHint(tester, 'Visitor Name', 'Edited While Pending');
      final sent = harness.requestsOf('/SaveVisitorGatePassRequest').single;
      expect(sent.jsonBody['VisitorName'], 'Synthetic Visitor');

      gate.complete(jsonBody({
        'success': false,
        'message': 'Invalid visitor details',
      }));
      await pumpUntil(
        tester,
        () => find.text('Invalid visitor details').evaluate().isNotEmpty,
      );
      await settleFrames(tester);

      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
      expect(find.text('New Visitor Gate Pass'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Submit Request'), findsOneWidget);
      expect(textOfHint(tester, 'Visitor Name'), 'Edited While Pending');
      expect(textOfHint(tester, 'Visitor Phone'), 'SYN-PHONE');
      expect(textOfHint(tester, 'Purpose of Visit'), 'Synthetic purpose');
      expect(find.text(CampusSubmissionMessages.visitorUncertain), findsNothing);
    },
  );

  harness.widgetTest(
    'creation uncertain result never auto-retries and requires deliberate duplicate-risk choice',
    {'visitor_passes': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      harness.transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('/SaveVisitorGatePassRequest')) {
          if (harness.countOf('/SaveVisitorGatePassRequest') == 1) {
            return Future<ResponseBody>.error(
              dioFailure(options, DioExceptionType.receiveTimeout),
            );
          }
          return Future<ResponseBody>.value(jsonBody({'success': true}));
        }
        if (path.contains('/GetVisitorPassListing')) {
          return Future<ResponseBody>.value(jsonBody([
            {
              'VisitorID': 'VP-CHECK',
              'GatePassNo': 'GP-CHECK',
              'Name': 'Synthetic Check',
            },
          ]));
        }
        return defaultCampusHandler(options);
      };
      await pumpVisitor(tester);
      await openNewPass(tester);
      await selectCategoryAndSub(tester);
      await fillRequiredVisitorFields(tester);

      await tapSubmitRequest(tester);
      await pumpUntil(
        tester,
        () => find
            .text(CampusSubmissionMessages.visitorUncertain)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
      expect(textOfHint(tester, 'Visitor Name'), 'Synthetic Visitor');
      expect(find.textContaining('DioException'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);

      // Cancelling the duplicate-risk dialog sends nothing.
      await tapSubmitRequest(tester);
      await pumpUntil(
        tester,
        () => find.text('Previous gate pass unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Cancel'));
      await settleFrames(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
      expect(find.text('Previous gate pass unconfirmed'), findsNothing);
      expect(find.text('New Visitor Gate Pass'), findsOneWidget);

      // Checking gate passes is read-only and returns to the form.
      await tapSubmitRequest(tester);
      await pumpUntil(
        tester,
        () => find.text('Previous gate pass unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Check gate passes'));
      await pumpUntil(
        tester,
        () => harness.countOf('/GetVisitorPassListing') == 1,
      );
      await pumpUntil(
        tester,
        () => find
            .textContaining('Gate pass history refreshed')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
      expect(find.text('New Visitor Gate Pass'), findsOneWidget);
      expect(textOfHint(tester, 'Visitor Name'), 'Synthetic Visitor');

      // Explicit "Submit anyway" performs exactly one new request.
      await tapSubmitRequest(tester);
      await pumpUntil(
        tester,
        () => find.text('Previous gate pass unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Submit anyway'));
      await pumpUntil(
        tester,
        () => harness.countOf('/SaveVisitorGatePassRequest') == 2,
      );
      await pumpUntil(
        tester,
        () => find.text('New Visitor Gate Pass').evaluate().isEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 2);
      expect(find.text(CampusSubmissionMessages.visitorCreated), findsWidgets);
    },
  );

  harness.widgetTest(
    'creation pre-dispatch missing login sends zero mutations and is not duplicate-scoped',
    {'visitor_passes': <dynamic>[]},
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      await openNewPass(tester);
      await selectCategoryAndSub(tester);
      await fillRequiredVisitorFields(tester);

      FlutterSecureStorage.setMockInitialValues({
        'lpu_token': kCampusToken,
        'lpu_deviceId': kCampusDeviceId,
        'lpu_user': '{"StudentName":"Synthetic Student"}',
      });
      harness.transport.handler = (options) async {
        if (options.uri.path.contains('/SaveVisitorGatePassRequest')) {
          return jsonBody({'success': true});
        }
        return defaultCampusHandler(options);
      };

      await tapSubmitRequest(tester);
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.signInAgain).evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 0);
      expect(find.text('New Visitor Gate Pass'), findsOneWidget);
      expect(textOfHint(tester, 'Visitor Name'), 'Synthetic Visitor');

      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': kCampusUserId,
        'lpu_token': kCampusToken,
        'lpu_deviceId': kCampusDeviceId,
        'lpu_user': '{"StudentName":"Synthetic Student"}',
      });
      await tapSubmitRequest(tester);
      expect(find.text('Previous gate pass unconfirmed'), findsNothing);
      await pumpUntil(
        tester,
        () => harness.countOf('/SaveVisitorGatePassRequest') == 1,
      );
      await settleFrames(tester);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 1);
    },
  );

  harness.widgetTest(
    'cancel requires confirmation, isolates per-record guards and sends documented body',
    {
      'visitor_passes': [
        {
          'VisitorID': 'VP-1',
          'GatePassNo': 'GP-1',
          'Name': 'Synthetic One',
          'IsCancelled': false,
        },
        {
          'VisitorID': 'VP-2',
          'GatePassNo': 'GP-2',
          'Name': 'Synthetic Two',
          'IsCancelled': false,
        },
      ],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      expect(find.widgetWithText(TextButton, 'Cancel pass'), findsNWidgets(2));

      await tapCancelPass(tester);
      await pumpUntil(
        tester,
        () => find.text('Cancel gate pass?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('No'));
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 0);
      expect(find.text('Cancel gate pass?'), findsNothing);

      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/UpdateVisitorPass')) return gate.future;
        if (options.uri.path.contains('/GetVisitorPassListing')) {
          return Future<ResponseBody>.value(jsonBody(<dynamic>[]));
        }
        return defaultCampusHandler(options);
      };

      // Direct re-entry while the confirmation dialog is pending is guarded.
      final cancelButtons = find.widgetWithText(TextButton, 'Cancel pass');
      final first = tester.widget<TextButton>(cancelButtons.at(0));
      first.onPressed!.call();
      first.onPressed!.call();
      await pumpUntil(
        tester,
        () => find.text('Cancel gate pass?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(dialogButton('Yes'));
      await pumpUntil(
        tester,
        () => harness.countOf('/UpdateVisitorPass') == 1,
      );
      await tester.pump();

      final sent = harness.requestsOf('/UpdateVisitorPass').single;
      expect(sent.method, 'POST');
      expect(sent.jsonBody, {
        'AccessToken': kCampusToken,
        'deviceId': kCampusDeviceId,
        'LoginName': kCampusUserId,
        'VisitorID': 'VP-1',
        'Action': 'C',
      });
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      // The other record's cancel action remains available independently.
      final remaining =
          find.widgetWithText(TextButton, 'Cancel pass');
      expect(remaining, findsOneWidget);
      expect(tester.widget<TextButton>(remaining).onPressed, isNotNull);

      gate.complete(jsonBody({
        'UpdateVisitorPassResult': {'ReturnValue': true},
      }));
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.visitorCancelled)
            .evaluate()
            .isNotEmpty,
      );
      await pumpUntil(
        tester,
        () => harness.countOf('/GetVisitorPassListing') == 1,
      );
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 1);
      expect(harness.countOf('/SaveVisitorGatePassRequest'), 0);
    },
  );

  harness.widgetTest(
    'cancel uncertainty warns, checks read-only evidence and only declares cancelled when verified',
    {
      'visitor_passes': [
        {
          'VisitorID': 'VP-1',
          'GatePassNo': 'GP-1',
          'Name': 'Synthetic Visitor',
          'IsCancelled': false,
        },
      ],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      harness.transport.handler = (options) {
        final path = options.uri.path;
        if (path.contains('/UpdateVisitorPass')) {
          if (harness.countOf('/UpdateVisitorPass') == 1) {
            return Future<ResponseBody>.error(
              dioFailure(options, DioExceptionType.connectionTimeout),
            );
          }
          return Future<ResponseBody>.value(jsonBody({
            'UpdateVisitorPassResult': {'ReturnValue': true},
          }));
        }
        if (path.contains('/GetVisitorPassListing')) {
          final updateCount = harness.countOf('/UpdateVisitorPass');
          final cancelled = updateCount >= 2;
          return Future<ResponseBody>.value(jsonBody([
            {
              'VisitorID': 'VP-1',
              'GatePassNo': 'GP-1',
              'Name': 'Synthetic Visitor',
              'IsCancelled': cancelled,
            },
          ]));
        }
        return defaultCampusHandler(options);
      };

      await tapCancelPass(tester);
      await pumpUntil(
        tester,
        () => find.text('Cancel gate pass?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Yes'));
      await pumpUntil(
        tester,
        () => find
            .text(CampusSubmissionMessages.visitorCancelUncertain)
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 1);
      expect(find.text(CampusSubmissionMessages.visitorCancelled), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(harness.countOf('/UpdateVisitorPass'), 1);

      // Snackbar "Check gate passes" is read-only; server has not cancelled yet.
      await tester.tap(find.text('Check gate passes'));
      await pumpUntil(
        tester,
        () => harness.countOf('/GetVisitorPassListing') == 1,
      );
      await pumpUntil(
        tester,
        () => find
            .text('Cancellation is not reflected in gate pass history yet.')
            .evaluate()
            .isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 1);
      expect(find.text(CampusSubmissionMessages.visitorCancelled), findsNothing);
      expect(find.widgetWithText(TextButton, 'Cancel pass'), findsOneWidget);

      // Re-entry warns; No keeps zero new requests.
      await tapCancelPass(tester);
      await pumpUntil(
        tester,
        () =>
            find.text('Previous cancellation unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('No'));
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 1);

      // Explicit cancel anyway sends one new request and verified history shows cancelled.
      await tapCancelPass(tester);
      await pumpUntil(
        tester,
        () =>
            find.text('Previous cancellation unconfirmed').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Cancel anyway'));
      await pumpUntil(
        tester,
        () => harness.countOf('/UpdateVisitorPass') == 2,
      );
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.visitorCancelled)
            .evaluate()
            .isNotEmpty,
      );
      await pumpUntil(
        tester,
        () => harness.countOf('/GetVisitorPassListing') >= 2,
      );
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 2);
      expect(find.textContaining('Cancelled:'), findsOneWidget);
    },
  );

  harness.widgetTest(
    'already cancelled records have no cancel action and missing credentials fail pre-dispatch',
    {
      'visitor_passes': [
        {
          'VisitorID': 'VP-DONE',
          'GatePassNo': 'GP-DONE',
          'Name': 'Synthetic Cancelled',
          'IsCancelled': true,
        },
      ],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      expect(find.widgetWithText(TextButton, 'Cancel pass'), findsNothing);
      expect(find.textContaining('Cancelled:'), findsOneWidget);
      expect(harness.countOf('/UpdateVisitorPass'), 0);
    },
  );

  harness.widgetTest(
    'cancel missing credentials sends zero requests and disposal while pending is safe',
    {
      'visitor_passes': [
        {
          'VisitorID': 'VP-1',
          'GatePassNo': 'GP-1',
          'Name': 'Synthetic Visitor',
          'IsCancelled': false,
        },
      ],
    },
    (tester) async {
      useLargeSurface(tester);
      await pumpVisitor(tester);
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': kCampusUserId,
        'lpu_deviceId': kCampusDeviceId,
      });
      await tapCancelPass(tester);
      await pumpUntil(
        tester,
        () => find.text('Cancel gate pass?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Yes'));
      await pumpUntil(
        tester,
        () => find.text(CampusSubmissionMessages.signInAgain).evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      expect(harness.countOf('/UpdateVisitorPass'), 0);
      expect(find.widgetWithText(TextButton, 'Cancel pass'), findsOneWidget);

      // Restore credentials, then dispose while a cancellation is in flight.
      FlutterSecureStorage.setMockInitialValues({
        'lpu_userId': kCampusUserId,
        'lpu_token': kCampusToken,
        'lpu_deviceId': kCampusDeviceId,
        'lpu_user': '{"StudentName":"Synthetic Student"}',
      });
      final gate = Completer<ResponseBody>();
      harness.transport.handler = (options) {
        if (options.uri.path.contains('/UpdateVisitorPass')) return gate.future;
        return defaultCampusHandler(options);
      };
      await tapCancelPass(tester);
      await pumpUntil(
        tester,
        () => find.text('Cancel gate pass?').evaluate().isNotEmpty,
      );
      await settleFrames(tester);
      await tester.tap(dialogButton('Yes'));
      await pumpUntil(
        tester,
        () => harness.countOf('/UpdateVisitorPass') == 1,
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('gone'))),
      );
      await tester.pump();
      gate.complete(jsonBody({
        'UpdateVisitorPassResult': {'ReturnValue': true},
      }));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(harness.countOf('/UpdateVisitorPass'), 1);
      expect(find.text('gone'), findsOneWidget);
    },
  );
}
