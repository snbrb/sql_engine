/// How the text passed to `SqlEngineDatabase.search` is interpreted.
enum SqlSearchMode {
  /// Plain text: every word must occur, in any order and any indexed column.
  /// FTS5 operators and punctuation have no special meaning (default).
  keywords,

  /// Plain text: like [keywords], but each word also matches words that start
  /// with it (`head` finds `headphones`). Suited to search-as-you-type.
  prefix,

  /// Plain text: the words must occur next to each other, in order, within one
  /// column.
  phrase,

  /// Raw [FTS5 query syntax](https://sqlite.org/fts5.html#full_text_query_syntax)
  /// (`AND`, `OR`, `NOT`, `NEAR`, `column : term`, `term*`). The value is still
  /// bound, so it cannot inject SQL, but invalid syntax throws
  /// `SqlSearchQueryException`.
  advanced,
}

/// Requests `SqlSearchResult.highlights`: each indexed column's full text with
/// the matched words wrapped in [start] and [end].
///
/// The column text itself is not escaped; escape it before rendering as HTML.
class SqlHighlight {
  /// Inserted before each match.
  final String start;

  /// Inserted after each match.
  final String end;

  /// Creates highlight options.
  const SqlHighlight({this.start = '<b>', this.end = '</b>'});
}

/// Requests `SqlSearchResult.snippets`: a short extract of each indexed column
/// around its matches.
class SqlSnippet {
  /// Inserted before each match.
  final String start;

  /// Inserted after each match.
  final String end;

  /// Marks text cut off at either side of the extract.
  final String ellipsis;

  /// Maximum length of the extract in tokens (1 to 64).
  final int maxTokens;

  /// Creates snippet options.
  const SqlSnippet({
    this.start = '<b>',
    this.end = '</b>',
    this.ellipsis = '…',
    this.maxTokens = 16,
  });
}

/// One full-text search hit.
///
/// {@category Full-text search}
class SqlSearchResult<T> {
  /// The matching row, as a column map or a mapped model.
  final T model;

  /// BM25 relevance; higher is more relevant. Only comparable between results
  /// of the same query.
  final double score;

  /// Highlighted text by column name (empty unless requested). Columns whose
  /// value is `NULL` are omitted.
  final Map<String, String> highlights;

  /// Extracts by column name (empty unless requested). Columns whose value is
  /// `NULL` are omitted.
  final Map<String, String> snippets;

  /// Creates a result.
  const SqlSearchResult({
    required this.model,
    required this.score,
    this.highlights = const <String, String>{},
    this.snippets = const <String, String>{},
  });

  /// The same hit with [model] converted by [convert].
  SqlSearchResult<R> map<R>(R Function(T model) convert) => SqlSearchResult<R>(
    model: convert(model),
    score: score,
    highlights: highlights,
    snippets: snippets,
  );
}

/// Convenience accessors for a list of search hits.
extension SqlSearchResultList<T> on List<SqlSearchResult<T>> {
  /// Just the matching models, most relevant first.
  List<T> get models => <T>[for (final SqlSearchResult<T> r in this) r.model];
}
