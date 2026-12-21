/// Result of a cache-backed fetch.
///
/// [isStale] is true only when the data was produced as an explicit
/// stale-on-error fallback from a retained cache entry. Fresh cache hits and
/// fresh network responses both report false. [writtenAt] is the original
/// successful write time of the retained entry when [isStale] is true.
class CacheFetchResult<T> {
  final T data;
  final bool isStale;
  final DateTime? writtenAt;

  const CacheFetchResult(
    this.data, {
    this.isStale = false,
    this.writtenAt,
  });
}
