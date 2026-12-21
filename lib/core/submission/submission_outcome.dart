import '../../services/api_client.dart';

/// Confirmed outcome classification for a user-initiated submission.
enum SubmissionOutcomeKind {
  /// The server response satisfied the verified success contract.
  confirmedSuccess,

  /// The server explicitly rejected the request or reported a verified
  /// validation/business-rule failure.
  confirmedRejection,

  /// The request may have reached the server but the result cannot be
  /// verified. Never auto-retry and never present as success.
  uncertain,

  /// The operation failed before any request was dispatched.
  preDispatchFailure,
}

const String kDefaultUncertainSubmissionMessage =
    "We couldn't confirm your submission. Please check your history before submitting again.";

/// Immutable result of one submission attempt. The message is always
/// student-facing and must not contain raw payloads or technical exceptions.
class SubmissionOutcome {
  final SubmissionOutcomeKind kind;
  final String message;

  const SubmissionOutcome._(this.kind, this.message);

  const SubmissionOutcome.confirmedSuccess(String message)
      : this._(SubmissionOutcomeKind.confirmedSuccess, message);

  const SubmissionOutcome.confirmedRejection(String message)
      : this._(SubmissionOutcomeKind.confirmedRejection, message);

  const SubmissionOutcome.uncertain(
      [String message = kDefaultUncertainSubmissionMessage])
      : this._(SubmissionOutcomeKind.uncertain, message);

  const SubmissionOutcome.preDispatchFailure(String message)
      : this._(SubmissionOutcomeKind.preDispatchFailure, message);

  bool get isSuccess => kind == SubmissionOutcomeKind.confirmedSuccess;
  bool get isRejection => kind == SubmissionOutcomeKind.confirmedRejection;
  bool get isUncertain => kind == SubmissionOutcomeKind.uncertain;
  bool get isPreDispatchFailure =>
      kind == SubmissionOutcomeKind.preDispatchFailure;
  bool get isFailure => !isSuccess;

  @override
  String toString() => 'SubmissionOutcome($kind: $message)';
}

const Set<String> _failureTokens = {
  'false',
  '0',
  'fail',
  'failed',
  'failure',
  'error',
  'rejected',
  'reject',
  'invalid',
  'denied',
  'unauthorized',
  'expired',
};

const Set<String> _successTokens = {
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
};

final RegExp _failurePhrase = RegExp(
  r'\b(fail|failed|failure|error|invalid|reject|rejected|denied|unauthorized|expired|cannot|could not|unable|not allowed|not permitted|already applied|already submitted|duplicate|insufficient)\b',
  caseSensitive: false,
);

final RegExp _successPhrase = RegExp(
  r'\b(success|successful|successfully|submitted successfully|saved successfully|applied successfully|request accepted)\b',
  caseSensitive: false,
);

final RegExp _technicalToken = RegExp(
  r'\b[A-Za-z_]*(?:Exception|Error)\b',
  caseSensitive: false,
);

final RegExp _sensitiveLabel = RegExp(
  r'(?:^|[^A-Za-z])(?:otp|one[- ]time\s*(?:password|code|pin)|token|access[_\s-]?token|refresh[_\s-]?token|bearer|authorization|password|passwd|secret|reg(?:istration)?\s*(?:no|number|num|id)?|regno|roll\s*no|enrollment|student\s*(?:id|no|number|name)?|user\s*(?:id|name)?|login\s*name|mobile|phone|device\s*id|xml|payload|raw|credit\s*card|cvv)(?![A-Za-z])',
  caseSensitive: false,
);

final RegExp _emailPattern =
    RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');

final RegExp _urlPattern = RegExp(
  r'(?:https?://|www\.)',
  caseSensitive: false,
);

final RegExp _longDigitRun = RegExp(r'\d{6,}');

final RegExp _phoneLikePattern = RegExp(r'\d{3,}[\s().-]+\d{3,}[\s().-]+\d{2,}');

final RegExp _mixedTokenPattern =
    RegExp(r'\b(?=[A-Za-z0-9]*\d)[A-Za-z0-9]{8,}\b');

final RegExp _longOpaqueToken = RegExp(r'[A-Za-z0-9+/_-]{20,}');

/// Returns true only for short, single-line, student-safe validation text.
///
/// Arbitrary server text is never trusted: structured payloads, URLs, emails,
/// long digit/OTP runs, phone-like strings, sensitive field labels, opaque
/// tokens and technical exception diagnostics are rejected so callers fall
/// back to their locally controlled message.
bool _isSafeServerText(String text) {
  if (text.isEmpty || text.length > 160) return false;
  if (text.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f)) return false;
  if (text.startsWith('{') || text.startsWith('[')) return false;
  if (text.contains('<') ||
      text.contains('>') ||
      text.contains('=') ||
      text.contains('&')) {
    return false;
  }
  final lower = text.toLowerCase();
  const technical = [
    'dioexception',
    'socketexception',
    'stacktrace',
    'stack trace',
    'exception',
    'null check',
    'type cast',
    'nosuchmethod',
    'flutter',
    'error:',
    'traceback',
    'base64',
    'handshake',
    'certificate',
    'http/',
    'statuscode',
    'status code',
    'xml',
    'payload',
  ];
  if (technical.any(lower.contains)) return false;
  if (_technicalToken.hasMatch(text)) return false;
  if (_sensitiveLabel.hasMatch(lower)) return false;
  if (_emailPattern.hasMatch(text)) return false;
  if (_urlPattern.hasMatch(text)) return false;
  if (_longDigitRun.hasMatch(text)) return false;
  if (_phoneLikePattern.hasMatch(text)) return false;
  if (_mixedTokenPattern.hasMatch(text)) return false;
  if (_longOpaqueToken.hasMatch(text)) return false;
  return true;
}

