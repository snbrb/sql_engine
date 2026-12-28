# sql_engine

*A thin yet powerful SQLite layer for Dart & Flutter.*

![sql_engine banner](assets/banner01.png)

---

## Key features

- **Offline full-text search** *(2.2)* – add `@SqlSearchable` to a model for an FTS5 index, kept in sync, with ranked and highlighted results.
- **Raw SQL freedom** – run any statement you like (`JOIN`, `UPSERT`, FTS5…).
- **Schema annotations** – use `@SqlTable` + `@SqlSchema` to generate  
  `CREATE TABLE` scripts *and* versioned migrations automatically.
- **Two setup styles**
    1. *Low‑level* `SqlEngineDatabase` – explicit registration.
    2. *Drift‑style* `@SqlDatabase` – one annotation, everything wired for you.
- **Model mapping** – `fromRow` / `toRow` helpers are generated for each table.
- **Generated CRUD helpers** – just call `UserCrudHelpers.insert(...)` with named args.
- **No mirrors, no hidden allocations** – works on Flutter, server, CLI, Wasm.
- **Typed, always-bound queries** *(2.1)* – `Where`, `OrderBy`, paging, `count`/`exists`/aggregates.
- **Safe transactions** *(2.1)* – nested via savepoints, `immediate`/`exclusive` modes, typed errors.
- **Batch writes, streaming and live queries** *(2.1)* – `insertAll`, `upsertAll`, `queryStream`, `watch`.


---


### Raw bytes helpers *(v 2.0.5)*

New `toBytes()` / `fromBytes()` extension methods are now generated for every model. They serialize a row to a compact `Uint8List` and restore it back – perfect for binary caches, isolate transfers, or network blobs.

```dart
final bytes = user.toBytes();        //  Uint8List
await someCache.put('u1', bytes);

final raw   = await someCache.get('u1');
final user2 = User.fromBytes(raw);   // deep-equal to original
```

Under the hood, the generator packs non-null fields only and writes via `ByteData` for **zero-allocation** encoding.

---



## Full-text search (2.2)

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

### Options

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

### Things to know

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

---

## Soft Delete Support (2.0.4)
To include softDelete on a tabale annotate the table 
@SqlTable(tableName: 'users', version: 1, softDelete: true)
and your table should include `deleted_at`  column (`SqlType.date`) 
the generator enables soft delete behavior:

- `deleteById()` sets `deleted_at = CURRENT_TIMESTAMP`
- `findAll()` and `findWhere()` skip deleted rows by default
- `restoreById()` resets `deleted_at = NULL` to undelete the row
- Pass `includeDeleted: true` to include deleted rows in queries
- refer to test in test/soft_delete_test.dart

### Example

```dart
await UserCrudHelpers.deleteById(db, 2);

final active = await UserCrudHelpers.findAll(db);
final all = await UserCrudHelpers.findAll(db, includeDeleted: true);

await UserCrudHelpers.restoreById(db, 2);
```

`restoreById` is used in a soft delete system to "undo" a deletion by clearing the deleted_at timestamp for a specific record. 
---

##  NEW in 2.0.3: Initial Seed Data

You can now define **seed data** inside your `@SqlSchema` annotation.  
This allows you to auto-populate a table **on first creation only** — great for test users or static defaults.

### Example

```dart
@SqlSchema(
  version: 1,
  columns: [...],
  seedData: [
    {
      'name': 'Alice',
      'male': false,
      'created_at': DateTime(2025, 6, 1).millisecondsSinceEpoch,
    },
    {
      'name': 'Bob',
      'male': true,
      'created_at': DateTime(2025, 6, 2).millisecondsSinceEpoch,
    }
  ],
)
```

Seed data is inserted only if the table is being created for the first time.

Supported value types:
- `int`, `double`, `bool`, `String`, `DateTime` (as `millisecondsSinceEpoch`), `null`

---

## Install

```yaml
dependencies:
  sql_engine: ^2.2.0

dev_dependencies:
  build_runner: ^2.15.1
```

```bash
flutter pub get
dart run build_runner build
```

`sqlite3`, `source_gen` and `analyzer` come in transitively. (`--delete-conflicting-outputs`
has been removed in recent `build_runner` versions.)

---

##  Quick start

### 1. Define a model

```dart
import 'package:sql_engine/sql_engine.dart';

part 'user.g.dart';

@SqlTable(tableName: 'users', version: 1)
@SqlIndex(name: 'idx_user_email', columns: ['email'])

@SqlSchema(
  version: 1,
  columns: [
    SqlColumn(name: 'id', type: SqlType.integer, primaryKey: true, autoincrement: true, nullable: false),
    SqlColumn(name: 'name', type: SqlType.text, nullable: false),
    SqlColumn(name: 'male', type: SqlType.boolean),
    SqlColumn(name: 'created_at', type: SqlType.date),
    SqlColumn(name: 'data', type: SqlType.json),
  ],
)
class User {
  final int? id;
  final String name;
  final bool? male;
  final DateTime? createdAt;
  final Map<String, dynamic>? data;

  User({this.id, required this.name, this.male, this.createdAt, this.data});
}
```

---

