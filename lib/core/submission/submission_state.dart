/// Lifecycle states for one independently guarded submission operation.
enum SubmissionStatus {
  idle,
  validating,
  submitting,
  succeeded,
  rejected,
  uncertain,
}