/// Extracts a short, student-safe scalar validation message from a server
/// response. Returns null for anything that cannot be shown safely.
String? _safeServerMessage(dynamic value) {
  if (value is! String && value is! num) return null;
  final text = value.toString().trim();
  if (!_isSafeServerText(text)) return null;
  return text;
}

String? _safeStatusDetail(Map<dynamic, dynamic> map, dynamic statusValue) {
  final fromField = _safeServerMessage(_messageField(map));
  if (fromField != null) return fromField;
  if (statusValue is String) {
    final text = statusValue.trim();
    final token = text.toLowerCase();
    if (token.isEmpty ||
        token == 'false' ||
        token == '0' ||
        token == 'no' ||
        _failureTokens.contains(token)) {
      return null;
    }
    return _safeServerMessage(text);
  }
  return null;
}

String? _messageField(Map<dynamic, dynamic> map) {
  for (final key in const ['message', 'Message', 'msg', 'Msg']) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

({bool failed, String? message}) _failureInfo(Map<dynamic, dynamic> map) {
  for (final key in const [
    'Error',
    'error',
    'ErrorMessage',
    'errorMessage',
    'Fault',
    'fault',
  ]) {
    final value = map[key];
    if (value == null) continue;
    if (value is Map && value.isEmpty) continue;
    if (value is List && value.isEmpty) continue;
    if (value is String && value.trim().isEmpty) continue;
    return (failed: true, message: _safeServerMessage(value));
  }

  for (final key in const ['success', 'Success', 'IsSuccess', 'isSuccess']) {
    final value = map[key];
    if (value is bool && !value) {
      return (failed: true, message: _safeServerMessage(_messageField(map)));
    }
    if (value is String) {
      final token = value.trim().toLowerCase();
      if (token == 'false' || token == '0' || token == 'no') {
        return (failed: true, message: _safeServerMessage(_messageField(map)));
      }
    }
  }

  for (final key in const ['status', 'Status', 'Result', 'result']) {
    final value = map[key];
    if (value is bool && !value) {
      return (failed: true, message: _safeServerMessage(_messageField(map)));
    }
    if (value is String) {
      final text = value.trim();
      final token = text.toLowerCase();
      if (_failureTokens.contains(token) || _failurePhrase.hasMatch(text)) {
        return (
          failed: true,
          message: _safeStatusDetail(map, value),
        );
      }
    }
  }

  for (final key in const ['ReturnValue', 'returnValue']) {
    final value = map[key];
    if (value is bool && !value) {
      return (failed: true, message: _safeServerMessage(_messageField(map)));
    }
    if (value is num && value <= 0) {
      return (failed: true, message: _safeServerMessage(_messageField(map)));
    }
    if (value is String) {
      final token = value.trim().toLowerCase();
      if (token.isEmpty) continue;
      if (token == 'false' ||
          token == '0' ||
          _failureTokens.contains(token) ||
          _failurePhrase.hasMatch(value)) {
        return (
          failed: true,
          message: _safeStatusDetail(map, value),
        );
      }
    }
  }

  final message = _messageField(map);
  if (message != null && _failurePhrase.hasMatch(message)) {
    return (failed: true, message: _safeServerMessage(message));
  }

  return (failed: false, message: null);
}

bool _hasExplicitSuccess(Map<dynamic, dynamic> map) {
  for (final key in const ['success', 'Success', 'IsSuccess', 'isSuccess']) {
    final value = map[key];
    if (value == true) return true;
    if (value is String) {
      final token = value.trim().toLowerCase();
      if (token == 'true' || token == '1' || token == 'yes') return true;
    }
  }

  for (final key in const ['status', 'Status', 'Result', 'result']) {
    final value = map[key];
    if (value == true) return true;
    if (value is String) {
      final text = value.trim();
      final token = text.toLowerCase();
      if (_successTokens.contains(token) || _successPhrase.hasMatch(text)) {
        return true;
      }
    }
  }

  for (final key in const ['ReturnValue', 'returnValue']) {
    final value = map[key];
    if (value == true) return true;
    if (value is num && value > 0) return true;
    if (value is String) {
      final text = value.trim();
      final token = text.toLowerCase();
      if (text.isEmpty) continue;
      if (_failureTokens.contains(token) || _failurePhrase.hasMatch(text)) {
        continue;
      }
      return true;
    }
  }

  return false;
}

/// Classifies a server response against explicit success/rejection markers.
///
/// Responses that are empty, list-shaped (without a verified contract),
/// message-only, or otherwise unrecognised are classified as
/// [SubmissionOutcomeKind.uncertain]. Never treats arbitrary response text,
/// a message-only body or an HTTP 200 alone as success.
SubmissionOutcome classifySubmissionResponse(
  dynamic response, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  if (response == null) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  if (response is! Map) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  if (response.isEmpty) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }

  // Legacy mobileapi responses sometimes wrap the row in `item1`.
  final item1 = response['item1'];
  if (item1 is List && item1.isNotEmpty && item1.first is Map) {
    final nested = classifySubmissionResponse(
      item1.first,
      successMessage: successMessage,
      rejectionFallback: rejectionFallback,
      uncertainMessage: uncertainMessage,
    );
    if (!nested.isUncertain) return nested;
  }

  final failure = _failureInfo(response);
  if (failure.failed) {
    return SubmissionOutcome.confirmedRejection(
      failure.message ?? rejectionFallback,
    );
  }

  if (_hasExplicitSuccess(response)) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }

  return SubmissionOutcome.uncertain(uncertainMessage);
}

