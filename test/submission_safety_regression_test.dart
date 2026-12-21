import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/submission_controller.dart';
import 'package:lpu_touch/core/submission/submission_outcome.dart';
import 'package:lpu_touch/core/submission/submission_state.dart';
import 'package:lpu_touch/services/api_client.dart';

const String _rejection = 'The server rejected the request.';
const String _uncertain = "We couldn't confirm the request.";

ApiException _httpError(int status, {dynamic body}) => ApiException(
      'Server error ($status)',
      statusCode: status,
      body: body,
      failureKind: ApiFailureKind.http,
    );

void main() {
  group('E. submission foundation corrections', () {
    test('01. HTTP 408/409 classify uncertain, not rejection', () {
      for (final status in [408, 409]) {
        final outcome = classifySubmissionError(
          _httpError(status, body: {'message': 'Conflict'}),
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
        );
        expect(outcome.isUncertain, isTrue, reason: 'status $status');
        expect(outcome.isRejection, isFalse, reason: 'status $status');
        expect(outcome.message, _uncertain);
      }
    });

    test('02. verified 4xx rejections remain confirmed rejections', () {
      for (final status in [400, 403, 404, 422]) {
        final outcome = classifySubmissionError(
          _httpError(status, body: {'message': 'Invalid leave dates'}),
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
        );
        expect(outcome.isRejection, isTrue, reason: 'status $status');
        expect(outcome.message, 'Invalid leave dates', reason: 'status $status');
      }
    });

    test('03. pre-dispatch failures remain distinct and safely retryable', () {
      final cases = [
        const ApiException(
          'Not logged in',
          statusCode: 401,
          isSessionExpired: true,
          failureKind: ApiFailureKind.unauthorized,
        ),
        const ApiException(
          'Could not obtain mobile API token',
          failureKind: ApiFailureKind.unknown,
        ),
        const ApiException(
          'Not logged in',
          statusCode: 401,
          failureKind: ApiFailureKind.unauthorized,
        ),
      ];
      for (final error in cases) {
        final outcome = classifySubmissionError(
          error,
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
          preDispatchMessage: 'Please sign in again.',
        );
        expect(outcome.isPreDispatchFailure, isTrue, reason: error.message);
        expect(outcome.message, 'Please sign in again.');
      }
    });

    test('04. arbitrary/sensitive server text never becomes a user message', () {
      const sensitiveValues = [
        'OTP 123456',
        'OTP-654321',
        'token=abc123secret',
        'secret_token_ABC123',
        'SYN-TOKEN',
        'RegNo 12345678',
        'Registration number 12345678',
        'Student ID 12345678',
        'Call 9876543210',
        'Phone 98765 43210',
        '{"otp":"123456"}',
        '[{"token":"abc"}]',
        '<DocumentElement><Token>x</Token></DocumentElement>',
        'DioException SECRET_RAW_DETAILS stackTrace',
        'StateError: null check operator used',
        'user@example.com',
        'https://example.com/leaves?token=abc',
        'abcdef1234567890',
        'ABCD1234EFGH5678',
        'credit card 4111111111111111',
      ];
      for (final raw in sensitiveValues) {
        final responseOutcome = classifySubmissionResponse(
          {'status': 'error', 'message': raw},
          successMessage: 'Success.',
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
        );
        expect(responseOutcome.isRejection, isTrue, reason: raw);
        expect(responseOutcome.message, _rejection, reason: raw);

        final errorOutcome = classifySubmissionError(
          _httpError(400, body: {'message': raw}),
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
        );
        expect(errorOutcome.isRejection, isTrue, reason: raw);
        expect(errorOutcome.message, _rejection, reason: raw);
      }
    });

    test('05. verified safe server validation messages are retained', () {
      for (final safe in [
        'Invalid leave dates',
        'Select a valid option',
        'Please enter a reason',
      ]) {
        final outcome = classifySubmissionResponse(
          {'status': 'error', 'message': safe},
          successMessage: 'Success.',
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
        );
        expect(outcome.isRejection, isTrue);
        expect(outcome.message, safe);
      }
    });

    test('06. failure tokens do not surface as user messages', () {
      final outcome = classifySubmissionResponse(
        {'ReturnValue': 'false'},
        successMessage: 'Success.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(outcome.isRejection, isTrue);
      expect(outcome.message, _rejection);
    });

    test('07. quiz result pair only treats explicit success as success', () {
      final success = classifyQuizSubmissionResponse(
        returnValue: '1',
        returnValue2: 'Saved',
        successMessage: 'Quiz submitted successfully.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(success.isSuccess, isTrue);
      expect(success.message, 'Quiz submitted successfully.');

      final lowerCaseSuccess = classifyQuizSubmissionResponse(
        returnValue: 'true',
        returnValue2: '',
        successMessage: 'Quiz submitted successfully.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(lowerCaseSuccess.isSuccess, isTrue);

      final rejection = classifyQuizSubmissionResponse(
        returnValue: '0',
        returnValue2: 'Invalid option selected',
        successMessage: 'Quiz submitted successfully.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(rejection.isRejection, isTrue);
      expect(rejection.message, 'Invalid option selected');

      final messageOnly = classifyQuizSubmissionResponse(
        returnValue: '',
        returnValue2: 'Request received',
        successMessage: 'Quiz submitted successfully.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(messageOnly.isUncertain, isTrue);
      expect(messageOnly.isSuccess, isFalse);

      final empty = classifyQuizSubmissionResponse(
        returnValue: '',
        returnValue2: '',
        successMessage: 'Quiz submitted successfully.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(empty.isUncertain, isTrue);

      final sensitiveFailure = classifyQuizSubmissionResponse(
        returnValue: 'false',
        returnValue2: 'OTP 654321 token=SECRET',
        successMessage: 'Quiz submitted successfully.',
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
      );
      expect(sensitiveFailure.isRejection, isTrue);
      expect(sensitiveFailure.message, _rejection);

      for (final unknown in ['', 'Request received', 'Not sure', 'OTP sent']) {
        final outcome = classifyQuizSubmissionResponse(
          returnValue: unknown,
          returnValue2: '',
          successMessage: 'Quiz submitted successfully.',
          rejectionFallback: _rejection,
          uncertainMessage: _uncertain,
        );
        expect(outcome.isUncertain, isTrue, reason: unknown);
        expect(outcome.isSuccess, isFalse, reason: unknown);
      }
    });

    test('08. pre-dispatch outcome releases guard for deliberate retry',
        () async {
      final controller = SubmissionController();
      addTearDown(controller.dispose);
      final preDispatch = classifySubmissionError(
        const ApiException(
          'Not logged in',
          statusCode: 401,
          failureKind: ApiFailureKind.unauthorized,
        ),
        rejectionFallback: _rejection,
        uncertainMessage: _uncertain,
        preDispatchMessage: 'Please sign in again.',
      );
      final first = await controller.run(() async => preDispatch);
      expect(first?.isPreDispatchFailure, isTrue);
      expect(controller.status, SubmissionStatus.rejected);
      expect(controller.isBusy, isFalse);

      final retry = await controller.run(
        () async => const SubmissionOutcome.confirmedSuccess('Recovered.'),
      );
      expect(retry?.isSuccess, isTrue);
      expect(controller.status, SubmissionStatus.succeeded);
    });
  });
}