### 2A. Manual database (explicit)

```dart
final db = SqlEngineDatabase();

db.registerTable([
  const UserTable(), // generated class
]);

await db.open(); // uses in-memory by default
```

---

##  NEW: CRUD Helper Methods (2.0.1)

Once your model is annotated, the generator will also emit strongly‑typed helpers like:

```dart
UserCrudHelpers.insert(db, id: 1, name: 'Alice', createdAt: DateTime.now());
UserCrudHelpers.deleteById(db, 1);
UserCrudHelpers.update(db, id: 1, name: 'New Name');
UserCrudHelpers.upsert(db, id: 1, name: 'Final Name');
UserCrudHelpers.findAll(db);
UserCrudHelpers.findWhere(db, 'name = ?', ['Alice']);
```

### Full example:

```dart
await UserCrudHelpers.insert(
  db,
  id: 1,
  name: 'Alice',
  male: false,
  createdAt: DateTime.now(),
  data: {'role': 'admin'},
);

await UserCrudHelpers.update(
  db,
  id: 1,
  name: 'Alice Updated',
);

final users = await UserCrudHelpers.findWhere(
  db,
  'name = ?',
  ['Alice Updated'],
);

await UserCrudHelpers.deleteById(db, 1);
```

These are generated per model and are available under `<ModelName>CrudHelpers`.

---

## CRUD cheat‑sheet

### Insert

```dart
await db.runSql(
  'INSERT INTO users (full_name, email) VALUES (?, ?)',
  positionalParams: ['Ada Lovelace', 'ada@history.dev'],
);
```

### Select + mapper

```dart
final users = await db.runSql<List<User>>(
  'SELECT * FROM users WHERE email LIKE ?',
  positionalParams: ['%@history.dev'],
  mapper: (rows) => rows.map(UserMapper.fromRow).toList(),
);
```

### Update

```dart
await db.runSql(
  'UPDATE users SET email = ? WHERE id = ?',
  positionalParams: ['ada@computing.io', 1],
);
```

### Upsert

```dart
await db.runSql(
  '''
  INSERT INTO users (id, full_name)
  VALUES (?, ?)
  ON CONFLICT(id) DO UPDATE SET full_name = excluded.full_name
  ''',
  positionalParams: [1, 'A. Lovelace‑Updated'],
);
```

### Join

```dart
final rows = await db.runSql('''
  SELECT u.full_name, o.total
  FROM users u
  JOIN orders o ON u.id = o.customer_id
  WHERE o.total > ?
''', positionalParams: [100]);
```

---

## What's new in 2.1

### Typed queries (no string building, values always bound)

```dart
final rows = await db.query(
  'users',
  where: Where.gte('age', 18) & (Where.like('name', 'A%') | Where.isNull('nick')),
  orderBy: [OrderBy.desc('created_at'), OrderBy.asc('id')],
  limit: 20,
  offset: 40,
);
await db.count('users', where: Where.eq('active', 1));
await db.exists('users', where: Where.eq('email', mail));
await db.aggregate('orders', AggregateFn.sum, 'total');
```

* **Keyset pagination** (fast for deep pages): `where: Where.gt('id', lastId)`, `orderBy: [OrderBy.asc('id')]`, `limit: 50`.
* `Where.inList` handles any list size: above 500 values it binds one JSON array instead of one variable per value, so SQLite's variable limit never bites.
* Identifiers are quoted with `quoteIdentifier`. Raw `Where.raw('…', [params])` is available for anything else.
* Generated models get `findUsersBy(where:, orderBy:, limit:, offset:)`, `countUsers()` and `insertAllUsers([...])`; `insertUser` now returns the new row id.

### Batch writes

```dart
await db.insertAll('events', rows);                       // one transaction, one prepared statement
await db.upsertAll('users', rows, conflictColumns: ['email']);
await db.insertRow('tags', {'name': 'x'}, conflict: ConflictAlgorithm.ignore);
await db.updateWhere('users', {'active': 0}, Where.lt('last_seen', cutoff));
await db.deleteWhere('users', Where.eq('banned', 1));
await db.truncate('log');                                  // also resets AUTOINCREMENT
await db.purgeDeleted('users', olderThan: DateTime.now().subtract(Duration(days: 30)));
```

`INSERT … RETURNING`, `WITH …` and `PRAGMA …` now work through `runSql` and return rows.

### Transactions

```dart
await db.transaction(() async {
  await db.insertRow('a', {'x': 1});
  try {
    await db.transaction(() async {          // nested ⇒ SAVEPOINT
      await db.insertRow('a', {'x': 2});
      throw StateError('undo just this part');
    });
  } on SqlEngineException {/* outer transaction continues */}
}, mode: TransactionMode.immediate);        // deferred | immediate | exclusive
```

Top-level transactions on one `SqlEngineDatabase` are queued, so they never interleave. SQLite has a single writer per file; use `immediate` for write transactions to fail fast on contention.

### Typed exceptions

All extend `SqlEngineException`:

