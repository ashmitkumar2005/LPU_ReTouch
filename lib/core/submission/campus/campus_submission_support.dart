import '../../../models/model_utils.dart';
import '../../../services/api_client.dart';
import '../submission_outcome.dart';

/// Student-facing, locally controlled messages for campus submissions.
///
/// Raw server payloads, exception text, QR values and identifiers are never
/// placed in these messages.
class CampusSubmissionMessages {
  CampusSubmissionMessages._();

  static const String appointmentSuccess = 'Appointment booked.';
  static const String appointmentRejection =
      'The appointment was not booked. Please review the details and try again.';
  static const String appointmentUncertain =
      "We couldn't confirm the appointment. Check appointments before booking again.";

  static const String visitorCreated = 'Gate pass request submitted.';
  static const String visitorRejection =
      'The gate pass request was not submitted. Please review the details and try again.';
  static const String visitorUncertain =
      "We couldn't confirm the gate pass request. Check your gate passes before submitting again.";
  static const String visitorCancelled = 'Gate pass cancelled.';
  static const String visitorCancelRejection =
      'The gate pass could not be cancelled right now. Please try again.';
  static const String visitorCancelUncertain =
      "We couldn't confirm the cancellation. Check your gate passes before trying again.";

  static const String laundrySubmitted = 'Laundry submitted.';
  static const String laundryRejection =
      'The laundry request was not submitted. Please review the items and try again.';
  static const String laundryUncertain =
      "We couldn't confirm the laundry request. Check your laundry history before submitting again.";
  static const String laundryCancelled = 'Laundry cancelled.';
  static const String laundryCancelRejection =
      'The laundry request could not be cancelled right now. Please try again.';
  static const String laundryCancelUncertain =
      "We couldn't confirm the laundry cancellation. Check your laundry history before trying again.";

  static const String messSuccess = 'Meal scan recorded.';
  static const String messRejection =
      'The meal scan was not accepted. Please check the scan details and try again.';
  static const String messUncertain =
      "We couldn't confirm the meal scan. Check your mess history before scanning again.";

  static const String signInAgain = 'Please sign in again and try again.';
  static const String listRefreshFailed =
      'Could not refresh history. Please check your connection and try again.';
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
};

final RegExp _explicitSuccessPhrase = RegExp(
  r'\b(success|successful|successfully|submitted successfully|saved successfully|applied successfully|request accepted)\b',
  caseSensitive: false,
);

bool _hasStrictSuccessMarker(Map<String, dynamic> map) {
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
      if (text.isEmpty) continue;
      if (_explicitSuccessTokens.contains(text.toLowerCase()) ||
          _explicitSuccessPhrase.hasMatch(text)) {
        return true;
      }
    }
  }
  return false;
}

bool _isExplicitSuccessValue(dynamic value) {
  if (value == true) return true;
  if (value is num) return value == 1;
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty) return false;
    final token = text.toLowerCase();
    if (_explicitSuccessTokens.contains(token)) return true;
    return _explicitSuccessPhrase.hasMatch(text);
  }
  return false;
}

