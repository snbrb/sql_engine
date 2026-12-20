/// Marks a class as a SQL table and triggers code generation.
///
/// ```dart
/// @SqlTable(tableName: 'users', version: 1, softDelete: true)
/// @SqlSchema(version: 1, columns: [SqlColumn(name: 'id', type: SqlType.integer, primaryKey: true)])
/// class User { … }
/// ```
class SqlTable {
  /// The name of the table in the database
  final String tableName;

  /// The current version of the table schema
  final int version;

  /// When true, deletes set `deleted_at` (epoch milliseconds) instead of
  /// removing the row; the table needs a nullable `deleted_at` date column.
  final bool softDelete;

  /// Creates the annotation.
  const SqlTable({
    required this.tableName,
    required this.version,
    this.softDelete = false,
  });
}
