# Database guide

SQL Engine wraps SQLite with typed queries, transactions, migrations, streaming
and optional code generation. Import its public entry point:

```dart
import 'package:sql_engine/sql_engine.dart';
```

## Install

```yaml
dependencies:
  sql_engine: ^2.4.0

dev_dependencies:
  build_runner: ^2.15.1 # Only needed when using code generation.
```

Run `flutter pub get`. Vector storage and raw SQL do not require code generation.
The declared package environment is Dart `>=3.7.2 <4.0.0` and Flutter `>=3.22.0`;
your SDK must also satisfy the versions selected for transitive dependencies.
Version 2.3.0 was verified with Dart 3.14.3 and Flutter 3.50.3; minimum SDK and
all dependency lower-bound combinations were not exercised.

## Open, query and close

```dart
Future<void> main() async {
  final db = SqlEngineDatabase(dbPath: ':memory:', enableLog: false);
  await db.open();
  try {
    await db.executeScript('''
      CREATE TABLE notes (
        id INTEGER PRIMARY KEY,
        title TEXT NOT NULL,
        archived INTEGER NOT NULL DEFAULT 0
      );
    ''');
    await db.insertRow('notes', {'title': 'Learn Flutter'});
    final notes = await db.query(
      'notes',
      where: Where.eq('archived', 0),
      orderBy: [OrderBy.asc('id')],
      limit: 20,
    );
    print(notes);
  } finally {
    await db.close();
  }
}
```

Use a writable application database path for native file persistence. Choose
that location using your app's normal platform-storage integration, rather than
assuming the current working directory is writable on a phone. Native
`:memory:` connections are temporary. The web driver uses IndexedDB-backed
files; see the web setup section below.

`open()` and `close()` are idempotent. Operations before opening or after closing
throw `SqlDatabaseClosedException`. Do not close a connection with an active
cursor or from the middle of its transaction. A SQLite connection cannot be
transferred between isolates.

## Generated models and databases

Define `note.dart`:

```dart
import 'package:sql_engine/sql_engine.dart';

part 'note.g.dart';

@SqlTable(tableName: 'notes', version: 1)
@SqlSchema(
  version: 1,
  columns: [
    SqlColumn(
      name: 'id',
      type: SqlType.integer,
      primaryKey: true,
      autoincrement: true,
      nullable: false,
    ),
    SqlColumn(name: 'title', type: SqlType.text, nullable: false),
  ],
)
class Note {
  final int? id;
  final String title;

  const Note({this.id, required this.title});
}
```

Run `dart run build_runner build`. Register the generated table before opening:

```dart
final db = SqlEngineDatabase(dbPath: 'notes.sqlite', enableLog: false)
  ..registerTable([const NoteTable()]);
await db.open();
try {
  final id = await NoteCrudHelpers.insert(db, title: 'Learn Flutter');
  final notes = await NoteCrudHelpers.findAll(db);
  print('Saved note $id: ${notes.first.title}');
} finally {
  await db.close();
}
```

SQLite assigns the `id` when you leave it out, and `insert` returns it. This
needs an integer primary key and a nullable field, such as `final int? id`.

For automatic registration, define an application database in a separate file:

```dart
import 'package:sql_engine/sql_engine.dart';
import 'note.dart';

part 'app_database.g.dart';

@SqlDatabase(version: 1, models: [Note])
class AppDatabase {}
```

After generation, use `$AppDatabase(dbPath: yourPath)`. The generated subclass
registers its tables and migration list and inherits the entire database API,
including `db.vector`. Adding vector search does not require regenerating your
models or changing the application schema version.

## Indexes, seed data and soft delete

Declare an index on real columns with `@SqlIndex(name: 'idx_note_title',
columns: ['title'])`. The generated table provides the index statements and the
database creates them for the registered schema.

`@SqlSchema(seedData: [{'title': 'Welcome'}], ...)` supplies initial rows when
creating a fresh database. Seeding does not replace existing data or rerun on
every open. Review upgrade/data-migration behavior separately when adding seed
requirements to an application already in use.

For soft deletion, use `@SqlTable(softDelete: true, ...)` and a nullable
`deleted_at` column with `SqlType.date` in the schema/model. Generated delete
helpers mark that column with epoch milliseconds. Find helpers omit deleted
rows by default; use `includeDeleted: true` to include them. Generated
`restoreById` helpers clear the marker, while `db.purgeDeleted` removes
soft-deleted rows permanently. This behavior applies to annotated application
tables; vector collection `delete` removes the vector record directly.

Generated mappers use the declared SQLite column types. Boolean values store
as `0`/`1`; dates use epoch milliseconds, with legacy timestamp text supported
when decoding. Generated `toBytes()`/`fromBytes()` helpers serialize model rows
for binary caching/transfer. That model-row encoding is separate from the
vector module's fixed little-endian Float32 embedding representation.

## Typed queries and bound SQL

`Where` supports equality, numeric comparisons, null checks, LIKE, ranges,
IN/NOT IN and boolean composition. `OrderBy` quotes column identifiers.

```dart
final notes = await db.query(
  'notes',
  where: Where.gt('id', 100) & Where.like('title', 'Flutter%'),
  orderBy: [OrderBy.asc('id')],
  limit: 20,
);
final count = await db.count('notes');
final exists = await db.exists('notes', where: Where.eq('id', 123));
```

