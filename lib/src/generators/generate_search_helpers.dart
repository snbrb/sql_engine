import '../annotations/sql_searchable.dart';

String _literal(String s) {
  final String escaped = s
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return "'$escaped'";
}

const String _params = '''
    int limit = 20,
    int offset = 0,
    Where? where,
    SqlSearchMode mode = SqlSearchMode.keywords,
    bool includeDeleted = false,
    SqlHighlight? highlight,
    SqlSnippet? snippet,''';

const String _arguments = '''
      limit: limit,
      offset: offset,
      where: where,
      mode: mode,
      includeDeleted: includeDeleted,
      highlight: highlight,
      snippet: snippet,''';

/// The `SqlEngineTable` overrides describing a searchable table.
String generateSearchTableMembers(
  SqlSearchable config, {
  required String rowIdColumn,
  required bool softDelete,
}) {
  final List<String> args = <String>[
    'columns: <String>[${config.columns.map(_literal).join(', ')}]',
    if (config.tokenizer != null) 'tokenizer: ${_literal(config.tokenizer!)}',
    if (config.prefix.isNotEmpty) 'prefix: <int>[${config.prefix.join(', ')}]',
    if (config.weights.isNotEmpty)
      'weights: <String, double>{${config.weights.entries.map((MapEntry<String, double> w) => '${_literal(w.key)}: ${w.value}').join(', ')}}',
  ];
  return '''
  @override
  SqlSearchable get searchable => const SqlSearchable(${args.join(', ')});

  @override
  String get searchRowIdColumn => ${_literal(rowIdColumn)};
${softDelete ? '''

  @override
  String get searchSoftDeleteColumn => 'deleted_at';
''' : ''}''';
}

/// The typed search extension and its `CrudHelpers` entry point.
String generateSearchExtension(String className) => '''
extension ${className}Search on SqlEngineDatabase {
  /// Full-text searches ${className}s, most relevant first. See
  /// [SqlEngineDatabase.search].
  Future<List<SqlSearchResult<$className>>> search${className}s(
    String query, {
$_params
  }) async {
    final hits = await search(
      ${className}Table.tableNameConst,
      query,
$_arguments
    );
    return hits.map((hit) => hit.map(${className}Mapper.fromRow)).toList();
  }
}
''';

/// The static `search` method added to `<Model>CrudHelpers`.
String generateSearchCrudHelper(String className) => '''
  static Future<List<SqlSearchResult<$className>>> search(
    SqlEngineDatabase db,
    String query, {
$_params
  }) => db.search${className}s(
      query,
$_arguments
  );
''';
