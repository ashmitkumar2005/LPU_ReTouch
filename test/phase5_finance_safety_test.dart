import 'package:flutter_test/flutter_test.dart';

import 'package:lpu_touch/core/submission/finance/finance_safety.dart';
import 'package:lpu_touch/services/api_client.dart';

ApiException _http(int status, {dynamic body}) => ApiException(
      'Server error ($status)',
      statusCode: status,
      body: body,
      failureKind: ApiFailureKind.http,
    );

void main() {
  group('Phase 05B.3 finance safety helpers', () {
    test('explicit success marker is confirmed with local message', () {
      final outcome = classifyFinanceResponse(
        {'status': 'success', 'message': 'raw server text'},
        successMessage: kFeeUndertakingSuccessMessage,
        rejectionFallback: kFeeUndertakingRejectionFallback,
        uncertainMessage: kFeeUndertakingUncertainMessage,
      );
      expect(outcome.isSuccess, isTrue);
      expect(outcome.message, kFeeUndertakingSuccessMessage);
    });

    test('documented message-only response remains uncertain, never success',
        () {
      for (final response in <dynamic>[
        {'message': 'Submitted'},
        {'message': 'Fee undertaking saved'},
        {'Message': 'Done'},
        null,
        '',
        <dynamic>[],
        <String, dynamic>{},
      ]) {
        final outcome = classifyFinanceResponse(
          response,
          successMessage: kFeeUndertakingSuccessMessage,
          rejectionFallback: kFeeUndertakingRejectionFallback,
          uncertainMessage: kFeeUndertakingUncertainMessage,
        );
        expect(outcome.isSuccess, isFalse, reason: '$response');
        expect(outcome.isUncertain, isTrue, reason: '$response');
        expect(outcome.message, kFeeUndertakingUncertainMessage);
      }
    });

    test('rejection markers classify rejection with safe server message', () {
      final safe = classifyFinanceResponse(
        {'status': 'error', 'message': 'Invalid fee head'},
        successMessage: kFeeExtensionSuccessMessage,
        rejectionFallback: kFeeExtensionRejectionFallback,
        uncertainMessage: kFeeExtensionUncertainMessage,
      );
      expect(safe.isRejection, isTrue);
      expect(safe.message, 'Invalid fee head');

      const sensitive =
          'token=SYN-TOKEN RegNo 12345678 DioException https://pay.example/?x=1';
      final sanitized = classifyFinanceResponse(
        {'status': 'error', 'message': sensitive},
        successMessage: kFeeExtensionSuccessMessage,
        rejectionFallback: kFeeExtensionRejectionFallback,
        uncertainMessage: kFeeExtensionUncertainMessage,
      );
      expect(sanitized.isRejection, isTrue);
      expect(sanitized.message, kFeeExtensionRejectionFallback);
    });

    test('errors: timeout, connection, 5xx, 408/409 are uncertain', () {
      final errors = <Object>[
        _http(408),
        _http(409),
        _http(500),
        _http(503),
        const ApiException('timeout', failureKind: ApiFailureKind.timeout),
        const ApiException('connection', failureKind: ApiFailureKind.connection),
        StateError('raw exception text'),
      ];
      for (final error in errors) {
        final outcome = classifyFinanceError(
          error,
          rejectionFallback: kFeeConsentRejectionFallback,
          uncertainMessage: kFeeConsentUncertainMessage,
        );
        expect(outcome.isUncertain, isTrue, reason: '$error');
        expect(outcome.message, kFeeConsentUncertainMessage);
      }
    });

    test('errors: 4xx rejection and pre-dispatch credential failure are distinct',
        () {
      final rejected = classifyFinanceError(
        _http(400, body: {'message': 'Invalid date'}),
        rejectionFallback: kFeeConsentRejectionFallback,
        uncertainMessage: kFeeConsentUncertainMessage,
      );
      expect(rejected.isRejection, isTrue);
      expect(rejected.message, 'Invalid date');

      final preDispatch = classifyFinanceError(
        const ApiException('Could not obtain mobile API token'),
        rejectionFallback: kFeeConsentRejectionFallback,
        uncertainMessage: kFeeConsentUncertainMessage,
      );
      expect(preDispatch.isPreDispatchFailure, isTrue);
      expect(preDispatch.message, kFinancePreDispatchMessage);
    });

    test('safe payment link URL validation rejects malformed/dangerous schemes',
        () {
      expect(parseSafePaymentLinkUri('https://pay.example.test/c?x=1'), isNotNull);
      expect(parseSafePaymentLinkUri('http://pay.example.test/c'), isNotNull);
      expect(
        parseSafePaymentLinkUri('https://any-host.example/pay'),
        isNotNull,
        reason: 'no host allowlist is invented',
      );

      for (final raw in <dynamic>[
        null,
        123,
        '',
        '   ',
        'pay.example.test/c',
        '/relative/path',
        'javascript:alert(1)',
        'data:text/html,<script>alert(1)</script>',
        'file:///tmp/payment.html',
        'intent://pay#Intent;scheme=https;end',
        'ftp://pay.example.test/link',
        'mailto:pay@example.test',
        'https://',
        'https://pay.example.test/path with space',
        'https://user:pass@pay.example.test/pay',
        'https://pay.example.test/\nnext',
      ]) {
        expect(parseSafePaymentLinkUri(raw), isNull, reason: '$raw');
      }
    });

    test('payment link response: valid link is link-ready, not payment success',
        () {
      final result = classifyPaymentLinkResponse(
        {
          'feeDetails': {
            'message': 'ok',
            'paymentLink': 'https://pay.example.test/checkout?session=SYN',
          },
        },
        successMessage: kPaymentLinkReadyMessage,
        rejectionFallback: kPaymentLinkRejectionFallback,
        uncertainMessage: kPaymentLinkUncertainMessage,
        invalidLinkMessage: kPaymentLinkInvalidMessage,
      );
      expect(result.outcome.isSuccess, isTrue);
      expect(result.uri, isNotNull);
      expect(result.uri!.host, 'pay.example.test');
      expect(result.outcome.message, kPaymentLinkReadyMessage);
      expect(result.outcome.message.toLowerCase(), isNot(contains('payment successful')));
      expect(result.outcome.message, contains('does not confirm payment'));
    });

    test('payment link response: failure, missing or invalid link is rejected/uncertain',
        () {
      final rejected = classifyPaymentLinkResponse(
        {'status': 'error', 'message': 'Invalid fee details'},
        successMessage: kPaymentLinkReadyMessage,
        rejectionFallback: kPaymentLinkRejectionFallback,
        uncertainMessage: kPaymentLinkUncertainMessage,
        invalidLinkMessage: kPaymentLinkInvalidMessage,
      );
      expect(rejected.outcome.isRejection, isTrue);
      expect(rejected.outcome.message, 'Invalid fee details');
      expect(rejected.uri, isNull);

      final nestedRejected = classifyPaymentLinkResponse(
        {
          'feeDetails': {
            'message': 'Invalid fee details',
            'paymentLink': 'https://pay.example.test/checkout?session=SYN',
          },
        },
        successMessage: kPaymentLinkReadyMessage,
        rejectionFallback: kPaymentLinkRejectionFallback,
        uncertainMessage: kPaymentLinkUncertainMessage,
        invalidLinkMessage: kPaymentLinkInvalidMessage,
      );
      expect(nestedRejected.outcome.isRejection, isTrue);
      expect(nestedRejected.uri, isNull);

      for (final response in <dynamic>[
        {'message': 'ok'},
        {'feeDetails': {'message': 'ok', 'paymentLink': ''}},
        {'feeDetails': {'paymentLink': 'javascript:alert(1)'}},
        {'feeDetails': {'paymentLink': 'not a url'}},
        null,
        <dynamic>[],
      ]) {
        final result = classifyPaymentLinkResponse(
          response,
          successMessage: kPaymentLinkReadyMessage,
          rejectionFallback: kPaymentLinkRejectionFallback,
          uncertainMessage: kPaymentLinkUncertainMessage,
          invalidLinkMessage: kPaymentLinkInvalidMessage,
        );
        expect(result.outcome.isSuccess, isFalse, reason: '$response');
        expect(result.outcome.isUncertain, isTrue, reason: '$response');
        expect(result.uri, isNull, reason: '$response');
      }
    });
  });
}