| Exception | When |
|---|---|
| `SqlConstraintException` (`kind`: unique, primaryKey, notNull, foreignKey, check) | constraint violation |
| `SqlBusyException` | `SQLITE_BUSY`/`LOCKED` after `busyTimeout` |
| `SqlDatabaseClosedException` | used before `open()` / after `close()` |
| `SqlMigrationException` | failed migration, missing migration, **downgrade attempt** |

### Streaming and live queries

```dart
await for (final row in db.queryStream('SELECT * FROM events')) {…}   // cursor based, flat memory

db.watch('SELECT * FROM todos ORDER BY id', tables: ['todos'])
  .listen((rows) => setState(() => _rows = rows));                    // re-runs after each commit
```

`watch`/`tableChanges` observe writes made through the same connection.

### Configuration & observability

```dart
final db = SqlEngineDatabase(
  dbPath: path,
  mode: JournalMode.wal,
  foreignKeys: true,                                   // default ON in 2.1
  busyTimeout: const Duration(seconds: 5),
  pragmas: {'synchronous': 'NORMAL', 'cache_size': -20000, 'temp_store': 'MEMORY'},
  onQuery: (e) => log(e.toString()),                   // sql, params, duration, rows, error
  onSlowQuery: (e) => report(e), slowQueryThreshold: const Duration(milliseconds: 100),
);
```

### Operations

`integrityCheck()`, `foreignKeyCheck()`, `vacuum()`, `analyze()`, `optimize()`,
`backupTo(path)` (`VACUUM INTO`), `validateSchema()` (reports drift between the live DB and your annotations),
`SqlEngineDatabase.deleteDatabase(path)`, `close()` (idempotent), `isOpen`.

### Multiple isolates, encryption, web

* **Isolates:** a SQLite handle cannot cross isolates. Open one `SqlEngineDatabase` per isolate on the same file with `JournalMode.wal` and a `busyTimeout`; readers do not block the writer (measured in `test/stress_test.dart`).
* **Encryption:** not built in and not tested in this release. SQLCipher needs a SQLCipher-linked `sqlite3` library and `PRAGMA key` as the very first statement on the connection, which `SqlEngineDatabase.open()` does not currently allow (it applies its own pragmas first). An open hook is on the roadmap.
* **Web:** needs `sqlite3.wasm` served next to your app; data lives in IndexedDB. `deleteDatabase`, `backupTo` and `validateSchema` are not supported on web, and WAL is not expected to work with the IndexedDB file system. Full-text search, reopening and persistence across a page reload were checked in a Chromium browser. Use the `sqlite3.wasm` [released for your `sqlite3` package version](https://github.com/simolus3/sqlite3.dart/releases); a file from an older major version fails to load.

### Upgrading from 2.0.x

| Change | Action |
|---|---|
| Foreign keys are now **enforced by default** | Pass `foreignKeys: false` to keep the old behaviour. |
| Soft delete stores epoch milliseconds (was the text `CURRENT_TIMESTAMP`, which read back as 1970) | Old rows still load correctly; nothing to do. |
| `close()` returns `Future<void>`; using a closed/unopened DB throws `SqlDatabaseClosedException` (was `StateError`) | `await db.close()`; catch the new type. |
| Generated SQL quotes identifiers; reserved words work as table/column names | Re-run `build_runner`. |
| `deleteXWhere(field, …)` rejects unknown column names | Pass a real column name. |
| Needs `analyzer >=13 <15`, `source_gen ^4`, `build >=4 <6`, `sqlite3 >=3.5.2` (Dart ≥ 3.7.2) | `flutter pub upgrade`. |

---

## Migrations

Add a new `@SqlSchema(version: N+1, …)` block to your model, bump the `@SqlTable(version: N+1)`, run the generator again.

The tool emits idempotent `ALTER TABLE` statements (rename, add, etc.) and stores them inside `UserTable.migrations`.

When you open the database with a higher version value, the engine:

1. Reads `PRAGMA user_version`
2. Refuses to open a database written by a *newer* schema (`SqlMigrationException`)
3. Runs all missing migrations (every table's migration for each version) in one transaction
4. Updates `user_version` to the target and records the step in `_migrations`

`await db.rollbackToVersion(n)` runs the `down` scripts (reverse order) atomically and marks the steps in `_migrations.rolled_back_at`.

---

## Advanced topics

- Full-text search: see *Full-text search (2.2)*; `createFTSTable` for hand-managed FTS5 tables
- WAL vs DELETE journal modes (`JournalMode.wal`)
- Transactions (see *What's new in 2.1*)

- Row ↔ JSON helpers (see `example/`)

---

## Related terms

SQL, SQLite, FTS5, UPSERT, JOIN, WAL, migration, schema, Dart ORM.

---

## Contributing & roadmap

We welcome issues and PRs!

Planned features:
- CLI schema diff viewer
- Code‑first migrations (auto-generated `down` scripts)
- Built-in connection pool / background isolate
- CHECK constraints, composite keys, JSON/enum/BigInt column types

---

## Support

- File an issue on the [GitHub tracker](https://github.com/snbrb/sql_engine/issues)
- Or email: bilalrabbi@gmail.com

---

## Acknowledgments

Thanks to my mentor [skn3](https://github.com/skn3) for their support and guidance on this project and beyond!
