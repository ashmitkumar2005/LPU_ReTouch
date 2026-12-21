import '../../../models/model_utils.dart';
import '../submission_outcome.dart';

/// Narrow response-interpretation helpers for engagement/BackToBasics/RMS/
/// Feedback submissions.
///
/// These helpers only encode contracts already documented in
/// `docs/OFFICIAL_API_INVENTORY.md`. They never invent success from HTTP 200,
/// a missing field, an arbitrary message or malformed data. All messages
/// shown to students are locally controlled or sanitized by the shared
/// submission foundation.

// Student-facing local messages shared by the service classifiers and screens.
const String kEngagementAuthMessage =
    'Your session expired. Please sign in again before resubmitting.';

const String kRmsSuccessMessage = 'RMS request submitted successfully.';
const String kRmsRejectionMessage =
    'The server rejected the RMS request. Please check your entries and try again.';
const String kRmsUncertainMessage =
    "We couldn't confirm your RMS request submission. Check your request history before submitting again.";
const String kRmsPreDispatchMessage =
    'Could not submit the RMS request. Please check your connection and try again.';

const String kRmsRatingSuccessMessage = 'Rating submitted successfully.';
const String kRmsRatingRejectionMessage =
    'The server rejected your rating. Please try again.';
const String kRmsRatingUncertainMessage =
    "We couldn't confirm your rating submission. Check your request history before submitting again.";
const String kRmsRatingPreDispatchMessage =
    'Could not submit your rating. Please check your connection and try again.';

const String kGlFeedbackSuccessMessage = 'GL feedback submitted successfully.';
const String kGlFeedbackRejectionMessage =
    'The server rejected your GL feedback. Please check your answers and try again.';
const String kGlFeedbackUncertainMessage =
    "We couldn't confirm your GL feedback submission. Please check whether it was saved before submitting again.";
const String kGlFeedbackPreDispatchMessage =
    'Could not submit your GL feedback. Please check your connection and try again.';

const String kStudentFeedbackSuccessMessage = 'Saved successfully';
const String kStudentFeedbackRejectionMessage =
    'The server rejected your feedback. Please check your ratings and try again.';
const String kStudentFeedbackUncertainMessage =
    "We couldn't confirm your feedback submission. Please check before submitting again.";
const String kStudentFeedbackPreDispatchMessage =
    'Could not submit your feedback. Please check your connection and try again.';

const String kTdSuccessMessage = 'Answer submitted successfully.';
const String kTdRejectionMessage =
    'The server rejected your answer. Please check it and try again.';
const String kTdUncertainMessage =
    "We couldn't confirm your answer submission. Please check before submitting again.";
const String kTdPreDispatchMessage =
    'Could not submit your answer. Please check your connection and try again.';

const String kOdlSuccessMessage = 'ODL feedback submitted successfully.';
const String kOdlRejectionMessage =
    'The server rejected your ODL feedback. Please check your answers and try again.';
const String kOdlUncertainMessage =
    "We couldn't confirm your ODL feedback submission. Please check before submitting again.";
const String kOdlPreDispatchMessage =
    'Could not submit your ODL feedback. Please check your connection and try again.';

const String kSdcSuccessMessage = 'SDC feedback submitted successfully.';
const String kSdcRejectionMessage =
    'The server rejected your SDC feedback. Please check your answers and try again.';
const String kSdcUncertainMessage =
    "We couldn't confirm your SDC feedback submission. Please check before submitting again.";
const String kSdcPreDispatchMessage =
    'Could not submit your SDC feedback. Please check your connection and try again.';

const String kRefSuccessMessage = 'Reference feedback submitted successfully.';
const String kRefRejectionMessage =
    'The server rejected your reference feedback. Please check your entries and try again.';
const String kRefUncertainMessage =
    "We couldn't confirm your reference feedback submission. Please check before submitting again.";
const String kRefPreDispatchMessage =
    'Could not submit your reference feedback. Please check your connection and try again.';

