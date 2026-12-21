import 'package:url_launcher/url_launcher.dart';

import '../submission_outcome.dart';

/// Student-facing messages for financial workflows. All messages are local
/// and sanitized; raw server response text, URLs, payloads and exceptions are
/// never interpolated into them.
const String kFeeConsentSuccessMessage =
    'Fee payment date confirmation submitted.';
const String kFeeConsentRejectionFallback =
    'The fee payment date confirmation was not accepted. Please try again.';
const String kFeeConsentUncertainMessage =
    "We couldn't confirm your fee payment date. Please check your fee status before trying again.";

const String kFeeUndertakingSuccessMessage =
    'Fee undertaking submitted successfully.';
const String kFeeUndertakingRejectionFallback =
    'The fee undertaking was not accepted. Please check your details and try again.';
const String kFeeUndertakingUncertainMessage =
    "We couldn't confirm your fee undertaking. Please check your fee status before submitting again.";

const String kFeeExtensionSuccessMessage =
    'Fee extension request submitted successfully.';
const String kFeeExtensionRejectionFallback =
    'The fee extension request was not accepted. Please check your details and try again.';
const String kFeeExtensionUncertainMessage =
    "We couldn't confirm your fee extension request. Please check your fee extension requests before submitting again.";

const String kFeeExtensionConsentSuccessMessage =
    'Fee extension confirmation submitted successfully.';
const String kFeeExtensionConsentRejectionFallback =
    'The fee extension confirmation was not accepted. Please try again.';
const String kFeeExtensionConsentUncertainMessage =
    "We couldn't confirm the fee extension confirmation. Please check your fee extension requests before trying again.";

const String kFinanceUnauthorizedMessage =
    'Your session expired. Please sign in again.';
const String kFinancePreDispatchMessage = 'Please sign in again and try again.';

const String kPaymentLinkReadyMessage =
    'Payment link generated. Opening or copying the link does not confirm payment; after paying, check your fee status for confirmation.';
const String kPaymentLinkLaunchFailedMessage =
    'Payment link generated, but the browser could not be opened. After paying, check your fee status for confirmation.';
const String kPaymentLinkInvalidMessage =
    "We couldn't confirm a valid payment link. No payment has been made. Please check your fee status before trying again.";
const String kPaymentLinkUncertainMessage =
    "We couldn't confirm whether a payment link was generated. No payment has been made. Please check your fee status before trying again.";
const String kPaymentLinkRejectionFallback =
    'Could not generate a payment link. Please try again.';
const String kPaymentLinkStaleMessage =
    'Fee details changed while the payment link was being generated. No browser was opened. Please review the updated fee details and try again.';

typedef PaymentLinkLauncher = Future<bool> Function(Uri uri);

/// Opens a validated payment destination in the external browser.
Future<bool> launchExternalPaymentLink(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

SubmissionOutcome classifyFinanceResponse(
  dynamic response, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  return classifySubmissionResponse(
    response,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
}

SubmissionOutcome classifyFinanceError(
  Object error, {
  required String rejectionFallback,
  required String uncertainMessage,
  String unauthorizedMessage = kFinanceUnauthorizedMessage,
  String preDispatchMessage = kFinancePreDispatchMessage,
}) {
  return classifySubmissionError(
    error,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
    unauthorizedMessage: unauthorizedMessage,
    preDispatchMessage: preDispatchMessage,
  );
}

/// Validates an externally opened payment destination.
///
/// Only absolute `http`/`https` URLs with a host are accepted. Relative,
/// malformed, whitespace/control-containing and dangerous-scheme destinations
/// (`javascript:`, `data:`, `file:`, `intent:`, custom schemes, embedded
/// credentials) are rejected. No host allowlist is invented.
Uri? parseSafePaymentLinkUri(dynamic raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty || text.length > 4096) return null;
  for (final unit in text.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return null;
  }
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') return null;
  if (uri.userInfo.isNotEmpty) return null;
  return uri;
}

class PaymentLinkClassification {
  final SubmissionOutcome outcome;
  final Uri? uri;

  const PaymentLinkClassification({
    required this.outcome,
    required this.uri,
  });
}

/// Classifies the `GetDEPaymentLink` response conservatively.
///
/// A valid `paymentLink` is evidence that a link was returned, never evidence
/// that a payment happened. Explicit failure markers reject; explicit success
/// without a valid link, message-only, empty, malformed or unknown responses
/// stay uncertain.
PaymentLinkClassification classifyPaymentLinkResponse(
  dynamic response, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
  required String invalidLinkMessage,
}) {
  final base = classifySubmissionResponse(
    response,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  if (base.isRejection) {
    return PaymentLinkClassification(outcome: base, uri: null);
  }

  Map<dynamic, dynamic>? map;
  if (response is Map) {
    map = response;
    final nested = map['feeDetails'];
    if (nested is Map) {
      map = nested;
      final nestedBase = classifySubmissionResponse(
        nested,
        successMessage: successMessage,
        rejectionFallback: rejectionFallback,
        uncertainMessage: uncertainMessage,
      );
      if (nestedBase.isRejection) {
        return PaymentLinkClassification(outcome: nestedBase, uri: null);
      }
    }
  }
  final rawLink = map?['paymentLink'] ?? map?['PaymentLink'];
  final uri = parseSafePaymentLinkUri(rawLink);
  if (uri != null) {
    return PaymentLinkClassification(
      outcome: SubmissionOutcome.confirmedSuccess(successMessage),
      uri: uri,
    );
  }

  if (base.isSuccess) {
    return PaymentLinkClassification(
      outcome: SubmissionOutcome.uncertain(invalidLinkMessage),
      uri: null,
    );
  }
  if (rawLink is String && rawLink.trim().isNotEmpty) {
    return PaymentLinkClassification(
      outcome: SubmissionOutcome.uncertain(invalidLinkMessage),
      uri: null,
    );
  }
  return PaymentLinkClassification(
    outcome: SubmissionOutcome.uncertain(uncertainMessage),
    uri: null,
  );
}
