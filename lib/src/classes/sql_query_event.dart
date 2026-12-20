/// Describes one executed statement; delivered to
/// `SqlEngineDatabase.onQuery` and, when slow, `onSlowQuery`.
class SqlQueryEvent {
  /// The SQL text.
  final String sql;

  /// The bound parameters.
  final List<Object?> parameters;

  /// Wall-clock execution time (includes row materialisation).
  final Duration duration;

  /// Number of rows returned (reads) or affected (writes); `null` if unknown.
  final int? rowCount;

  /// The error if the statement failed.
  final Object? error;

  /// Creates a [SqlQueryEvent].
  const SqlQueryEvent({
    required this.sql,
    required this.parameters,
    required this.duration,
    this.rowCount,
    this.error,
  });

  @override
  String toString() =>
      '[SQL ${duration.inMicroseconds / 1000}ms] $sql $parameters'
      '${error != null ? ' ERROR: $error' : ''}';
}
