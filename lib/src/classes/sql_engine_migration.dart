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

  /// Creates a migration.
  const SqlEngineMigration({
    required this.version,
    required this.up,
    required this.down,
    required this.description,
  });
}
