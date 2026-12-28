// Internal helpers that build the SQL for full-text search. Pure Dart, shared
// by the runtime and the code generator; not exported.

import '../annotations/sql_column.dart';
import '../annotations/sql_searchable.dart';
import '../enums/sql_type.dart';
import '../query/sql_identifier.dart';
import 'sql_search.dart';

/// Records which indexes sql_engine owns and the DDL they were built from.
const String searchRegistryTable = '_sql_engine_search';

/// Name of the FTS5 table indexing [table].
String searchIndexName(String table) => '${table}_fts';

/// Names of the insert, delete and update triggers of [table]'s index.
List<String> searchTriggerNames(String table) => <String>[
  for (final String suffix in <String>['ai', 'ad', 'au'])
    '${searchIndexName(table)}_$suffix',
];

String _sqlString(String s) => "'${s.replaceAll("'", "''")}'";

String _ftsColumn(String c) {
  final RegExpMatch? m = RegExp(
    r'^\s*(\w+)(\s+UNINDEXED)?\s*$',
    caseSensitive: false,
  ).firstMatch(c);
  if (m == null) {
    throw ArgumentError.value(c, 'columns', 'Invalid FTS column');
  }
  return '${quoteIdentifier(m.group(1)!)}${m.group(2) != null ? ' UNINDEXED' : ''}';
}

/// `CREATE VIRTUAL TABLE … USING fts5(…)`.
String ftsCreateSql({
  required String tableName,
  required List<String> columns,
  bool contentless = false,
  String? externalContentTable,
  String? contentRowId,
  String? tokenize,
  String? prefix,
}) {
  final String columnList = columns.map(_ftsColumn).join(', ');
  final List<String> options = <String>[
    if (externalContentTable != null)
      'content=${_sqlString(externalContentTable)}'
    else if (contentless)
      "content=''",
    if (contentRowId != null) 'content_rowid=${_sqlString(contentRowId)}',
    if (tokenize != null) 'tokenize=${_sqlString(tokenize)}',
    if (prefix != null) 'prefix=${_sqlString(prefix)}',
  ];
  final String optionsSql = options.isNotEmpty ? ', ${options.join(', ')}' : '';
  return 'CREATE VIRTUAL TABLE ${quoteIdentifier(tableName)} USING fts5($columnList$optionsSql);';
}

/// The statements creating [table]'s index: the FTS5 table followed by the
/// insert, delete and update triggers.
///
/// The index is "external content": it stores no copy of the text and reads it
/// from [table] by [rowId], so the triggers must hand FTS5 the old values when
/// removing a row.
List<String> searchIndexDdl(String table, String rowId, SqlSearchable config) {
  final String fts = quoteIdentifier(searchIndexName(table));
  final String source = quoteIdentifier(table);
  final String names = config.columns.map(quoteIdentifier).join(', ');
  String values(String row) => <String>[
    '$row.${quoteIdentifier(rowId)}',
    for (final String c in config.columns) '$row.${quoteIdentifier(c)}',
  ].join(', ');
  final String add =
      'INSERT INTO $fts (rowid, $names) VALUES (${values('new')});';
  final String remove =
      'INSERT INTO $fts ($fts, rowid, $names) '
      "VALUES ('delete', ${values('old')});";
  final String changed = <String>[rowId, ...config.columns]
      .map(quoteIdentifier)
      .map((String c) => 'old.$c IS NOT new.$c COLLATE BINARY')
      .join(' OR ');
  final List<String> triggers =
      searchTriggerNames(table).map(quoteIdentifier).toList();

  return <String>[
    ftsCreateSql(
      tableName: searchIndexName(table),
      columns: config.columns,
      externalContentTable: table,
      contentRowId: rowId,
      tokenize: config.tokenizer,
      prefix: config.prefix.isEmpty ? null : config.prefix.join(' '),
    ),
    'CREATE TRIGGER ${triggers[0]} AFTER INSERT ON $source BEGIN $add END;',
    'CREATE TRIGGER ${triggers[1]} AFTER DELETE ON $source BEGIN $remove END;',
    'CREATE TRIGGER ${triggers[2]} AFTER UPDATE ON $source '
        'WHEN $changed BEGIN $remove $add END;',
  ];
}

