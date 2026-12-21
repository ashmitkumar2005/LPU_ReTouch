/// Accurate deadline-based countdown state for timed BackToBasics tests.
///
/// Computes remaining time from a fixed deadline and an injected clock
/// instead of counting timer callbacks. Delayed callbacks, repeated lifecycle
/// callbacks and mobile sleep cannot add extra time, remaining time is never
/// negative, and ticking never changes the underlying deadline.
library;

class TimedAssessmentSnapshot {
  /// Whole remaining seconds rounded up so a fresh timer shows the full
  /// duration and reaches zero exactly at the deadline.
  final int remainingSeconds;

  const TimedAssessmentSnapshot(this.remainingSeconds);

  bool get expired => remainingSeconds <= 0;

  String get clock {
    final safe = remainingSeconds <= 0 ? 0 : remainingSeconds;
    final minutes = (safe ~/ 60).toString().padLeft(2, '0');
    final seconds = (safe % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  bool operator ==(Object other) =>
      other is TimedAssessmentSnapshot &&
      other.remainingSeconds == remainingSeconds;

  @override
  int get hashCode => remainingSeconds.hashCode;
}

class TimedAssessmentDeadline {
  final DateTime _startedAt;
  final DateTime _deadline;
  final DateTime Function() _now;

  TimedAssessmentDeadline._(this._startedAt, this._deadline, this._now);

  /// Anchors a fixed deadline using the official duration. The injected
  /// [now] defaults to wall-clock `DateTime.now`, which includes time spent
  /// backgrounded or in device sleep.
  factory TimedAssessmentDeadline({
    required Duration duration,
    DateTime Function()? now,
  }) {
    final clock = now ?? DateTime.now;
    final startedAt = clock();
    final safeDuration = duration.isNegative ? Duration.zero : duration;
    return TimedAssessmentDeadline._(
      startedAt,
      startedAt.add(safeDuration),
      clock,
    );
  }

  /// Elapsed time derived only from the injected wall clock, clamped to the
  /// official duration so moving the clock backwards can never grant more
  /// than the original duration.
  Duration get _effectiveElapsed {
    final wallElapsed = _now().difference(_startedAt);
    if (wallElapsed.isNegative) return Duration.zero;
    final total = _deadline.difference(_startedAt);
    if (wallElapsed > total) return total;
    return wallElapsed;
  }

  /// Remaining whole seconds rounded up; never negative.
  int get remainingSeconds {
    final totalUs = _deadline.difference(_startedAt).inMicroseconds;
    final elapsedUs = _effectiveElapsed.inMicroseconds;
    final remainingUs = totalUs - elapsedUs;
    if (remainingUs <= 0) return 0;
    return (remainingUs + Duration.microsecondsPerSecond - 1) ~/
        Duration.microsecondsPerSecond;
  }

  TimedAssessmentSnapshot snapshot() =>
      TimedAssessmentSnapshot(remainingSeconds);

  String get clock => snapshot().clock;

  bool get isExpired => remainingSeconds <= 0;
}
