/// A database migration with `up` and `down` scripts for one schema version.
///
/// Several migrations may share a [version] (one per changed table); all of
/// them run, in order, when upgrading to that version.
class SqlEngineMigration {
  /// Target schema version of this step.
  final int version;

  /// SQL executed when upgrading to [version] (may contain several statements).
  final String up;

  /// SQL executed by `rollbackToVersion` to undo [up].
  final String down;

  /// Human-readable description stored in the `_migrations` table.
  final String description;

  /// Table that [removedColumns] belong to.
  final String? table;

  /// Columns that [up] removes from [table]; set by the generator.
  ///
  /// Indexes using these columns are dropped first, because SQLite refuses to
  /// drop an indexed column. The step is skipped when none of them exist.
  final List<String> removedColumns;

  /// Whether [up] replaces [table] with a new copy, which SQLite needs in order
  /// to remove a `UNIQUE` column.
  ///
  /// Foreign keys are switched off for the upgrade and checked at the end, and
  /// the indexes and triggers of [table] are restored afterwards.
  final bool rebuildsTable;

  /// Creates a migration.
  const SqlEngineMigration({
    required this.version,
    required this.up,
    required this.down,
    required this.description,
    this.table,
    this.removedColumns = const <String>[],
    this.rebuildsTable = false,
  });
}