const String kBasicsTopicSuccessMessage =
    'Topic answers submitted successfully.';
const String kBasicsTopicRejectionMessage =
    'The server rejected your topic answers. Please check your selections and try again.';
const String kBasicsTopicUncertainMessage =
    "We couldn't confirm your topic answers. Please check before submitting again.";
const String kBasicsTopicPreDispatchMessage =
    'Could not submit your topic answers. Please check your connection and try again.';

const String kBasicsTestSuccessMessage = 'Test submitted successfully.';
const String kBasicsTestRejectionMessage =
    'The server rejected your test submission. Please try again.';
const String kBasicsTestUncertainMessage =
    "We couldn't confirm your test submission. Please check before submitting again.";
const String kBasicsTestPreDispatchMessage =
    'Could not submit your test. Please check your connection and try again.';

const String kMarkReadSuccessMessage = 'Marked as read';
const String kMarkReadRejectionMessage =
    'Could not mark this topic as read. Please try again.';
const String kMarkReadUncertainMessage =
    "We couldn't confirm that this topic was marked as read.";

/// Parses an explicitly encoded boolean-like server flag without collapsing
/// missing/malformed values into `false`.
///
/// Returns `true` only for explicit true values, `false` only for explicit
/// false values, and `null` when the field is absent or unrecognised.
bool? parseExplicitFlag(dynamic value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is num) {
    if (value == 1) return true;
    if (value == 0) return false;
    return null;
  }
  if (value is String) {
    final token = value.trim().toLowerCase();
    if (token == 'true' || token == '1' || token == 'yes') return true;
    if (token == 'false' || token == '0' || token == 'no') return false;
  }
  return null;
}

/// Parses an explicit status flag from `{message, status}` payloads while
/// preserving a missing/unknown value as `null`.
bool? parseStatusFlag(dynamic value) {
  final flag = parseExplicitFlag(value);
  if (flag != null) return flag;
  if (value is String) {
    final token = value.trim().toLowerCase();
    if (token == 'success' ||
        token == 'successful' ||
        token == 'submitted' ||
        token == 'saved' ||
        token == 'ok') {
      return true;
    }
    if (token == 'fail' ||
        token == 'failed' ||
        token == 'failure' ||
        token == 'error' ||
        token == 'rejected' ||
        token == 'invalid') {
      return false;
    }
  }
  return null;
}

/// Parses a strictly numeric integer field (for example `ReturnValue`).
///
/// Returns `null` for missing, empty, non-integral or malformed values so
/// callers can distinguish "not provided" from numeric `0`/false.
int? parseStrictInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) {
    if (!value.isFinite) return null;
    if (value != value.truncateToDouble()) return null;
    return value.toInt();
  }
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }
  return null;
}

/// Extracts the first documented result row from an `item1` wrapper, a list
/// or a direct map. Returns `null` for containers without a map row.
Map<String, dynamic>? firstSubmissionRow(dynamic response) {
  if (response is Map) {
    final item1 = response['item1'];
    if (item1 is List) {
      if (item1.isEmpty) return null;
      return asMap(item1.first);
    }
    return asMap(response);
  }
  if (response is List) {
    if (response.isEmpty) return null;
    return asMap(response.first);
  }
  return null;
}

/// Documented BackToBasics response row:
/// `{item1: [{returnMessage, isSubmitted}]}`.
///
/// Success requires an explicit verified `isSubmitted == true`. An explicit
/// `false` is a confirmed rejection. Missing/malformed/unknown values remain
/// uncertain; `returnMessage` alone is never treated as success and is not
/// surfaced unsanitized.
({String message, bool? submitted, dynamic raw}) parseBasicsAttemptPayload(
  dynamic raw,
) {
  final row = firstSubmissionRow(raw);
  return (
    message: asString(row?['returnMessage']),
    submitted: parseExplicitFlag(row?['isSubmitted']),
    raw: raw,
  );
}

