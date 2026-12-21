import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/campus/campus_submission_support.dart';
import 'package:lpu_touch/core/submission/submission_outcome.dart';
import 'package:lpu_touch/services/api_client.dart';

ApiException _httpError(int status, {Object? body}) => ApiException(
      'Server error ($status)',
      statusCode: status,
      body: body,
      failureKind: ApiFailureKind.http,
    );

void main() {
  group('appointment response classification', () {
    test('accepts only explicit confirmed success values', () {
      for (final value in [true, 1, '1', 'true', 'True', 'success']) {
        final outcome = classifyAppointmentResponse({
          'SaveAppointmentResult': {'ReturnValue': value},
        });
        expect(outcome.kind, SubmissionOutcomeKind.confirmedSuccess,
            reason: 'value=$value');
        expect(outcome.message, CampusSubmissionMessages.appointmentSuccess);
      }
    });

    test('classifies explicit rejections', () {
      for (final value in [false, 0, '0', 'false', 'Failed', 'Invalid slot']) {
        final outcome = classifyAppointmentResponse({
          'SaveAppointmentResult': {'ReturnValue': value},
        });
        expect(outcome.kind, SubmissionOutcomeKind.confirmedRejection,
            reason: 'value=$value');
      }
    });

    test('keeps arbitrary/empty/message-only results uncertain', () {
      for (final response in <dynamic>[
        null,
        '',
        <dynamic>[],
        <String, dynamic>{},
        {'SaveAppointmentResult': {}},
        {'SaveAppointmentResult': {'ReturnValue': ''}},
        {'SaveAppointmentResult': {'ReturnValue': 'Appointment request seen'}},
        {'SaveAppointmentResult': {'ReturnValue': '12345'}},
        {'message': 'Request received'},
      ]) {
        final outcome = classifyAppointmentResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'response=$response');
        expect(outcome.message, CampusSubmissionMessages.appointmentUncertain);
      }
    });

    test('error classification preserves rejection, uncertainty and '
        'pre-dispatch distinctions', () {
      final rejected = classifyCampusSubmissionError(
        _httpError(400, body: {'message': 'Doctor unavailable'}),
        rejectionFallback: CampusSubmissionMessages.appointmentRejection,
        uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
      );
      expect(rejected.kind, SubmissionOutcomeKind.confirmedRejection);
      expect(rejected.message, 'Doctor unavailable');

      final unsafeRejected = classifyCampusSubmissionError(
        _httpError(422, body: {'message': 'AccessToken=secret-token-123'}),
        rejectionFallback: CampusSubmissionMessages.appointmentRejection,
        uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
      );
      expect(unsafeRejected.kind, SubmissionOutcomeKind.confirmedRejection);
      expect(unsafeRejected.message,
          CampusSubmissionMessages.appointmentRejection);

      for (final error in [
        _httpError(408),
        _httpError(409),
        _httpError(500),
        const ApiException('timeout', failureKind: ApiFailureKind.timeout),
        const ApiException('network', failureKind: ApiFailureKind.connection),
      ]) {
        final outcome = classifyCampusSubmissionError(
          error,
          rejectionFallback: CampusSubmissionMessages.appointmentRejection,
          uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
        );
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'error=$error');
        expect(
            outcome.message, CampusSubmissionMessages.appointmentUncertain);
      }

      final preDispatch = classifyCampusSubmissionError(
        kCampusNotLoggedInError,
        rejectionFallback: CampusSubmissionMessages.appointmentRejection,
        uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
        preDispatchMessage: CampusSubmissionMessages.signInAgain,
      );
      expect(preDispatch.kind, SubmissionOutcomeKind.preDispatchFailure);
      expect(preDispatch.message, CampusSubmissionMessages.signInAgain);
    });
  });

  group('visitor pass response classification', () {
    test('creation requires strict explicit markers', () {
      for (final response in [
        {'success': true},
        {'Status': 'success'},
        {'Result': 'submitted successfully'},
      ]) {
        final outcome = classifyVisitorPassCreationResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.confirmedSuccess,
            reason: 'response=$response');
        expect(outcome.message, CampusSubmissionMessages.visitorCreated);
      }

      for (final response in <dynamic>[
        <String, dynamic>{},
        {'message': 'Request received'},
        {'ReturnValue': 'some arbitrary text'},
        {'status': 'pending'},
      ]) {
        final outcome = classifyVisitorPassCreationResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'response=$response');
        expect(outcome.message, CampusSubmissionMessages.visitorUncertain);
      }

      final rejected = classifyVisitorPassCreationResponse({
        'success': false,
        'message': 'Invalid visitor details',
      });
      expect(rejected.kind, SubmissionOutcomeKind.confirmedRejection);
      expect(rejected.message, 'Invalid visitor details');

      final sanitized = classifyVisitorPassCreationResponse({
        'success': false,
        'message': 'Invalid visitor phone',
      });
      expect(sanitized.kind, SubmissionOutcomeKind.confirmedRejection);
      expect(
          sanitized.message, CampusSubmissionMessages.visitorRejection);
    });

    test('cancellation uses strict nested result markers', () {
      final success = classifyVisitorPassCancellationResponse({
        'UpdateVisitorPassResult': {'ReturnValue': true},
      });
      expect(success.kind, SubmissionOutcomeKind.confirmedSuccess);
      expect(success.message, CampusSubmissionMessages.visitorCancelled);

      final rejected = classifyVisitorPassCancellationResponse({
        'UpdateVisitorPassResult': {'ReturnValue': false},
      });
      expect(rejected.kind, SubmissionOutcomeKind.confirmedRejection);
      expect(rejected.message,
          CampusSubmissionMessages.visitorCancelRejection);

      for (final response in <dynamic>[
        <String, dynamic>{},
        {'UpdateVisitorPassResult': {}},
        {'UpdateVisitorPassResult': {'ReturnValue': 'done maybe'}},
        {'UpdateVisitorPassResult': {'ReturnValue': ''}},
      ]) {
        final outcome = classifyVisitorPassCancellationResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'response=$response');
        expect(outcome.message,
            CampusSubmissionMessages.visitorCancelUncertain);
      }
    });
  });

  group('laundry response classification', () {
    test('save requires a non-empty documented qrCodeString', () {
      final success = classifyLaundrySaveResponse({
        'item1': [
          {
            'qrCodeString': 'SYN-QR-VALUE',
            'message': 'Generated',
          },
        ],
      });
      expect(success.kind, SubmissionOutcomeKind.confirmedSuccess);
      expect(success.message, CampusSubmissionMessages.laundrySubmitted);
      expect(success.message.contains('SYN-QR-VALUE'), isFalse);

      final messageOnly = classifyLaundrySaveResponse({
        'item1': [
          {'qrCodeString': '', 'message': 'Request received'},
        ],
      });
      expect(messageOnly.kind, SubmissionOutcomeKind.uncertain);
      expect(messageOnly.message, CampusSubmissionMessages.laundryUncertain);

      final rowRejection = classifyLaundrySaveResponse({
        'item1': [
          {'qrCodeString': 'SYN-QR-VALUE', 'message': 'Invalid item count'},
        ],
      });
      expect(rowRejection.kind, SubmissionOutcomeKind.confirmedRejection);

      for (final response in <dynamic>[
        null,
        <String, dynamic>{},
        {'item1': <dynamic>[]},
        {'item1': [<String, dynamic>{}]},
        {'message': 'Submitted'},
      ]) {
        final outcome = classifyLaundrySaveResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'response=$response');
      }
    });

    test('cancellation requires strict explicit success markers', () {
      final success = classifyLaundryCancelResponse({'success': true});
      expect(success.kind, SubmissionOutcomeKind.confirmedSuccess);
      expect(success.message, CampusSubmissionMessages.laundryCancelled);

      final rejected = classifyLaundryCancelResponse({
        'Error': 'Unable to cancel',
      });
      expect(rejected.kind, SubmissionOutcomeKind.confirmedRejection);

      for (final response in <dynamic>[
        null,
        <String, dynamic>{},
        {'ReturnValue': 'some text'},
        {'message': 'Request received'},
        {'status': 'unknown'},
      ]) {
        final outcome = classifyLaundryCancelResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'response=$response');
        expect(outcome.message,
            CampusSubmissionMessages.laundryCancelUncertain);
      }
    });
  });

  group('mess scan response classification', () {
    test('accepts a documented mealDate/mealTime row only', () {
      final byDate = classifyMessScanResponse({
        'item1': [
          {
            'mealDate': '2026-12-21',
            'mealTime': '13:00',
            'studentName': 'Synthetic Student',
          },
        ],
      });
      expect(byDate.kind, SubmissionOutcomeKind.confirmedSuccess);
      expect(byDate.message, CampusSubmissionMessages.messSuccess);
      expect(byDate.message.contains('Synthetic Student'), isFalse);
      expect(byDate.message.contains('2026-12-21'), isFalse);

      final byTime = classifyMessScanResponse({
        'item1': [
          {'mealTime': '13:00'},
        ],
      });
      expect(byTime.kind, SubmissionOutcomeKind.confirmedSuccess);
    });

    test('message-only/empty/failure responses stay conservative', () {
      final rejected = classifyMessScanResponse({
        'item1': [
          {'mealDate': '2026-12-21', 'message': 'Invalid meal scan'},
        ],
      });
      expect(rejected.kind, SubmissionOutcomeKind.confirmedRejection);

      for (final response in <dynamic>[
        null,
        <String, dynamic>{},
        {'item1': <dynamic>[]},
        {'item1': [<String, dynamic>{}]},
        {'item1': [{'message': 'Request received'}]},
        {'success': true},
      ]) {
        final outcome = classifyMessScanResponse(response);
        expect(outcome.kind, SubmissionOutcomeKind.uncertain,
            reason: 'response=$response');
        expect(outcome.message, CampusSubmissionMessages.messUncertain);
      }
    });
  });

  group('record and input helpers', () {
    test('record id lookup preserves existing key order', () {
      expect(
          visitorPassRecordId({
            'VisitorID': ' VIP-1 ',
            'Id': 'ignored',
          }),
          'VIP-1');
      expect(visitorPassRecordId({'GatePassNo': 'GP-9'}), 'GP-9');
      expect(visitorPassRecordId({'Other': 'x'}), isNull);

      expect(laundryRecordId({'Id': ' L-1 ', 'laundryId': 'ignored'}), 'L-1');
      expect(laundryRecordId({'laundryId': ' L-2'}), 'L-2');
      expect(laundryRecordId({'Other': 'x'}), isNull);
    });

    test('visitor cancelled evidence requires a definite cancelled value', () {
      expect(isVisitorPassCancelled({'IsCancelled': true}), isTrue);
      expect(isVisitorPassCancelled({'IsCancelled': 'true'}), isTrue);
      expect(isVisitorPassCancelled({'IsCancelled': '1'}), isTrue);
      expect(isVisitorPassCancelled({'IsCancelled': false}), isFalse);
      expect(isVisitorPassCancelled({'IsCancelled': 'false'}), isFalse);
      expect(isVisitorPassCancelled({'IsCancelled': '0'}), isFalse);
      expect(isVisitorPassCancelled({'IsCancelled': ''}), isFalse);
      expect(isVisitorPassCancelled({}), isFalse);
    });

    test('laundry builder skips empty/zero and rejects invalid quantities', () {
      final built = buildLaundryItems({
        'ITEM-1': ' 2 ',
        'ITEM-2': '',
        'ITEM-3': '0',
        'ITEM-4': '1',
      });
      expect(built.error, isNull);
      expect(built.items, [
        {'itemId': 'ITEM-1', 'itemCount': '2'},
        {'itemId': 'ITEM-4', 'itemCount': '1'},
      ]);
      expect(() => built.items.add({'itemId': 'x', 'itemCount': '1'}),
          throwsUnsupportedError);
      expect(() => built.items.first['itemCount'] = '9',
          throwsUnsupportedError);

      expect(buildLaundryItems({'': '1'}).error, isNotNull);
      expect(buildLaundryItems({'ITEM': '-1'}).error, isNotNull);
      expect(buildLaundryItems({'ITEM': 'abc'}).error, isNotNull);
      expect(buildLaundryItems({'ITEM': '1.5'}).error, isNotNull);
      expect(buildLaundryItems({'ITEM': '', 'ITEM2': '0'}).error, isNotNull);
    });

    test('mess fingerprint is stable, distinct and does not retain raw code',
        () {
      final a = messScanFingerprint('SYN-RAW-QR-ALPHA');
      final aAgain = messScanFingerprint('SYN-RAW-QR-ALPHA');
      final b = messScanFingerprint('SYN-RAW-QR-BETA');
      expect(a, aAgain);
      expect(a, isNot(b));
      expect(a.contains('SYN-RAW'), isFalse);
      expect(a, matches(RegExp(r'^\d+:[0-9a-f]{8}$')));
    });
  });
}
