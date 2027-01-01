import '../../sql_engine.dart';
import 'extract_sql_create_table_query.dart';

/// A schema change that cannot be applied to existing rows automatically.
class UnsafeMigrationException implements Exception {
  /// What is wrong and how to fix it.
  final String message;

  /// Creates the exception.
  const UnsafeMigrationException(this.message);

  @override
  String toString() => 'UnsafeMigrationException: $message';
}

/// Create SQL migrations by diffing consecutive SqlSchema versions.
///
/// A version that removes columns and also renames or adds some yields two
/// migrations, the removal first. [onWarning] receives changes that are valid
/// but may be mistakes.
///
/// Throws [UnsafeMigrationException] for changes that would leave existing
/// databases different from new ones.
List<SqlEngineMigration> generateMigrations(
  String tableName,
  List<SqlSchema> schemas, {
  void Function(String message)? onWarning,
}) {
  final List<SqlEngineMigration> migrations = <SqlEngineMigration>[];
  final String table = quoteIdentifier(tableName);

  for (int i = 1; i < schemas.length; i++) {
    final SqlSchema from = schemas[i - 1];
    final SqlSchema to = schemas[i];
    final int version = to.version;

    final Map<String, SqlColumn> oldCols = <String, SqlColumn>{
      for (final SqlColumn col in from.columns) col.name: col,
    };
    final Set<String> newNames = <String>{
      for (final SqlColumn col in to.columns) col.name,
    };

    // `renamedFrom` usually stays in later schemas, where it no longer applies.
    bool isRename(SqlColumn col) =>
        col.renamedFrom != null &&
        oldCols.containsKey(col.renamedFrom) &&
        !newNames.contains(col.renamedFrom) &&
        oldCols[col.name]?.renamedFrom != col.renamedFrom;

    final List<SqlColumn> renamed = to.columns.where(isRename).toList();
    final List<SqlColumn> added =
        to.columns
            .where(
              (SqlColumn c) => !isRename(c) && !oldCols.containsKey(c.name),
            )
            .toList();
    final Set<String> kept =
        to.columns
            .map((SqlColumn c) => isRename(c) ? c.renamedFrom! : c.name)
            .toSet();
    final List<SqlColumn> removed =
        from.columns.where((SqlColumn c) => !kept.contains(c.name)).toList();

    // 1. Removed columns. First, so that a rename can reuse a removed name.
    if (removed.isNotEmpty) {
      final List<SqlColumn> remaining =
          from.columns.where((SqlColumn c) => kept.contains(c.name)).toList();
      _checkRemoval(tableName, version, removed, remaining);
      for (final SqlColumn col in removed) {
        final Iterable<String> candidates = added
            .where((SqlColumn c) => c.type == col.type)
            .map((SqlColumn c) => '"${c.name}"');
        if (candidates.isNotEmpty) {
          onWarning?.call(
            'version $version removes column "${col.name}" and its data, and '
            'adds ${candidates.join(', ')}. If this is a rename, set '
            "renamedFrom: '${col.name}' on the new column to keep the data.",
          );
        }
      }

      final bool rebuild = removed.any((SqlColumn c) => c.unique);
      migrations.add(
        SqlEngineMigration(
          version: version,
          up:
              rebuild
                  ? _rebuildSql(tableName, version, remaining)
                  : removed
                      .map(
                        (SqlColumn c) =>
                            'ALTER TABLE $table DROP COLUMN ${quoteIdentifier(c.name)};',
                      )
                      .join('\n'),
          down: '-- Down migration for version $version not implemented.',
          description: 'Remove columns from $tableName in version $version',
          table: tableName,
          removedColumns: <String>[for (final SqlColumn c in removed) c.name],
          rebuildsTable: rebuild,
        ),
      );
    }

    // 2. Renamed columns, then added ones.
    final List<String> up = <String>[
      for (final SqlColumn col in renamed)
        'ALTER TABLE $table RENAME COLUMN ${quoteIdentifier(col.renamedFrom!)} TO ${quoteIdentifier(col.name)};',
      for (final SqlColumn col in added) _addColumnSql(tableName, version, col),
    ];
    if (up.isEmpty && removed.isNotEmpty) {
      continue;
    }

    // 3. Fallback: if no changes were detected
    if (up.isEmpty) {
      up.add('-- No changes from v${from.version} to v${to.version}');
    }
    migrations.add(
      SqlEngineMigration(
        version: version,
        up: up.join('\n'),
        down: '-- Down migration for version $version not implemented.',
        description: 'Upgrade $tableName to version $version',
      ),
    );
  }

  return migrations;
}

void _checkRemoval(
  String tableName,
  int version,
  List<SqlColumn> removed,
  List<SqlColumn> remaining,
) {
  for (final SqlColumn col in removed) {
    if (col.primaryKey) {
      throw UnsafeMigrationException(
        'Version $version removes "${col.name}", the primary key of '
        '"$tableName". Keep it, or set renamedFrom on the column replacing it.',
      );
    }
  }
  if (remaining.isEmpty) {
    throw UnsafeMigrationException(
      'Version $version removes every existing column of "$tableName". Keep '
      'at least one, or use a new table.',
    );
  }
}

String _addColumnSql(String tableName, int version, SqlColumn col) {
  if (!col.nullable && col.defaultValue == null) {
    throw UnsafeMigrationException(
      'Version $version adds "${col.name}" to "$tableName" as NOT NULL without '
      'a default, so existing rows would have no value for it. Give it a '
      'defaultValue or make it nullable.',
    );
  }
  return 'ALTER TABLE ${quoteIdentifier(tableName)} ADD COLUMN '
      '${quoteIdentifier(col.name)} ${col.type.sqlName}'
      '${col.nullable ? '' : ' NOT NULL'}'
      '${col.defaultValue == null ? '' : ' DEFAULT ${formatSqlDefault(col.defaultValue)}'};';
}

/// Copies the table without the removed columns, as SQLite recommends for
/// changes `ALTER TABLE` does not support.
String _rebuildSql(String tableName, int version, List<SqlColumn> columns) {
  final String copyName = '_sql_engine_new_$tableName';
  final String table = quoteIdentifier(tableName);
  final String copy = quoteIdentifier(copyName);
  final String names = columns
      .map((SqlColumn c) => quoteIdentifier(c.name))
      .join(', ');
  final String create =
      extractSqlCreateTableQuery(
        copyName,
        SqlSchema(version: version, columns: columns),
      ).trim();
  return <String>[
    create,
    'INSERT INTO $copy ($names) SELECT $names FROM $table;',
    // Keep the AUTOINCREMENT counter, so ids of deleted rows are not reused.
    if (columns.any((SqlColumn c) => c.autoincrement)) ...<String>[
      'DELETE FROM sqlite_sequence WHERE name = ${formatSqlDefault(copyName)};',
      'INSERT INTO sqlite_sequence (name, seq) SELECT ${formatSqlDefault(copyName)}, seq '
          'FROM sqlite_sequence WHERE name = ${formatSqlDefault(tableName)};',
    ],
    'DROP TABLE $table;',
    'ALTER TABLE $copy RENAME TO $table;',
  ].join('\n');
}