/// What is wrong with [config] on its own, or `null` when it is valid.
String? searchableError(SqlSearchable config) {
  if (config.columns.isEmpty) {
    return 'columns must not be empty';
  }
  final Set<String> seen = <String>{};
  for (final String c in config.columns) {
    if (!RegExp(r'^\w+$').hasMatch(c)) {
      return 'column "$c" must contain only letters, digits and underscores';
    }
    if (c.toLowerCase() == 'rank' || c.toLowerCase() == 'rowid') {
      return 'column "$c" has a name reserved by FTS5';
    }
    if (!seen.add(c.toLowerCase())) {
      return 'column "$c" is listed twice';
    }
  }
  final String? tokenizer = config.tokenizer;
  if (tokenizer != null) {
    const List<String> builtIn = <String>[
      'unicode61',
      'ascii',
      'porter',
      'trigram',
    ];
    if (!builtIn.contains(tokenizer.trim().split(RegExp(r'\s+')).first) ||
        tokenizer.contains('\u0000')) {
      return 'tokenizer "$tokenizer" must start with one of '
          '${builtIn.join(', ')}';
    }
  }
  if (config.prefix.any((int p) => p < 1 || p > 999) ||
      config.prefix.length > 31) {
    return 'prefix takes at most 31 lengths, each from 1 to 999';
  }
  for (final MapEntry<String, double> w in config.weights.entries) {
    if (!config.columns.contains(w.key)) {
      return 'weight given for "${w.key}", which is not a searchable column';
    }
    if (!w.value.isFinite || w.value < 0) {
      return 'weight of "${w.key}" must be a finite number >= 0';
    }
  }
  return null;
}

/// Validates [config] against the latest schema's [columns].
String? searchableSchemaError(SqlSearchable config, List<SqlColumn> columns) {
  final String? error = searchableError(config);
  if (error != null) {
    return error;
  }
  final List<SqlColumn> keys =
      columns.where((SqlColumn c) => c.primaryKey).toList();
  if (keys.length != 1 || keys.single.type != SqlType.integer) {
    return 'full-text search needs a single SqlType.integer primary key';
  }
  for (final String name in config.columns) {
    final Iterable<SqlColumn> match = columns.where(
      (SqlColumn c) => c.name == name,
    );
    if (match.isEmpty) {
      return 'searchable column "$name" does not exist in the latest schema';
    }
    if (match.first.type != SqlType.text) {
      return 'searchable column "$name" must be SqlType.text, '
          'not SqlType.${match.first.type.name}';
    }
  }
  return null;
}

/// Turns user input into an FTS5 `MATCH` expression, or `null` when it holds
/// nothing searchable.
///
/// Except in [SqlSearchMode.advanced], every word is emitted as a quoted FTS5
/// string so operators and punctuation are taken literally.
String? searchMatchExpression(
  String query,
  SqlSearchMode mode, {
  String? tokenizer,
}) {
  final String text = query.replaceAll('\u0000', ' ').trim();
  if (text.isEmpty) {
    return null;
  }
  if (mode == SqlSearchMode.advanced) {
    return text;
  }
  // A word without any token character (such as "-") would be an empty phrase
  // and match nothing, hiding the hits of the other words. Tokenizers that can
  // index symbols get every word.
  final bool indexesSymbols =
      tokenizer != null &&
      RegExp('trigram|tokenchars|categories').hasMatch(tokenizer);
  final RegExp tokenChar = RegExp(r'[\p{L}\p{N}\p{Co}]', unicode: true);
  final List<String> words = <String>[
    for (final String word in text.split(RegExp(r'\s+')))
      if (indexesSymbols || tokenChar.hasMatch(word)) word,
  ];
  if (words.isEmpty) {
    return null;
  }
  String quote(String s) => '"${s.replaceAll('"', '""')}"';
  switch (mode) {
    case SqlSearchMode.phrase:
      return quote(words.join(' '));
    case SqlSearchMode.prefix:
      return words.map((String w) => '${quote(w)} *').join(' ');
    case SqlSearchMode.keywords:
    case SqlSearchMode.advanced:
      return words.map(quote).join(' ');
  }
}
