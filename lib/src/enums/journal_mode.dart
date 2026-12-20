/// SQLite journal modes, see https://sqlite.org/pragma.html#pragma_journal_mode.
enum JournalMode {
  /// Default rollback journal, deleted after each transaction.
  delete('DELETE'),

  /// Rollback journal truncated instead of deleted.
  truncate('TRUNCATE'),

  /// Rollback journal header zeroed instead of deleted.
  persist('PERSIST'),

  /// Rollback journal kept in memory (not crash safe).
  memory('MEMORY'),

  /// Write-ahead log: readers do not block the writer (best for multi-isolate use).
  wal('WAL'),

  /// No journal (no rollback support).
  off('OFF');

  /// The keyword used in `PRAGMA journal_mode`.
  final String sqlValue;

  const JournalMode(this.sqlValue);

  @override
  String toString() => sqlValue;
}
