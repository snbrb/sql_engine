import '../enums/sql_type.dart';

/// One column of a [SqlSchema].
class SqlColumn {
  /// Column name (snake_case; the Dart field is the camelCase form).
  final String name;

  /// Storage type.
  final SqlType type;

  /// Whether this is the primary key.
  final bool primaryKey;

  /// `AUTOINCREMENT` (only valid on an integer primary key).
  final bool autoincrement;

  /// Adds a `UNIQUE` constraint.
  final bool unique;

  /// `false` adds `NOT NULL`.
  final bool nullable;

  /// Literal `DEFAULT` value (String, num, bool or DateTime).
  final dynamic defaultValue;

  /// Referenced table for a foreign key.
  final String? references;

  /// Referenced column for a foreign key.
  final String? referenceColumn;

  /// Previous column name; makes the migration generator emit a `RENAME COLUMN`.
  final String? renamedFrom;

  /// Creates a column description.
  const SqlColumn({
    required this.name,
    required this.type, // allow both SqlType and legacy string
    this.primaryKey = false,
    this.autoincrement = false,
    this.unique = false,
    this.nullable = true,
    this.defaultValue,
    this.references,
    this.referenceColumn,
    this.renamedFrom,
  });
}
