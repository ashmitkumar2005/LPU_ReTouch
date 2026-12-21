import 'package:flutter/foundation.dart';

import 'submission_outcome.dart';
import 'submission_state.dart';

/// Lightweight per-operation submission guard and state owner.
///
/// One controller instance protects one logical operation; there is no
/// global queue or shared mutable submission state. The guard is acquired
/// synchronously before the first asynchronous operation and is always
/// released on completion, rejection, validation failure, uncertainty or
/// disposal.
class SubmissionController extends ChangeNotifier {
  SubmissionStatus _status = SubmissionStatus.idle;
  SubmissionOutcome? _outcome;
  bool _disposed = false;

  SubmissionStatus? _validationResumeStatus;
  SubmissionOutcome? _validationResumeOutcome;

  SubmissionStatus get status => _status;
  SubmissionOutcome? get outcome => _outcome;
  bool get isDisposed => _disposed;
  bool get isValidating => _status == SubmissionStatus.validating;
  bool get isSubmitting => _status == SubmissionStatus.submitting;
  bool get isBusy =>
      _status == SubmissionStatus.validating ||
      _status == SubmissionStatus.submitting;
  bool get canStart => !_disposed && !isBusy;

  /// Synchronously acquires the guard for form validation while preserving
  /// the previous settled outcome so a cancelled/failed validation can
  /// restore an uncertain result without losing its duplicate-risk context.
  bool beginValidation() {
    if (_disposed || isBusy) return false;
    _validationResumeStatus = _status;
    _validationResumeOutcome = _outcome;
    _status = SubmissionStatus.validating;
    _notify();
    return true;
  }

  /// Releases a validation-only guard without changing the previous outcome.
  void cancelValidation() {
    if (_disposed || _status != SubmissionStatus.validating) return;
    _status = _validationResumeStatus ?? SubmissionStatus.idle;
    _outcome = _validationResumeOutcome;
    _validationResumeStatus = null;
    _validationResumeOutcome = null;
    _notify();
  }

  /// Transitions from validation into the actual submission. The previous
  /// outcome is cleared only once a new request is about to be dispatched.
  bool startSubmission() {
    if (_disposed) return false;
    if (_status != SubmissionStatus.validating && isBusy) return false;
    _validationResumeStatus = null;
    _validationResumeOutcome = null;
    _status = SubmissionStatus.submitting;
    _outcome = null;
    _notify();
    return true;
  }

  /// Synchronously acquires the guard for a direct single-step submission.
  bool beginSubmission() {
    if (_disposed || isBusy) return false;
    _status = SubmissionStatus.submitting;
    _outcome = null;
    _notify();
    return true;
  }

  /// Records the final outcome and releases the active guard.
  void complete(SubmissionOutcome outcome) {
    if (_disposed) return;
    _validationResumeStatus = null;
    _validationResumeOutcome = null;
    switch (outcome.kind) {
      case SubmissionOutcomeKind.confirmedSuccess:
        _status = SubmissionStatus.succeeded;
      case SubmissionOutcomeKind.confirmedRejection:
      case SubmissionOutcomeKind.preDispatchFailure:
        _status = SubmissionStatus.rejected;
      case SubmissionOutcomeKind.uncertain:
        _status = SubmissionStatus.uncertain;
    }
    _outcome = outcome;
    _notify();
  }

  /// Safety release for a guard that is still active after an unexpected
  /// exit path. Does not erase an existing outcome.
  void release() {
    if (_disposed || !isBusy) return;
    _validationResumeStatus = null;
    _validationResumeOutcome = null;
    _status = SubmissionStatus.idle;
    _notify();
  }

  /// Resets to the initial idle state (for explicit user recovery or tests).
  void reset() {
    if (_disposed) return;
    _validationResumeStatus = null;
    _validationResumeOutcome = null;
    _status = SubmissionStatus.idle;
    _outcome = null;
    _notify();
  }

  /// Runs one guarded asynchronous operation. The guard is acquired
  /// synchronously before the first await. Duplicate concurrent invocations
  /// return null without executing [operation]. Unexpected exceptions are
  /// converted to an uncertain outcome and release the guard.
  Future<SubmissionOutcome?> run(
    Future<SubmissionOutcome> Function() operation,
  ) async {
    if (!beginSubmission()) return null;
    try {
      final outcome = await operation();
      complete(outcome);
      return outcome;
    } catch (_) {
      const fallback =
          SubmissionOutcome.uncertain(kDefaultUncertainSubmissionMessage);
      complete(fallback);
      return fallback;
    }
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _validationResumeStatus = null;
    _validationResumeOutcome = null;
    super.dispose();
  }
}