/// Classifies a BackToBasics attempt response (`submitBasicsTest` and
/// `submitBasicsTopicAttempt`) using only the documented `isSubmitted` flag.
SubmissionOutcome classifyBasicsAttemptResponse(
  dynamic response, {
  required String successMessage,
  required String rejectionMessage,
  required String uncertainMessage,
}) {
  final row = firstSubmissionRow(response);
  if (row == null) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  return classifyBasicsFlagResponse(
    parseExplicitFlag(row['isSubmitted']),
    successMessage: successMessage,
    rejectionMessage: rejectionMessage,
    uncertainMessage: uncertainMessage,
  );
}

/// Classifies an already-parsed BackToBasics/boolean success flag without
/// collapsing a missing flag into `false`.
SubmissionOutcome classifyBasicsFlagResponse(
  bool? submitted, {
  required String successMessage,
  required String rejectionMessage,
  required String uncertainMessage,
}) {
  if (submitted == true) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }
  if (submitted == false) {
    return SubmissionOutcome.confirmedRejection(rejectionMessage);
  }
  return SubmissionOutcome.uncertain(uncertainMessage);
}

/// Parses documented `{message, status}` response payloads without inventing
/// a fallback message or treating a message-only body as success.
({String message, bool? ok, dynamic raw}) parseStatusPayload(dynamic raw) {
  final root = asMap(raw);
  return (
    message: asString(root?['message']),
    ok: parseStatusFlag(root?['status']),
    raw: raw,
  );
}

/// Parses documented `{message}` response payloads while retaining the raw
/// structured response for classification by the caller.
({String message, dynamic raw}) parseMessagePayload(dynamic raw) {
  final root = asMap(raw);
  return (message: asString(root?['message']), raw: raw);
}

