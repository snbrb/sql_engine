import '../../sql_engine.dart';
import '../utils/string_utils.dart';
import 'generate_search_helpers.dart';

/// With [optionalId], `insert` may be called without the primary key, so that
/// SQLite assigns it. The model's constructor must accept a null key.
String generateModelCrudHelpers({
  required String className,
  required String tableName,
  required List<SqlColumn> columns,
  bool searchable = false,
  bool optionalId = false,
}) {
  final StringBuffer methodBuffer = StringBuffer();

  final List<SqlColumn> nonNullCols =
      columns.where((SqlColumn c) => !c.nullable).toList();
  final List<SqlColumn> nullableCols =
      columns.where((SqlColumn c) => c.nullable).toList();

  String parameter(SqlColumn c, {required bool optional}) {
    final String name = StringUtils.snakeToCamel(c.name);
    final String type = StringUtils.inferDartType(c);
    return optional ? '$type? $name' : 'required $type $name';
  }

  final String params = <String>[
    ...nonNullCols.map((SqlColumn c) => parameter(c, optional: false)),
    ...nullableCols.map((SqlColumn c) => parameter(c, optional: true)),
  ].join(',\n    ');

  final String insertParams = <String>[
    for (final SqlColumn c in nonNullCols)
      if (!(optionalId && c.primaryKey)) parameter(c, optional: false),
    for (final SqlColumn c in nonNullCols)
      if (optionalId && c.primaryKey) parameter(c, optional: true),
    ...nullableCols.map((SqlColumn c) => parameter(c, optional: true)),
  ].join(',\n    ');

  final String argList = <String>[
    ...nonNullCols.map(
      (SqlColumn c) =>
          '${StringUtils.snakeToCamel(c.name)}: ${StringUtils.snakeToCamel(c.name)}',
    ),
    ...nullableCols.map(
      (SqlColumn c) =>
          '${StringUtils.snakeToCamel(c.name)}: ${StringUtils.snakeToCamel(c.name)}',
    ),
  ].join(',\n      ');

  methodBuffer.writeln('''
  ${optionalId ? '/// Inserts a row and returns its id. Leave out the id to have SQLite assign it.' : '/// Inserts a row and returns its id.'}
  static Future<int> insert(SqlEngineDatabase db, {
    $insertParams,
  }) async {
    return db.insert$className($className(
      $argList
    ));
  }

  static Future<void> update(SqlEngineDatabase db, {
    $params,
  }) async {
    await db.update$className($className(
      $argList
    ));
  }

  static Future<void> upsert(SqlEngineDatabase db, {
    $params,
  }) async {
    await db.upsert$className($className(
      $argList
    ));
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.delete${className}ById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.delete${className}ById(id);
  }

  static Future<void> deleteWhere(SqlEngineDatabase db, String field, Object? value) async {
    await db.delete${className}Where(field, value);
  }

  static Future<List<$className>> findAll(SqlEngineDatabase db, {bool includeDeleted = false}) async {
    return await db.findAll${className}s(includeDeleted: includeDeleted);
  }

  static Future<List<$className>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.find${className}sWhere(condition, positionalParams, includeDeleted: includeDeleted);
  }
  
  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restore${className}ById(id);
  }

  static Future<List<$className>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.find${className}sBy(
    where: where,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
    includeDeleted: includeDeleted,
  );

  static Future<int> count(SqlEngineDatabase db, {Where? where, bool includeDeleted = false}) =>
      db.count${className}s(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(SqlEngineDatabase db, List<$className> entities) =>
      db.insertAll${className}s(entities);


  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flush${className}s();
  }
''');

  if (searchable) {
    methodBuffer.write(generateSearchCrudHelper(className));
  }

  return '''
class ${className}CrudHelpers {
$methodBuffer
}
''';
}