Keyset pagination uses a stable ordering and a condition such as
`Where.gt('id', lastId)`. `Where.inList` binds large sets as a JSON array to avoid
SQLite's bound-variable limit. Use `Where.raw` only for trusted SQL fragments.

Raw SQL remains available; bind application values:

```dart
final rows = await db.queryRaw(
  'SELECT id, title FROM notes WHERE title LIKE ?',
  ['%Flutter%'],
);
```

`runSql<T>` supports row-producing statements, including `RETURNING`, `WITH` and
`PRAGMA`. `executeScript` executes trusted, unparameterized SQL scripts. Do not
build SQL by interpolating untrusted identifiers or values.

## Batch writes and transactions

```dart
await db.insertAll('notes', [
  {'title': 'Flutter widgets'},
  {'title': 'Dart futures'},
]);
await db.upsertAll('notes', [
  {'id': 1, 'title': 'Updated note'},
], conflictColumns: ['id']);

await db.transaction(() async {
  await db.updateWhere('notes', {'title': 'Revised'}, Where.eq('id', 1));
  await db.deleteWhere('notes', Where.eq('id', 2));
});
```

Batch writes reuse one prepared statement and run atomically. Rows in a batch
must have matching keys. Upserts update supplied non-conflict columns unless
explicit `updateColumns` are provided.

Concurrent top-level transactions on one instance queue. Nested transaction
calls become savepoints: failures can roll back the inner work independently.
Await operations sequentially inside a transaction; do not run nested savepoint
operations concurrently with `Future.wait`. `TransactionMode.immediate` acquires
the write lock at the beginning; the default is deferred. Raw methods outside
the transaction callback retain the existing connection behavior and should be
serialized with long transactions or active cursors on that connection.

## Migrations and schema validation

For annotated tables, retain earlier `@SqlSchema` definitions and add the next
version, update `@SqlTable.version`, regenerate, and review the emitted SQL.
For manual registration, provide the appropriate `SqlEngineMigration` list.
Bump the database's `version` when upgrading an application schema.

Leaving a column out of the next `@SqlSchema` **deletes the column and its data**
when a user's database upgrades. To rename a column instead, set `renamedFrom`
on the new one:

```dart
SqlColumn(name: 'heading', type: SqlType.text, renamedFrom: 'title'),
```

The build stops with an explanation when a change cannot be applied to existing
rows: a new `NOT NULL` column without a `defaultValue`, or a removed primary key.
Changing the type or constraints of an existing column is not migrated; only new
installations get the new definition.

On open, SQL Engine reads `PRAGMA user_version`, rejects downgrades, runs all
missing migration steps atomically and records history in `_migrations`.
`rollbackToVersion(n)` executes configured down scripts atomically. Fresh
installations create the latest registered schema directly.

`validateSchema()` compares registered table definitions with the live database
on native platforms. Review migration SQL and test real upgrade paths; version
numbers and application data migrations remain the application's responsibility.
Internal vector tables have an independent format version and are excluded from
registered application-schema comparison. Creating a vector collection does
not change `user_version` or require an application migration.

## Streaming, changes and observability

```dart
await for (final row in db.queryStream('SELECT * FROM notes')) {
  print(row);
}
final subscription = db.watch(
  'SELECT * FROM notes ORDER BY id',
  tables: ['notes'],
).listen((rows) => print(rows));
// Later: await subscription.cancel();
```

Cursor streams honor backpressure and release their statements when complete
or cancelled. Change notifications and watched queries observe this connection's
writes, not independent connections or isolates. Vector queries have no reactive
API in 2.3.0.

Database options include `JournalMode`, `foreignKeys`, `busyTimeout`, custom
pragmas, SQL logging, `onQuery`, `onSlowQuery` and `slowQueryThreshold`. Query
observers receive SQL, parameters, duration, row counts and errors. General SQL
logging can expose values: choose logging settings appropriate for your data.
Vector batch events/errors omit bound embedding and metadata payloads.

## Error types

All database-specific errors extend `SqlEngineException`:

| Error | Meaning |
|---|---|
| `SqlConstraintException` | Unique, primary-key, foreign-key, not-null or check constraint failure; inspect `kind` |
| `SqlBusyException` | SQLite busy/locked after the configured timeout |
| `SqlDatabaseClosedException` | Use before open or after close |
| `SqlMigrationException` | Missing/failed migration or attempted downgrade |
| `SqlSearchException` | Full-text search setup or query error |
| `VectorException` | Vector validation, configuration or storage error |

Specific vector failures have subclasses described in the vector guide. Catch
the appropriate subtype when your app can recover and retain the broader base
class for common error handling.

## Platform setup

Native drivers use the existing `sqlite3` dependency. Web applications must serve
a compatible `sqlite3.wasm` from the application's root URL. Use the official
asset for the resolved sqlite3 version. The example includes the asset matching
its lockfile and its upstream license/provenance. Data uses IndexedDB; the
current web driver uses a file path even for a `:memory:` argument. Prefer a
unique named database for each independent application/demo.

`deleteDatabase`, `backupTo` and `validateSchema` are not available on web.
WAL should not be assumed with the IndexedDB filesystem. On native platforms,
separate isolates must open separate handles; WAL and a busy timeout can help
when accessing a shared file. Encryption is not built in or verified here.

Vector persistence was verified on macOS ARM64 and Chrome; Android, iOS,
Windows, Linux, Safari and Firefox were not exercised for this release. Code
portability and the package's existing platform targets are not claims of
complete device validation.
