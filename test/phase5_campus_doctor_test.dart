import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/campus/campus_submission_support.dart';
import 'package:lpu_touch/screens/doctor_screen.dart';

import 'phase5_campus_harness.dart';

void main() {
  final harness = CampusHarness();
  harness.install();

  Future<void> pumpDoctor(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: DoctorScreen()));
    await pumpUntil(
      tester,
      () => find.text('Doctor Appointment').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
  }

  Future<void> openDoctor(WidgetTester tester, String doctorLabel) async {
    await pumpUntil(
      tester,
      () => find.text(doctorLabel).evaluate().isNotEmpty,
    );
    await tester.tap(find.text(doctorLabel));
    await settleFrames(tester);
    await pumpUntil(
      tester,
      () => find.text('Change date').evaluate().isNotEmpty,
    );
    await pumpUntil(
      tester,
      () => find.widgetWithText(TextButton, 'Book').evaluate().isNotEmpty,
    );
  }

  Future<void> tapSlotBook(WidgetTester tester) async {
    final finder = find.widgetWithText(TextButton, 'Book').first;
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settleFrames(tester);
  }

  Future<void> confirmBookingDialog(
    WidgetTester tester, {
    String? description,
  }) async {
    await pumpUntil(
      tester,
      () => find.text('Book Appointment').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    if (description != null) {
      await enterHint(tester, 'Description / reason', description);
    }
    await tester.tap(dialogButton('Book'));
    await settleFrames(tester);
  }

  final syntheticDoctor = {
    'Specialization': 'Synthetic Medicine',
    'SpecializationId': 'SP-1',
    'DoctorName': 'Dr. Synthetic',
    'Name': 'Dr. Synth Name',
    'UmsId': 'DOC-1',
  };

  final emptyNameDoctor = {
    'Specialization': 'Synthetic Medicine',
    'DoctorName': '',
    'Name': 'Dr. Empty',
    'UmsId': 'DOC-EMPTY',
  };

  harness.widgetTest(
    'rapid/direct booking re-entry opens one confirmation and sends one request',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');

    final gate = Completer<ResponseBody>();
    harness.transport.handler = (options) {
      if (options.uri.path.contains('/SaveAppointment')) return gate.future;
      return defaultCampusHandler(options);
    };

    final slotButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Book').first,
    );
    slotButton.onPressed!.call();
    slotButton.onPressed!.call();
    await pumpUntil(
      tester,
      () => find.text('Book Appointment').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(dialogButton('Book'));
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);
    await tester.pump();
    expect(harness.countOf('SaveAppointment'), 1);

    gate.complete(jsonBody({
      'SaveAppointmentResult': {'ReturnValue': true},
    }));
    await pumpUntil(
      tester,
      () => harness.countOf('GetDoctorData') == 2,
    );
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 1);
  });

  harness.widgetTest(
    'confirmed success sends the documented payload and date format then refreshes slots',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    harness.transport.handler = (options) async {
      if (options.uri.path.contains('/SaveAppointment')) {
        return jsonBody({
          'SaveAppointmentResult': {'ReturnValue': 'true'},
          'rawPayload': {'secret': 'never-render'},
        });
      }
      return defaultCampusHandler(options);
    };
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');

    final now = DateTime.now();
    final expectedDate = '${now.month}-${now.day}-${now.year}';
    final slotRequest = harness.requestsOf('GetDoctorData').single;
    expect(slotRequest.path, contains('/DOC-1/$expectedDate'));

    await tapSlotBook(tester);
    await confirmBookingDialog(tester, description: 'Synthetic checkup');
    await pumpUntil(
      tester,
      () => harness.countOf('GetDoctorData') == 2,
    );
    await pumpUntil(
      tester,
      () => find.text(CampusSubmissionMessages.appointmentSuccess)
          .evaluate()
          .isNotEmpty,
    );

    final sent = harness.requestsOf('/SaveAppointment').single;
    expect(sent.method, 'POST');
    final body = sent.jsonBody;
    expect(body.keys.toSet(), {
      'AccessToken',
      'deviceId',
      'LoginName',
      'Name',
      'DoctorName',
      'SelectedDate',
      'DoctorId',
      'SelectedSlot',
      'Description',
    });
    expect(body['AccessToken'], kCampusToken);
    expect(body['deviceId'], kCampusDeviceId);
    expect(body['LoginName'], kCampusUserId);
    expect(body['Name'], 'Synthetic Student');
    expect(body['DoctorName'], 'Dr. Synthetic');
    expect(body['SelectedDate'], expectedDate);
    expect(body['DoctorId'], 'DOC-1');
    expect(body['SelectedSlot'], '10:00 - 10:30');
    expect(body['Description'], 'Synthetic checkup');

    expect(harness.countOf('SaveAppointment'), 1);
    expect(find.textContaining('never-render'), findsNothing);
    expect(find.textContaining('rawPayload'), findsNothing);

    final changeDate =
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Change date'));
    expect(changeDate.onPressed, isNotNull);
    expect(find.text(CampusSubmissionMessages.appointmentSuccess),
        findsWidgets);
  });

  harness.widgetTest(
    'invalid/incomplete booking input makes zero requests',
    {'doctors': [emptyNameDoctor]},
    (tester) async {
    useLargeSurface(tester);
    await pumpDoctor(tester);
    await openDoctor(tester, 'Doctor');

    await tapSlotBook(tester);
    await settleFrames(tester);

    expect(harness.countOf('SaveAppointment'), 0);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(CampusSubmissionMessages.appointmentRejection),
        findsWidgets);
    expect(harness.countOf('GetDoctorData'), 1);
  });

  harness.widgetTest(
    'pending UI disables slot actions and restores after success',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');

    final gate = Completer<ResponseBody>();
    harness.transport.handler = (options) {
      if (options.uri.path.contains('/SaveAppointment')) return gate.future;
      return defaultCampusHandler(options);
    };
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);
    await tester.pump();

    final dateButton =
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Change date'));
    expect(dateButton.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.widgetWithText(TextButton, 'Book'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(harness.countOf('SaveAppointment'), 1);

    gate.complete(jsonBody({
      'SaveAppointmentResult': {'ReturnValue': true},
    }));
    await pumpUntil(tester, () => harness.countOf('GetDoctorData') == 2);
    await pumpUntil(
      tester,
      () => find.widgetWithText(TextButton, 'Book').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    final restoredDate =
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Change date'));
    expect(restoredDate.onPressed, isNotNull);
  });

  harness.widgetTest(
    'confirmed rejection preserves selection and retries without duplicate warning',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    harness.transport.handler = (options) async {
      if (options.uri.path.contains('/SaveAppointment')) {
        return jsonBody({
          'SaveAppointmentResult': {'ReturnValue': false},
        });
      }
      return defaultCampusHandler(options);
    };
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);
    await pumpUntil(
      tester,
      () => find.text(CampusSubmissionMessages.appointmentRejection)
          .evaluate()
          .isNotEmpty,
    );
    await settleFrames(tester);

    expect(find.widgetWithText(TextButton, 'Book'), findsOneWidget);
    expect(find.text(CampusSubmissionMessages.appointmentSuccess), findsNothing);
    expect(find.textContaining('ReturnValue'), findsNothing);

    await tapSlotBook(tester);
    await pumpUntil(
      tester,
      () => find.text('Book Appointment').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    expect(find.text('Previous booking unconfirmed'), findsNothing);
    await tester.tap(dialogButton('Book'));
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 2);
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 2);
  });

  harness.widgetTest(
    'uncertain timeout warns before resubmission and supports read-only appointment check',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    final gate = Completer<ResponseBody>();
    harness.transport.handler = (options) {
      if (options.uri.path.contains('/SaveAppointment')) {
        if (harness.countOf('SaveAppointment') == 1) return gate.future;
        return Future<ResponseBody>.value(jsonBody({
          'SaveAppointmentResult': {'ReturnValue': true},
        }));
      }
      if (options.uri.path.contains('/GetScheduleAppointment')) {
        return Future<ResponseBody>.value(jsonBody([
          {
            'PersonName': 'Synthetic Student',
            'DateOfAppointment': '12-22-2026',
            'AppointmentWith': 'Dr. Synthetic',
            'TimeRequested': '10:00 - 10:30',
            'Status': 'Booked',
          },
        ]));
      }
      return defaultCampusHandler(options);
    };
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);
    await tester.pump();

    gate.completeError(
      dioFailure(
        harness.transport.requests.isEmpty
            ? RequestOptions(path: '/')
            : RequestOptions(path: '/SaveAppointment'),
        DioExceptionType.receiveTimeout,
      ),
    );
    await pumpUntil(
      tester,
      () => find.text(CampusSubmissionMessages.appointmentUncertain)
          .evaluate()
          .isNotEmpty,
    );
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 1);
    expect(harness.countOf('GetDoctorData'), 1);
    expect(find.widgetWithText(TextButton, 'Book'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(harness.countOf('SaveAppointment'), 1);

    // Cancel from the duplicate-risk dialog makes no request.
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(
      tester,
      () => find.text('Previous booking unconfirmed').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    await tester.tap(dialogButton('Cancel'));
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 1);
    expect(find.text('Previous booking unconfirmed'), findsNothing);

    // Check appointments is read-only and shows no mutation.
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(
      tester,
      () => find.text('Previous booking unconfirmed').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    await tester.tap(dialogButton('Check appointments'));
    await pumpUntil(
      tester,
      () => find.text('Appointments (read-only)').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 1);
    expect(harness.countOf('GetScheduleAppointment'), 1);
    expect(find.textContaining('12-22-2026'), findsOneWidget);
    await tester.tap(dialogButton('Close'));
    await settleFrames(tester);

    // Deliberate Book anyway performs one new request.
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(
      tester,
      () => find.text('Previous booking unconfirmed').evaluate().isNotEmpty,
    );
    await settleFrames(tester);
    await tester.tap(dialogButton('Book anyway'));
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 2);
    await pumpUntil(tester, () => harness.countOf('GetDoctorData') == 2);
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 2);
  });

  harness.widgetTest(
    'timeout/connection error never auto-retries or shows raw error',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    harness.transport.handler = (options) {
      if (options.uri.path.contains('/SaveAppointment')) {
        return Future<ResponseBody>.error(
          dioFailure(options, DioExceptionType.connectionError),
        );
      }
      return defaultCampusHandler(options);
    };
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);
    await pumpUntil(
      tester,
      () => find.text(CampusSubmissionMessages.appointmentUncertain)
          .evaluate()
          .isNotEmpty,
    );
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 1);
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.textContaining('connectionError'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(harness.countOf('SaveAppointment'), 1);
  });

  harness.widgetTest(
    'pre-dispatch auth failure makes zero requests and retry is not treated as a duplicate',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');
    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': kCampusUserId,
      'lpu_deviceId': kCampusDeviceId,
      'lpu_user': '{"StudentName":"Synthetic Student"}',
    });
    await tapSlotBook(tester);
    await pumpUntil(
      tester,
      () => find.text(CampusSubmissionMessages.signInAgain)
          .evaluate()
          .isNotEmpty,
    );
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 0);
    expect(find.byType(AlertDialog), findsNothing);

    FlutterSecureStorage.setMockInitialValues({
      'lpu_userId': kCampusUserId,
      'lpu_token': kCampusToken,
      'lpu_deviceId': kCampusDeviceId,
      'lpu_user': '{"StudentName":"Synthetic Student"}',
    });
    harness.transport.handler = (options) async {
      if (options.uri.path.contains('/SaveAppointment')) {
        return jsonBody({
          'SaveAppointmentResult': {'ReturnValue': true},
        });
      }
      return defaultCampusHandler(options);
    };
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    expect(find.text('Previous booking unconfirmed'), findsNothing);
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);
    await settleFrames(tester);
    expect(harness.countOf('SaveAppointment'), 1);
  });

  harness.widgetTest(
    'late slot responses from a previous doctor sheet are ignored',
    {
      'doctors': [
        {'DoctorName': 'Dr. Alpha', 'UmsId': 'DOC-A'},
        {'DoctorName': 'Dr. Beta', 'UmsId': 'DOC-B'},
      ],
    },
    (tester) async {
    useLargeSurface(tester);
    final alphaGate = Completer<ResponseBody>();
    harness.transport.handler = (options) {
      if (options.uri.path.contains('/GetDoctorData')) {
        if (options.uri.path.contains('/DOC-A/')) return alphaGate.future;
        return Future<ResponseBody>.value(jsonBody([
          {
            'Day': 'Tuesday',
            'FromTime': '11:00',
            'ToTime': '11:30',
            'Name': 'Slot Beta',
          },
        ]));
      }
      return defaultCampusHandler(options);
    };
    await pumpDoctor(tester);
    await pumpUntil(
      tester,
      () => find.text('Dr. Alpha').evaluate().isNotEmpty,
    );
    await tester.tap(find.text('Dr. Alpha'));
    await settleFrames(tester);
    await pumpUntil(
      tester,
      () => harness.countOf('GetDoctorData') == 1,
    );
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    // Dismiss the sheet while its slot request is still in flight.
    await tester.tapAt(const Offset(10, 10));
    await settleFrames(tester);
    await pumpUntil(
      tester,
      () => find.text('Change date').evaluate().isEmpty,
    );

    await openDoctor(tester, 'Dr. Beta');
    await pumpUntil(
      tester,
      () => find.text('Slot Beta').evaluate().isNotEmpty,
    );
    expect(find.text('11:00 - 11:30'), findsOneWidget);
    expect(harness.countOf('GetDoctorData'), 2);

    alphaGate.complete(jsonBody([
      {
        'Day': 'Monday',
        'FromTime': '09:00',
        'ToTime': '09:30',
        'Name': 'Stale Slot Alpha',
      },
    ]));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Stale Slot Alpha'), findsNothing);
    expect(find.text('Slot Beta'), findsOneWidget);
    expect(harness.countOf('GetDoctorData'), 2);
  });

  harness.widgetTest(
    'disposal during pending booking is lifecycle-safe',
    {'doctors': [syntheticDoctor]},
    (tester) async {
    useLargeSurface(tester);
    await pumpDoctor(tester);
    await openDoctor(tester, 'Dr. Synthetic');
    final gate = Completer<ResponseBody>();
    harness.transport.handler = (options) {
      if (options.uri.path.contains('/SaveAppointment')) return gate.future;
      return defaultCampusHandler(options);
    };
    await tapSlotBook(tester);
    await confirmBookingDialog(tester);
    await pumpUntil(tester, () => harness.countOf('SaveAppointment') == 1);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('gone'))),
    );
    await tester.pump();
    gate.complete(jsonBody({
      'SaveAppointmentResult': {'ReturnValue': true},
    }));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(harness.countOf('SaveAppointment'), 1);
    expect(find.text('gone'), findsOneWidget);
  });
}