/// Classifies a documented numeric-success contract (`ReturnValue > 0`).
///
/// A present numeric value is authoritative: `> 0` confirmed success and
/// `<= 0` confirmed rejection. A missing/malformed numeric field stays
/// uncertain unless the response carries explicit verified failure markers;
/// a non-numeric legacy `ReturnValue` string is never promoted to success.
SubmissionOutcome classifyNumericSuccessResponse(
  dynamic raw, {
  required int? numericValue,
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  if (numericValue != null) {
    if (numericValue > 0) {
      return SubmissionOutcome.confirmedSuccess(successMessage);
    }
    return SubmissionOutcome.confirmedRejection(rejectionFallback);
  }
  final generic = classifySubmissionResponse(
    raw,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  if (generic.isRejection) return generic;
  return SubmissionOutcome.uncertain(uncertainMessage);
}

const Set<String> _explicitSuccessTokens = {
  'true',
  '1',
  'yes',
  'success',
  'successful',
  'successfully',
  'succeeded',
  'ok',
  'submitted',
  'saved',
  'accepted',
  'done',
  'completed',
  'applied',
  'valid',
  'allowed',
};

bool _hasStrictSuccessFlag(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value == 1;
  if (value is String) {
    final flag = parseStatusFlag(value);
    if (flag == true) return true;
    if (flag == false) return false;
    return _explicitSuccessTokens.contains(value.trim().toLowerCase());
  }
  return false;
}

bool _hasStrictRejectionFlag(dynamic value) {
  if (value is bool) return !value;
  if (value is num) return value <= 0;
  if (value is String) {
    final flag = parseStatusFlag(value);
    if (flag == false) return true;
    if (flag == true) return false;
    final token = value.trim().toLowerCase();
    return token == 'false' ||
        token == '0' ||
        token == 'no' ||
        token == 'invalid' ||
        token == 'rejected' ||
        token == 'fail' ||
        token == 'failed' ||
        token == 'failure' ||
        token == 'error' ||
        token == 'denied';
  }
  return false;
}

bool _hasStrictReturnValueSuccess(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value > 0;
  if (value is String) {
    final numeric = parseStrictInt(value);
    if (numeric != null) return numeric > 0;
    final token = value.trim().toLowerCase();
    return token == 'true' ||
        token == '1' ||
        token == 'yes' ||
        token == 'success' ||
        token == 'successful' ||
        token == 'submitted' ||
        token == 'saved' ||
        token == 'accepted' ||
        token == 'ok';
  }
  return false;
}

bool _hasStrictReturnValueRejection(dynamic value) {
  if (value is bool) return !value;
  if (value is num) return value <= 0;
  if (value is String) {
    final numeric = parseStrictInt(value);
    if (numeric != null) return numeric <= 0;
    final token = value.trim().toLowerCase();
    return token == 'false' ||
        token == '0' ||
        token == 'no' ||
        token == 'fail' ||
        token == 'failed' ||
        token == 'failure' ||
        token == 'error' ||
        token == 'rejected' ||
        token == 'invalid' ||
        token == 'denied';
  }
  return false;
}

bool _hasStrictEngagementSuccess(Map<String, dynamic> map) {
  for (final key in const [
    'success',
    'Success',
    'IsSuccess',
    'isSuccess',
    'status',
    'Status',
    'Result',
    'result',
  ]) {
    if (map.containsKey(key) && _hasStrictSuccessFlag(map[key])) return true;
  }
  for (final key in const ['ReturnValue', 'returnValue']) {
    if (map.containsKey(key) && _hasStrictReturnValueSuccess(map[key])) {
      return true;
    }
  }
  return false;
}

bool _hasStrictEngagementRejection(Map<String, dynamic> map) {
  for (final key in const [
    'success',
    'Success',
    'IsSuccess',
    'isSuccess',
    'status',
    'Status',
    'Result',
    'result',
  ]) {
    if (map.containsKey(key) && _hasStrictRejectionFlag(map[key])) return true;
  }
  for (final key in const ['ReturnValue', 'returnValue']) {
    if (map.containsKey(key) && _hasStrictReturnValueRejection(map[key])) {
      return true;
    }
  }
  return false;
}

SubmissionOutcome? _classifyStrictMap(
  Map<String, dynamic> map, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  final item1 = map['item1'];
  if (item1 is List && item1.isNotEmpty && item1.first is Map) {
    final nestedMap = asMap(item1.first);
    if (nestedMap != null) {
      final nested = _classifyStrictMap(
        nestedMap,
        successMessage: successMessage,
        rejectionFallback: rejectionFallback,
        uncertainMessage: uncertainMessage,
      );
      if (nested != null && !nested.isUncertain) return nested;
    }
  }
  final generic = classifySubmissionResponse(
    map,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  if (generic.isRejection) return generic;
  if (_hasStrictEngagementRejection(map)) {
    return SubmissionOutcome.confirmedRejection(rejectionFallback);
  }
  if (_hasStrictEngagementSuccess(map)) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }
  return null;
}

/// Classifies generic engagement mutation responses conservatively:
/// only explicit success flags/tokens (or numeric `ReturnValue > 0`) confirm
/// success. Message-only, HTTP 200 alone, empty/malformed and arbitrary
/// string values stay uncertain. A list-shaped response is inspected through
/// its first map row so an explicit marker inside a documented row is not
/// silently discarded, while empty/arbitrary lists stay uncertain.
SubmissionOutcome classifyEngagementResponse(
  dynamic response, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  if (response is List) {
    final first = asMap(response.isEmpty ? null : response.first);
    if (first == null) {
      return SubmissionOutcome.uncertain(uncertainMessage);
    }
    final nested = _classifyStrictMap(
      first,
      successMessage: successMessage,
      rejectionFallback: rejectionFallback,
      uncertainMessage: uncertainMessage,
    );
    return nested ?? SubmissionOutcome.uncertain(uncertainMessage);
  }
  if (response is! Map) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  final map = asMap(response);
  if (map == null || map.isEmpty) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  final classified = _classifyStrictMap(
    map,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  return classified ?? SubmissionOutcome.uncertain(uncertainMessage);
}

/// Snapshots a map/list response for safe inspection without mutating the
/// original decoded response.
bool hasExplicitKeySuccess(Map<String, dynamic>? map) {
  if (map == null) return false;
  for (final key in const [
    'canStart',
    'isValid',
    'IsValid',
    'valid',
    'Valid',
    'ReturnValue',
    'returnValue',
  ]) {
    if (!map.containsKey(key)) continue;
    final value = map[key];
    if (value is bool) {
      if (value) return true;
      continue;
    }
    if (value is num) {
      if (value > 0) return true;
      continue;
    }
    if (value is String) {
      final token = value.trim().toLowerCase();
      if (token == 'true' ||
          token == '1' ||
          token == 'yes' ||
          token == 'success' ||
          token == 'valid' ||
          token == 'allowed') {
        return true;
      }
    }
  }
  return false;
}

/// Inspects explicit negative markers in the undocumented key-validation
/// response fields. Returns true only for explicit false/zero/rejection values.
bool hasExplicitKeyRejection(Map<String, dynamic>? map) {
  if (map == null) return false;
  for (final key in const [
    'canStart',
    'isValid',
    'IsValid',
    'valid',
    'Valid',
    'ReturnValue',
    'returnValue',
    'status',
    'Status',
    'success',
    'Success',
    'IsSuccess',
    'isSuccess',
    'Result',
    'result',
  ]) {
    if (!map.containsKey(key)) continue;
    final value = map[key];
    final flag = parseExplicitFlag(value);
    if (flag == false) return true;
    if (value is num && value <= 0) return true;
    if (value is String) {
      final token = value.trim().toLowerCase();
      if (token == 'false' ||
          token == '0' ||
          token == 'no' ||
          token == 'invalid' ||
          token == 'rejected' ||
          token == 'fail' ||
          token == 'failed' ||
          token == 'failure' ||
          token == 'error' ||
          token == 'denied') {
        return true;
      }
    }
  }
  return false;
}

bool _hasExplicitStatusSuccess(Map<String, dynamic> map) {
  for (final key in const [
    'success',
    'Success',
    'IsSuccess',
    'isSuccess',
    'status',
    'Status',
    'Result',
    'result',
  ]) {
    if (!map.containsKey(key)) continue;
    final value = map[key];
    final flag = parseExplicitFlag(value);
    if (flag == true) return true;
    if (value is String) {
      final token = value.trim().toLowerCase();
      if (token == 'success' ||
          token == 'successful' ||
          token == 'succeeded' ||
          token == 'submitted' ||
          token == 'saved' ||
          token == 'ok' ||
          token == 'accepted' ||
          token == 'valid' ||
          token == 'allowed') {
        return true;
      }
    }
  }
  return false;
}

/// Classifies the `/GetBackToBasicsValidateTestKey` response conservatively.
///
/// The endpoint response is not documented field-by-field. Explicit
/// false/zero/rejection markers in key fields or shared failure markers are a
/// confirmed rejection. Success requires explicit true/positive markers in
/// those key fields or a strict status/success marker. Arbitrary
/// `ReturnValue` strings, message-only, empty or malformed responses stay
/// uncertain and never proceed as if the key were valid.
SubmissionOutcome classifyBasicsTestKeyResponse(
  dynamic response, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  final row = firstSubmissionRow(response);
  if (row == null) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  final generic = classifySubmissionResponse(
    row,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  if (generic.isRejection) return generic;
  if (hasExplicitKeyRejection(row)) {
    return SubmissionOutcome.confirmedRejection(rejectionFallback);
  }
  if (hasExplicitKeySuccess(row) || _hasExplicitStatusSuccess(row)) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }
  return SubmissionOutcome.uncertain(uncertainMessage);
}