SubmissionOutcome _genericClassification(
  dynamic response, {
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  if (response is! Map) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  final map = asMap(response)!;
  if (map.isEmpty) return SubmissionOutcome.uncertain(uncertainMessage);

  // Delegate rejection detection/sanitisation to the shared classifier, but
  // never accept its legacy `ReturnValue`/`item1` success heuristics for
  // endpoints whose response shape is not fully verified.
  final shared = classifySubmissionResponse(
    map,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  if (shared.isRejection) return shared;
  if (_hasStrictSuccessMarker(map)) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }
  return SubmissionOutcome.uncertain(uncertainMessage);
}

SubmissionOutcome _nestedResultClassification(
  dynamic response, {
  required String resultKey,
  required String successMessage,
  required String rejectionFallback,
  required String uncertainMessage,
}) {
  final outer = asMap(response);
  if (outer == null || outer.isEmpty) {
    return SubmissionOutcome.uncertain(uncertainMessage);
  }
  final result = asMap(outer[resultKey]);
  if (result == null || result.isEmpty) {
    final shared = classifySubmissionResponse(
      outer,
      successMessage: successMessage,
      rejectionFallback: rejectionFallback,
      uncertainMessage: uncertainMessage,
    );
    if (shared.isRejection) return shared;
    return SubmissionOutcome.uncertain(uncertainMessage);
  }

  final shared = classifySubmissionResponse(
    result,
    successMessage: successMessage,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
  );
  if (shared.isRejection) return shared;

  final returnValue = result.containsKey('ReturnValue')
      ? result['ReturnValue']
      : result['returnValue'];
  if (_isExplicitSuccessValue(returnValue)) {
    return SubmissionOutcome.confirmedSuccess(successMessage);
  }
  return SubmissionOutcome.uncertain(uncertainMessage);
}

/// `POST /SaveAppointment` → `{SaveAppointmentResult: {ReturnValue}}`.
/// The meaning of arbitrary `ReturnValue` text is not documented, so only
/// explicit boolean/number/success-token values confirm success.
SubmissionOutcome classifyAppointmentResponse(dynamic response) {
  return _nestedResultClassification(
    response,
    resultKey: 'SaveAppointmentResult',
    successMessage: CampusSubmissionMessages.appointmentSuccess,
    rejectionFallback: CampusSubmissionMessages.appointmentRejection,
    uncertainMessage: CampusSubmissionMessages.appointmentUncertain,
  );
}

/// `POST /SaveVisitorGatePassRequest` response is not documented in
/// `docs/OFFICIAL_API_INVENTORY.md`; only explicit success markers confirm it.
SubmissionOutcome classifyVisitorPassCreationResponse(dynamic response) {
  return _genericClassification(
    response,
    successMessage: CampusSubmissionMessages.visitorCreated,
    rejectionFallback: CampusSubmissionMessages.visitorRejection,
    uncertainMessage: CampusSubmissionMessages.visitorUncertain,
  );
}

/// `POST /UpdateVisitorPass` → `{UpdateVisitorPassResult: {ReturnValue}}`.
/// Arbitrary `ReturnValue` text is not treated as confirmed cancellation.
SubmissionOutcome classifyVisitorPassCancellationResponse(dynamic response) {
  return _nestedResultClassification(
    response,
    resultKey: 'UpdateVisitorPassResult',
    successMessage: CampusSubmissionMessages.visitorCancelled,
    rejectionFallback: CampusSubmissionMessages.visitorCancelRejection,
    uncertainMessage: CampusSubmissionMessages.visitorCancelUncertain,
  );
}

/// `POST /api/Vendor/SaveLaundry` → `{item1: [{qrCodeString, message}]}`.
/// A non-empty documented `qrCodeString` is the only confirmed-success
/// evidence; a message-only row remains uncertain.
SubmissionOutcome classifyLaundrySaveResponse(dynamic response) {
  final map = asMap(response);
  if (map == null || map.isEmpty) {
    return const SubmissionOutcome.uncertain(
        CampusSubmissionMessages.laundryUncertain);
  }

  final topShared = classifySubmissionResponse(
    map,
    successMessage: CampusSubmissionMessages.laundrySubmitted,
    rejectionFallback: CampusSubmissionMessages.laundryRejection,
    uncertainMessage: CampusSubmissionMessages.laundryUncertain,
  );
  if (topShared.isRejection) return topShared;

  final rawRows = map['item1'];
  if (rawRows is! List || rawRows.isEmpty) {
    return const SubmissionOutcome.uncertain(
        CampusSubmissionMessages.laundryUncertain);
  }

  var confirmed = false;
  for (final raw in rawRows) {
    final row = asMap(raw);
    if (row == null || row.isEmpty) continue;
    final rowOutcome = classifySubmissionResponse(
      row,
      successMessage: CampusSubmissionMessages.laundrySubmitted,
      rejectionFallback: CampusSubmissionMessages.laundryRejection,
      uncertainMessage: CampusSubmissionMessages.laundryUncertain,
    );
    if (rowOutcome.isRejection) return rowOutcome;
    if (asString(row['qrCodeString']).isNotEmpty) {
      confirmed = true;
    }
  }
  if (confirmed) {
    return const SubmissionOutcome.confirmedSuccess(
        CampusSubmissionMessages.laundrySubmitted);
  }
  return const SubmissionOutcome.uncertain(
      CampusSubmissionMessages.laundryUncertain);
}

/// `POST /api/Vendor/CancelLaundry` response shape is not documented; only
/// explicit success markers confirm cancellation.
SubmissionOutcome classifyLaundryCancelResponse(dynamic response) {
  return _genericClassification(
    response,
    successMessage: CampusSubmissionMessages.laundryCancelled,
    rejectionFallback: CampusSubmissionMessages.laundryCancelRejection,
    uncertainMessage: CampusSubmissionMessages.laundryCancelUncertain,
  );
}

/// `POST /api/Mess/MessResponseQR` → `{item1: [{mealDate, mealTime,
/// studentName, ...}]}`. A row carrying the documented `mealDate` or
/// `mealTime` value confirms the scan; empty/message-only/unknown bodies stay
/// uncertain.
SubmissionOutcome classifyMessScanResponse(dynamic response) {
  final map = asMap(response);
  if (map == null || map.isEmpty) {
    return const SubmissionOutcome.uncertain(
        CampusSubmissionMessages.messUncertain);
  }

  final topShared = classifySubmissionResponse(
    map,
    successMessage: CampusSubmissionMessages.messSuccess,
    rejectionFallback: CampusSubmissionMessages.messRejection,
    uncertainMessage: CampusSubmissionMessages.messUncertain,
  );
  if (topShared.isRejection) return topShared;

  final rawRows = map['item1'];
  if (rawRows is! List || rawRows.isEmpty) {
    return const SubmissionOutcome.uncertain(
        CampusSubmissionMessages.messUncertain);
  }

  var confirmed = false;
  for (final raw in rawRows) {
    final row = asMap(raw);
    if (row == null || row.isEmpty) continue;
    final rowOutcome = classifySubmissionResponse(
      row,
      successMessage: CampusSubmissionMessages.messSuccess,
      rejectionFallback: CampusSubmissionMessages.messRejection,
      uncertainMessage: CampusSubmissionMessages.messUncertain,
    );
    if (rowOutcome.isRejection) return rowOutcome;
    if (asString(row['mealDate']).isNotEmpty ||
        asString(row['mealTime']).isNotEmpty) {
      confirmed = true;
    }
  }
  if (confirmed) {
    return const SubmissionOutcome.confirmedSuccess(
        CampusSubmissionMessages.messSuccess);
  }
  return const SubmissionOutcome.uncertain(
      CampusSubmissionMessages.messUncertain);
}

/// Error mapping for campus submissions: preserves pre-dispatch,
/// confirmed-rejection and uncertain distinctions without exposing raw
/// exception text.
SubmissionOutcome classifyCampusSubmissionError(
  Object error, {
  required String rejectionFallback,
  required String uncertainMessage,
  String? preDispatchMessage,
}) {
  return classifySubmissionError(
    error,
    rejectionFallback: rejectionFallback,
    uncertainMessage: uncertainMessage,
    preDispatchMessage: preDispatchMessage,
  );
}

const ApiException kCampusNotLoggedInError = ApiException(
  'Not logged in',
  statusCode: 401,
  isSessionExpired: true,
  failureKind: ApiFailureKind.unauthorized,
);

/// Existing visitor record id lookup order (preserves prior behavior).
String? visitorPassRecordId(Map<String, dynamic> raw) {
  for (final key in const [
    'VisitorID',
    'VisitorId',
    'GatePassId',
    'GatePassID',
    'Id',
    'ID',
    'GatePassNo',
  ]) {
    final value = raw[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

/// True only when the server's existing `IsCancelled` field carries a
/// definite cancelled value.
bool isVisitorPassCancelled(Map<String, dynamic> raw) {
  final value = raw['IsCancelled'] ?? raw['isCancelled'];
  if (value == null) return false;
  if (value == true) return true;
  final text = value.toString().trim().toLowerCase();
  if (text.isEmpty) return false;
  return text != '0' &&
      text != 'false' &&
      text != 'no' &&
      text != 'n' &&
      text != 'null' &&
      text != '-';
}

/// Existing laundry record id lookup order (preserves prior behavior).
String? laundryRecordId(Map<String, dynamic> raw) {
  for (final key in const ['Id', 'ID', 'id', 'laundryId', 'LaundryId']) {
    final value = raw[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

/// Builds an immutable laundry payload from the sheet's quantity inputs.
///
/// Existing payload format `{itemId, itemCount}` and existing zero/empty
/// skipping are preserved; non-numeric, negative or zero explicit quantities
/// are rejected before any request is dispatched.
({List<Map<String, String>> items, String? error}) buildLaundryItems(
  Map<String, String> quantities,
) {
  final items = <Map<String, String>>[];
  for (final entry in quantities.entries) {
    final itemId = entry.key.trim();
    final count = entry.value.trim();
    if (count.isEmpty || count == '0') continue;
    if (itemId.isEmpty) {
      return (items: const [], error: 'Invalid laundry item selection.');
    }
    final parsed = int.tryParse(count);
    if (parsed == null || parsed <= 0) {
      return (
        items: const [],
        error: 'Enter a valid quantity for each selected laundry item.',
      );
    }
    items.add({'itemId': itemId, 'itemCount': count});
  }
  if (items.isEmpty) {
    return (items: const [], error: 'Please provide quantity.');
  }
  final frozen = List<Map<String, String>>.unmodifiable(
    items.map((item) => Map<String, String>.unmodifiable(item)),
  );
  return (items: frozen, error: null);
}

/// Stable in-memory fingerprint for comparing a repeated scan without
/// retaining the raw QR/scanner value in state.
String messScanFingerprint(String value) {
  var hash = 2166136261;
  for (final unit in value.codeUnits) {
    hash = ((hash ^ unit) * 16777619) & 0xFFFFFFFF;
  }
  return '${value.length}:${hash.toRadixString(16).padLeft(8, '0')}';
}
