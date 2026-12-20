// ignore_for_file: leading_newlines_in_multiline_strings
// ─────────────────────────────────────────────────────────────────────────────
// CRUD-method generator
// ─────────────────────────────────────────────────────────────────────────────
import '../../sql_engine.dart';
import '../utils/string_utils.dart';

/// Dart expression converting `entity.<field>` into its SQL value.
String _sqlValue(SqlColumn c) {
  final String field = 'entity.${StringUtils.snakeToCamel(c.name)}';
  if (c.type == SqlType.date) {
    return 'SqlCodec.fromDate($field)';
  }
  if (c.type == SqlType.boolean) {
    return 'SqlCodec.fromBool($field)';
  }
  return field;
}

String generateCrudMethods({
  required String originalClassName,
  required String tableName,
  required List<SqlColumn> columns,
  required bool softDelete,
}) {
  final String pkName =
      columns
          .firstWhere(
            (SqlColumn c) => c.primaryKey,
            orElse: () => columns.first,
          )
          .name;
  final String qTable = quoteIdentifier(tableName);
  final String qPk = quoteIdentifier(pkName);

  final String csvColumnNames = columns
      .map((SqlColumn c) => quoteIdentifier(c.name))
      .join(', ');
  final String csvPlaceholders = List<String>.filled(
    columns.length,
    '?',
  ).join(', ');

  final String positionalFromEntity = columns
      .map(_sqlValue)
      .join(',\n        ');

  final List<SqlColumn> nonPk =
      columns.where((SqlColumn c) => !c.primaryKey).toList();

  final String setClause = nonPk
      .map((SqlColumn c) => '${quoteIdentifier(c.name)} = ?')
      .join(', ');

  final String positionalUpdate = <String>[
    ...nonPk.map(_sqlValue),
    'entity.${StringUtils.snakeToCamel(pkName)}',
  ].join(',\n        ');

  final String positionalNonPk = nonPk.map(_sqlValue).join(',\n        ');

  final String selectAllQuery =
      softDelete
          ? "includeDeleted ? 'SELECT * FROM $qTable' : 'SELECT * FROM $qTable WHERE \"deleted_at\" IS NULL'"
          : "'SELECT * FROM $qTable'";

  final String selectWhereQuery =
      softDelete
          ? "includeDeleted ? 'SELECT * FROM $qTable WHERE \$condition' : 'SELECT * FROM $qTable WHERE (\$condition) AND \"deleted_at\" IS NULL'"
          : "'SELECT * FROM $qTable WHERE \$condition'";

  final String softFilter =
      softDelete
          ? "final Where? scoped = includeDeleted ? where : (where == null ? Where.isNull('deleted_at') : where & Where.isNull('deleted_at'));"
          : 'final Where? scoped = where;';

  final String deleteById =
      softDelete
          ? '''runSql<int>(
        'UPDATE $qTable SET "deleted_at" = ? WHERE $qPk = ?',
        positionalParams: <dynamic>[DateTime.now().millisecondsSinceEpoch, id],
      )'''
          : '''runSql<int>(
        'DELETE FROM $qTable WHERE $qPk = ?',
        positionalParams: <dynamic>[id],
      )''';

  final String upsertParams =
      positionalNonPk.isEmpty ? '' : ',\n        $positionalNonPk';

  return '''
extension ${originalClassName}Crud on SqlEngineDatabase {

  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insert$originalClassName($originalClassName entity) async {
    return runSql<int>(
      'INSERT INTO $qTable ($csvColumnNames) VALUES ($csvPlaceholders)',
      positionalParams: <dynamic>[
        $positionalFromEntity
      ],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAll${originalClassName}s(List<$originalClassName> entities) =>
      insertAll(
        ${originalClassName}Table.tableNameConst,
        entities.map((e) => e.toRow()).toList(),
      );

  // DELETE ------------------------------------------------------------------
  /// ${softDelete ? 'Soft-deletes' : 'Deletes'} the row with primary key [id].
  Future<int> delete${originalClassName}ById(dynamic id) async =>
      $deleteById;

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> delete${originalClassName}Where(String field, dynamic value) async {
    if (!${originalClassName}Table.columnNames.contains(field)) {
      throw ArgumentError.value(field, 'field', 'Unknown column of $tableName');
    }
    return runSql<int>(
      'DELETE FROM $qTable WHERE \${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flush${originalClassName}s() async =>
      runSql<int>('DELETE FROM $qTable');

  // RESTORE ------------------------------------------------------------------
  Future<int> restore${originalClassName}ById(dynamic id) async =>
      runSql<int>(
        'UPDATE $qTable SET "deleted_at" = NULL WHERE $qPk = ?',
        positionalParams: <dynamic>[id],
      );

  // UPDATE ------------------------------------------------------------------
  Future<void> update$originalClassName($originalClassName entity) async {
    await runSql(
      'UPDATE $qTable SET $setClause WHERE $qPk = ?',
      positionalParams: <dynamic>[
        $positionalUpdate
      ],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsert$originalClassName($originalClassName entity) async {
    await runSql(
      'INSERT INTO $qTable ($csvColumnNames) VALUES ($csvPlaceholders) '
      '${nonPk.isEmpty ? 'ON CONFLICT($qPk) DO NOTHING' : 'ON CONFLICT($qPk) DO UPDATE SET $setClause'}',
      positionalParams: <dynamic>[
        $positionalFromEntity$upsertParams
      ],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<$originalClassName>> findAll${originalClassName}s({bool includeDeleted = false}) async {
    final String query = $selectAllQuery;

    return runSql<List<$originalClassName>>(
      query,
      mapper: (rows) => rows.map(${originalClassName}Mapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [find${originalClassName}sBy] for a typed, always-bound alternative.
  Future<List<$originalClassName>> find${originalClassName}sWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query = $selectWhereQuery;

    return runSql<List<$originalClassName>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(${originalClassName}Mapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<$originalClassName>> find${originalClassName}sBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    $softFilter
    final rows = await query(
      ${originalClassName}Table.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(${originalClassName}Mapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> count${originalClassName}s({Where? where, bool includeDeleted = false}) {
    $softFilter
    return count(${originalClassName}Table.tableNameConst, where: scoped);
  }

}
''';
}