/// Classifies the documented quick-quiz result pair
/// `{ReturnValue, ReturnValue2}` without inventing value semantics.
///
/// Only explicit success/failure markers are accepted; a missing/empty pair,
/// a message-only `ReturnValue2` or otherwise unknown text stays uncertain.
/// The second value is treated as a potential server validation/diagnostic
/// message and therefore passes through the same sanitizer as other bodies;
/// sensitive or technical text falls back to the caller's local message.
SubmissionOutcome classifyQuizSubmissionResponse({
  required String returnValue,
  required String returnValue2,
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  final rv = returnValue.trim();
  final rv2 = returnValue2.trim();
  final rvLower = rv.toLowerCase();
  final safeDetail = _safeServerMessage(rv2);

  // Confirmed failure markers in either documented field reject the stage.
  if (rv.isNotEmpty &&
      (_failureTokens.contains(rvLower) || _failurePhrase.hasMatch(rv))) {
    return SubmissionOutcome.confirmedRejection(
      safeDetail ?? rejectionFallback,
    );
  }
  if (rv2.isNotEmpty && _failurePhrase.hasMatch(rv2)) {
    return SubmissionOutcome.confirmedRejection(
      safeDetail ?? rejectionFallback,
    );
  }

  // Success requires an explicit marker in ReturnValue; arbitrary/unknown
  // text, message-only ReturnValue2 and empty values stay uncertain.
  if (_successTokens.contains(rvLower) || _successPhrase.hasMatch(rv)) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }
  return SubmissionOutcome.uncertain(uncertainMessage);
}

String? _failureMessageFromBody(dynamic body) {
  if (body is Map) {
    final failure = _failureInfo(body);
    if (failure.failed && failure.message != null) return failure.message;
    return _safeServerMessage(_messageField(body));
  }
  return _safeServerMessage(body);
}

/// Maps a thrown error to a submission outcome without exposing raw
/// technical exception strings. Transport ambiguity is always [uncertain]
/// because a dispatched request may already have been processed.
SubmissionOutcome classifySubmissionError(
  Object error, {
  required String rejectionFallback,
  required String uncertainMessage,
  String? unauthorizedMessage,
  String? preDispatchMessage,
}) {
  if (error is ApiException) {
    final lower = error.message.toLowerCase();
    if (error.failureKind == ApiFailureKind.unauthorized) {
      if (lower == 'not logged in' ||
          lower.contains('could not obtain mobile api token')) {
        return SubmissionOutcome.preDispatchFailure(
          preDispatchMessage ?? 'Please sign in again and try again.',
        );
      }
      return SubmissionOutcome.confirmedRejection(
        unauthorizedMessage ?? rejectionFallback,
      );
    }
    if (lower == 'not logged in' ||
        lower.contains('could not obtain mobile api token')) {
      return SubmissionOutcome.preDispatchFailure(
        preDispatchMessage ?? 'Please sign in again and try again.',
      );
    }

    switch (error.failureKind) {
      case ApiFailureKind.http:
        final status = error.statusCode;
        if (status != null && status >= 400 && status < 500) {
          // 408/409 are ambiguous without documented endpoint evidence that
          // proves rejection: the server may already have processed the
          // mutation (timeout after receipt, conflict/duplicate processing).
          // Keep them uncertain so callers never auto-retry or imply failure
          // of a request that may have succeeded.
          if (status == 408 || status == 409) {
            return SubmissionOutcome.uncertain(uncertainMessage);
          }
          final bodyMessage = _failureMessageFromBody(error.body);
          return SubmissionOutcome.confirmedRejection(
            bodyMessage ?? rejectionFallback,
          );
        }
        return SubmissionOutcome.uncertain(uncertainMessage);
      case ApiFailureKind.timeout:
      case ApiFailureKind.connection:
      case ApiFailureKind.unknown:
      case ApiFailureKind.cancelled:
      case ApiFailureKind.decode:
      case ApiFailureKind.unauthorized:
        return SubmissionOutcome.uncertain(uncertainMessage);
    }
  }
  return SubmissionOutcome.uncertain(uncertainMessage);
}
