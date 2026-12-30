# Full-text search

Add one annotation to a model and re-run `build_runner`:

```dart
@SqlTable(tableName: 'products', version: 1)
@SqlSearchable(columns: ['name', 'description'])
@SqlSchema(
  version: 1,
  columns: [
    SqlColumn(name: 'id', type: SqlType.integer, primaryKey: true, autoincrement: true, nullable: false),
    SqlColumn(name: 'name', type: SqlType.text, nullable: false),
    SqlColumn(name: 'description', type: SqlType.text),
  ],
)
class Product { /* your fields */ }
```

Then search, entirely offline:

```dart
final hits = await db.searchProducts('wireless headphones', limit: 20);
for (final hit in hits) {
  print('${hit.model.name}  (score ${hit.score})');
}
final List<Product> products = hits.models; // without the scores
```

The same search is available as `ProductCrudHelpers.search(db, …)` and, without
code generation types, as `db.search('products', …)`.

**Nothing else to do.** `open()` creates the `products_fts` index and its
triggers and indexes the rows already in the table, so you can add the
annotation to an app that is in users' hands without a schema version bump or a
migration. Inserts, updates, deletes, upserts, `INSERT OR REPLACE`, batches and
rolled-back transactions all keep the index in step.

## Query options

```dart
final hits = await db.searchProducts(
  'wire head',
  mode: SqlSearchMode.prefix,          // keywords (default) | prefix | phrase | advanced
  where: Where.lt('price', 100),       // filter on any column of the table
  limit: 20,
  offset: 20,
  highlight: const SqlHighlight(start: '<mark>', end: '</mark>'),
  snippet: const SqlSnippet(maxTokens: 12),
  includeDeleted: false,               // soft-deleted rows are hidden by default
);
hits.first.highlights['name'];
hits.first.snippets['description'];
```

| Mode | `wire head` finds rows where… |
|---|---|
| `keywords` | both words occur, anywhere in the indexed columns |
| `prefix` | words *starting with* `wire` and `head` occur |
| `phrase` | `wire head` occurs as consecutive words in one column |
| `advanced` | [FTS5 syntax](https://sqlite.org/fts5.html#full_text_query_syntax) applies (`OR`, `NOT`, `NEAR`, `name : term`) |

All modes bind the text as a parameter. The first three treat punctuation and
operators literally, so user input can be passed straight through; `advanced`
throws `SqlSearchQueryException` for invalid syntax.

```dart
@SqlSearchable(
  columns: ['name', 'description'],
  tokenizer: 'porter unicode61',       // English stemming; or 'trigram' for substrings
  prefix: [2, 3],                      // faster prefix search, larger index
  weights: {'name': 10},               // BM25 column weights (default 1)
)
```

## Behavior and limitations

- Searchable columns must be `SqlType.text`, and the table needs a single
  `SqlType.integer` primary key. The generator reports anything else.
- Databases with a searchable table run with `PRAGMA recursive_triggers = ON`,
  so that `INSERT OR REPLACE` also removes the replaced row from the index. Your
  own triggers can then fire recursively too.
- The index is built during `open()` the first time, after a tokenizer, prefix or
  column change, and after a schema migration. On very large tables that takes a
  moment.
- Every program that writes the file needs FTS5, because the triggers use it. A
  tool that writes with `INSERT OR REPLACE` and recursive triggers off leaves
  stale entries; `db.rebuildSearchIndex('products')` repairs them.
- Soft-deleted rows stay indexed (so `restore…ById` needs no work) and slightly
  influence scores until purged.
- With the default tokenizer, text written without spaces between words
  (Chinese, Japanese, Thai) is not split into words; use `trigram`, which needs
  search terms of at least 3 characters.
- `tableChanges()` without a table filter also reports the index's internal
  `products_fts_*` tables.
- `SqlSearchUnsupportedException` is thrown by `open()` if SQLite lacks FTS5.
  The builds bundled by the `sqlite3` package include it.
