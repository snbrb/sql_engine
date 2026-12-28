/// Adds offline full-text search (SQLite FTS5) to a `@SqlTable` model.
///
/// `open()` creates an index named `<table>_fts`, keeps it in sync with
/// triggers and backfills rows that already exist, so no schema version bump or
/// hand-written migration is needed. The generator adds `search<Model>s` and
/// `<Model>CrudHelpers.search`.
///
/// Requirements (checked by the generator): every entry of [columns] is a
/// `SqlType.text` column of the latest schema, and the table has a single
/// `SqlType.integer` primary key.
///
/// ```dart
/// @SqlTable(tableName: 'products', version: 1)
/// @SqlSearchable(
///   columns: ['name', 'description'],
///   prefix: [2, 3],
///   weights: {'name': 10},
/// )
/// @SqlSchema(version: 1, columns: [...])
/// class Product { ... }
/// ```
class SqlSearchable {
  /// The text columns to index.
  final List<String> columns;

  /// FTS5 `tokenize` option: `unicode61` (SQLite's default), `ascii`,
  /// `porter` or `trigram`, optionally followed by that tokenizer's arguments,
  /// e.g. `'porter unicode61 remove_diacritics 2'`.
  final String? tokenizer;

  /// Lengths of the prefix indexes, e.g. `[2, 3]`. They speed up
  /// `SqlSearchMode.prefix` queries at the cost of a larger index.
  final List<int> prefix;

  /// BM25 weight per column (default `1`). A higher weight makes matches in
  /// that column count for more; `0` ignores the column when ranking.
  final Map<String, double> weights;

  /// Creates the annotation.
  const SqlSearchable({
    required this.columns,
    this.tokenizer,
    this.prefix = const <int>[],
    this.weights = const <String, double>{},
  });
}
