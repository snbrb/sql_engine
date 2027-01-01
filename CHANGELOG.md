## [2.4.0] – 2027-01-01

### Fixed
- Generated `<Model>CrudHelpers.insert` no longer requires the id when SQLite can
  assign it (an integer primary key and a nullable model field), as the database
  guide already showed.
- Generated migrations now remove columns that the next `@SqlSchema` leaves out.
  They used to stay in upgraded databases, and a `NOT NULL` one made every later
  insert fail. Tables are rebuilt when SQLite cannot drop the column directly.
  **The removed column's data is deleted.** After regenerating, this applies to
  databases that have not yet passed that version.
- A `renamedFrom` kept in later schema versions is no longer applied again when a
  column with the old name is added back.

### Changed
- The build fails when a schema version adds a `NOT NULL` column without a
  `defaultValue`, or removes the primary key. The former used to create a nullable
  column in upgraded databases only.
- The build warns when a removed column looks like a rename without `renamedFrom`.

### Added
- `SqlEngineMigration.table`, `removedColumns` and `rebuildsTable` (optional).

### Upgrade note
- Databases already upgraded by an earlier release keep the leftover column. Remove
  it once after `open()`, if `PRAGMA table_info(<table>)` still lists it:
  `ALTER TABLE <table> DROP COLUMN <column>`. Drop indexes that use it first; a
  `UNIQUE` column needs a table rebuild.

## [2.3.1] – 2026-12-30

### Documentation
- Remove the README banner image.
- Rewrite the README in plain language with numbered steps and small examples
  for saving, reading, updating and deleting notes, plus vector search.
- Explain sample vectors versus real embeddings and how to run the Flutter demo.
- Update installation instructions and hosted guide links for 2.3.1.
- No runtime or public API changes.

## [2.3.0] – 2026-12-30

### Added
- Optional `SqlEngineDatabase.vector`: lazy, versioned SQLite vector collections
  independent of application schema generation and migrations.
- `VectorEngine`, `VectorCollection`, `VectorMetric`, `VectorRecord` and
  `VectorSearchResult`, plus typed vector validation/configuration/storage errors.
- Persistent little-endian Float32 BLOBs, JSON object metadata, UTC record
  timestamps, atomic prepared insert/upsert batches and collection/record CRUD.
- Exact cosine, Euclidean and negative-dot-product nearest-neighbour search with
  cursor scanning, bounded top-K selection, deterministic ties and optional
  embedding inclusion. No native extension or new dependency is required.
- Math/codec, persistence, rollback, concurrency, corruption and ranking tests;
  upgrade fixture created using the published 2.2.0 package; offline example,
  browser smoke tool, reproducible benchmarks and platform limitations.
- Flutter semantic-search demo with genuine MiniLM embeddings, bundled offline
  questions, optional local ONNX inference for new questions, and verification
  against independently generated NumPy rankings after database reopen.

### Documentation
- Dedicated vector, database and full-text search guides, real-embedding setup
  and reproduction instructions, and categorized API documentation.
- README refreshed for 2.3.0, including installation, executable quick starts,
  platform verification and links to the full guides.

### Fixed
- Batch SQLite errors no longer expose bound row parameters through exception
  causes or query events. Constraint and busy error types/codes are preserved.

### Limitations
- Exact scans execute on the calling isolate. Metadata filtering, native vector
  acceleration, ANN indexes and reactive vector queries are deferred.

## [2.2.0] – 2026-12-28

### Added
- **Offline full-text search (FTS5)** through the `@SqlSearchable(columns:, tokenizer:, prefix:, weights:)` annotation.
  - `open()` creates the `<table>_fts` index and its triggers, backfills existing rows, and rebuilds it after configuration changes, migrations and rollbacks. No schema version bump is needed.
  - `db.search(table, query)`, generated `search<Model>s` and `<Model>CrudHelpers.search`, returning `SqlSearchResult<T>` (model, BM25 score, highlights, snippets).
  - `SqlSearchMode.keywords` / `prefix` / `phrase` / `advanced`, `Where` filtering, pagination, soft-delete filtering.
  - `rebuildSearchIndex(table)`.
  - Exceptions `SqlSearchException`, `SqlSearchUnsupportedException`, `SqlSearchQueryException`.
- `SqlEngineTable.searchable`, `searchRowIdColumn` and `searchSoftDeleteColumn` (with defaults, for hand-written tables). Classes that `implements` `SqlEngineTable` instead of extending it must add these three members.
- Example app: a search-as-you-type page.
- Tests: 208 in the package (was 173).

### Changed
- Databases with a searchable table enable `PRAGMA recursive_triggers`. Others are unaffected.
- `fts5Supported` also checks SQLite's module list, so builds without compile-option diagnostics are detected correctly.

### Fixed
- Web: opening a database a second time (after `close()`, or a second database) threw `LateInitializationError`.

## [2.1.0] – 2026-12-20

### Added
- **Typed query builder**: `Where` (eq/ne/lt/gt/like/between/isNull/inList/notIn/and/or/not, `&` `|` `~`), `OrderBy`, `query`, `count`, `exists`, `aggregate` (sum/avg/min/max/total), `limit`/`offset`, `groupBy`, `distinct`; keyset pagination. `inList` of any size (JSON-bound above 500 values).
- **Batch/bulk writes**: `insertRow` (+`ConflictAlgorithm`), `insertAll`, `upsertAll`, `updateWhere`, `deleteWhere`, `truncate`, `purgeDeleted`.
- **Transactions**: working `transaction()`, nested transactions via savepoints, `TransactionMode` (deferred/immediate/exclusive), serialized top-level transactions, `isInTransaction`.
- **Typed exceptions**: `SqlConstraintException` (+`SqlConstraintKind`), `SqlBusyException`, `SqlDatabaseClosedException`, `SqlMigrationException` (all extend `SqlEngineException`).
- **Streaming & reactive**: `queryStream` (cursor-based, backpressure aware), `tableChanges`, `watch`.
- **Configuration**: `foreignKeys`, `busyTimeout`, `pragmas`, `onQuery`, `onSlowQuery`, `slowQueryThreshold`; forwarded by generated `$AppDatabase`.
- **Operations**: `integrityCheck`, `foreignKeyCheck`, `vacuum`, `analyze`, `optimize`, `backupTo`, `validateSchema`, `executeScript`, `deleteDatabase`, `isOpen`.
- Generated models: `find<Model>sBy`, `count<Model>s`, `insertAll<Model>s`, `<Model>Table.columnNames` / `tableNameConst`, `SqlCodec` value converters, `CrudHelpers.findBy/count/insertAll`.
- Downgrade protection: opening a database whose `user_version` is newer than the app throws `SqlMigrationException`.
- New tests (173 total, was 65): runtime, transactions, migrations (every upgrade path, partial failure, downgrade), codegen, stress (1M rows) and a reserved-word model.

### Changed
- **Foreign keys are enforced by default** (`foreignKeys: true`). Pass `foreignKeys: false` to restore the old behaviour.
- `close()` now returns `Future<void>` and is idempotent; use before `open()`/after `close()` throws `SqlDatabaseClosedException` (was `StateError`/`NullPatternError`).
- `runSql` decides row-returning vs. write by the prepared statement, not by the first word, so `WITH`, `PRAGMA` and `… RETURNING` return rows. `INSERT OR IGNORE` that ignores now returns `0`.
- `journal_mode` and the other pragmas are applied on every open, not just creation.
- Creation of a new database is atomic; a failing table creation leaves no half-built file.
- Generated SQL quotes table/column/index identifiers (reserved words such as `group`/`order` are now valid names). `insert<Model>` returns the new row id.
- `createFTSTable` validates/quotes its identifiers and options.
- Migration generator output unchanged in behaviour; description of applied steps in `_migrations` lists every table migrated at that version.

### Fixed
- **`transaction()` was unusable**: every write started its own `BEGIN` and failed with "cannot start a transaction within a transaction".
- **Soft delete wrote the text `CURRENT_TIMESTAMP`** into an epoch-millisecond column, which read back as 1970-01-01. Now stores epoch milliseconds (legacy text values are still read correctly).
- **SQL injection** through the `field` argument of generated `delete<Model>Where` / `Table.deleteWhere` (now checked against the column list and quoted) and through `createFTSTable` arguments.
- `toRow()` converted `false` to `NULL` for nullable booleans; `fromRow` mapped `NULL` to `false`.
- **Only the first migration of a version ran** when several tables changed in the same version; all of them run now (and roll back in reverse).
- Upgrading a database that lacks the `_migrations` table (legacy files) crashed; the table is created on demand.
- `rollbackToVersion` did not record anything and could leave a half-applied rollback; it is now atomic and marks `_migrations.rolled_back_at`.
- `<Model>CrudHelpers.restoreById` assumed the primary key was named `id`.
- `fromBytes` read wrong data for `Uint8List` views with a non-zero offset.
- Web: "fresh database" is now detected from the schema instead of always assuming a fresh database, so re-opening should no longer re-run table creation (not exercised on web in this release).
- `queryStream` backpressure (verified: 1M rows streamed with +3 MB RSS vs +328 MB loading all).
- Example app: replaced the stale Flutter "counter" widget test that never passed.

### Dependency updates
Constraints are ranges so both older and current Flutter/Dart SDKs resolve; tested at the lowest bound and at the latest release (Flutter 3.50.3 / Dart 3.14.3).

| Package | Old | New |
|---|---|---|
| analyzer | ^7.4.4 | >=13.0.0 <15.0.0 (tested 13.0.0 and 14.8.0) |
| build | ^2.4.0 | >=4.0.7 <6.0.0 (tested 4.0.7 and 5.0.0) |
| source_gen | ^2.0.0 | >=4.2.4 <5.0.0 (tested 4.2.4 and 4.3.1) |
| sqlite3 | ^3.2.0 | >=3.5.2 <4.0.0 (tested 3.5.2 and 3.9.3) |
| sqlite3_web | ^0.6.0 | ^0.9.7 |
| meta | ^1.16.0 | ^1.18.0 |
| build_runner (dev) | ^2.4.15 | ^2.15.1 |
| flutter_lints (dev) | ^5.0.0 | ^6.0.0 |

SDK constraint unchanged (`>=3.7.2 <4.0.0`).

## [2.0.7] – 2026-03-28
### Updated

- dependencies are updated 

## [2.0.6] – 2025-08-09
### Updated

- dependencies are updated 

## [2.0.5] – 2025-07-05

### Added

* **Binary Serialization Helpers (`toBytes` / `fromBytes`)**  
  Every generated model now includes a zero‑allocation binary codec:

  ```dart
  final bytes = user.toBytes();          // → Uint8List
  final user2 = UserBinary.fromBytes(bytes);
  ```

  * Column order follows the latest `@SqlSchema`.
  * Little‑endian layout with compact variable‑length encoding for `String` and `BLOB`.
  * Nullable columns use a one‑byte presence flag (0 / 1).
  * Fully type‑safe – `DateTime` stored as `int64` milliseconds, `bool` as `0/1`.
  * Thorough test‑suite (`test/binary_codec_test.dart`) covers:
    * Round‑trip of all field types
    * Nullable vs non‑nullable columns
    * Edge‑cases: empty strings/blobs, max/min numeric values, very long payloads.

  #### Example
  ```dart
  final order = Order(
    id: 9,
    customerId: 42,
    orderDate: DateTime.utc(2025, 7, 1, 18),
    total: 123.45,
  );

  final data = order.toBytes();          // serialize
  final copy = OrderBinary.fromBytes(data);

  assert(copy.total == 123.45);          // 
  ```



## [2.0.4] – 2025-06-29

###  Added

- **Soft Delete Support**
  - You can now enable soft deletion using `@SqlTable(softDelete: true)`.
    ```dart
    @SqlTable(tableName: 'users', version: 1, softDelete: true)
    class User { ... }
    ```
  - When enabled:
    - All `deleteById()` operations update `deleted_at = CURRENT_TIMESTAMP` instead of removing rows.
    - All `findAll()` and `findWhere()` queries automatically **exclude soft-deleted rows** by default.
    - Use `includeDeleted: true` to include them.
    - A new helper `restoreById()` is generated to restore soft-deleted rows.
  - Supports:
    - Nullable `deleted_at` column (added automatically if missing)
    - Standard SQLite timestamp
    - Reversible deletes via `restoreById()`

  #### Example
  ```dart
  await UserCrudHelpers.deleteById(db, 5); // sets deleted_at
  await UserCrudHelpers.findAll(db); // excludes deleted
  await UserCrudHelpers.findAll(db, includeDeleted: true); // includes deleted
  await UserCrudHelpers.restoreById(db, 5); // restores record
  ```

  > Fully tested under `test/soft_delete_test.dart` — including restore and manual inspection via raw SQL.



## [2.0.3] - 2025-06-12

###  Added

- **Initial Seed Data Support**
  - `@SqlSchema` now accepts a `seedData` field:
    ```dart
    @SqlSchema(
      version: 1,
      columns: [...],
      seedData: [
        {'name': 'Alice', 'male': false},
        {'name': 'Bob', 'male': true},
      ],
    )
    ```
  - Seed rows are **automatically inserted** into the table **on first creation only**.
  - Supports:
    - `DateTime` (use `millisecondsSinceEpoch`)
    - `bool` (stored as `0/1`)
    - `null` values
  - Automatically skipped if the table already exists.
  - Available during `db.open()` lifecycle — no extra config required.

### Example

```dart
@SqlSchema(
  version: 1,
  columns: [...],
  seedData: [
    {
      'name': 'Ada',
      'male': true,
      'created_at': DateTime(2024, 1, 1).millisecondsSinceEpoch,
    }
  ],
)
```

## [2.0.2] - 2025-06-10
- updated documentation for models


## [2.0.1] - 2025-06-08

### ✨ Added
- **Strongly-Typed CRUD Code Generation**  
  New generator methods now create full CRUD extensions for each model/table:
  - `insert<Entity>()`
  - `update<Entity>()`
  - `upsert<Entity>()`
  - `delete<Entity>ById()`
  - `delete<Entity>Where()`
  - `flush<Entity>s()`
  - `findAll<Entity>s()`
  - `find<Entity>sWhere()`

  These methods are emitted as `extension <Entity>Crud on SqlEngineDatabase`, with support for:
  - Named parameter helpers (`<Entity>CrudHelpers`)
  - Automatic conversion of `DateTime` → `millisecondsSinceEpoch`
  - Nullable field safety
  - Strongly-typed model mapping with `<Entity>Mapper.fromRow`

  #### Example
  ```dart
  await User.insert(
    db,
    id: 1,
    name: 'Jane Smith',
    male: true,
    createdAt: DateTime.now(),
  );

  final users = await User.findWhere(db, 'name = ?', 'Jane Smith');


## [2.0.0] - 2025-06-01

### ⚠️ Breaking Changes
- `SqlColumn.type` is now required to be a `SqlType` enum instead of a string. This improves type safety and autocompletion.
  - **Before:**
    ```dart
    SqlColumn(name: 'id', type: 'INTEGER')
    ```
  - **After:**
    ```dart
    SqlColumn(name: 'id', type: SqlType.integer)
    ```

- Code generators have been updated to map `SqlType` to proper SQL keywords in `CREATE TABLE`, `ALTER TABLE`, and index creation.


## [1.0.6] - 2025-05-04

### Added
- `enableLog` parameter to `SqlEngineDatabase` constructor. This allows consumers of the package to **disable or control logging**, instead of relying on a global compile-time flag.
  ```dart
  final db = SqlEngineDatabase(enableLog: false);


## [1.0.5] – 2025‑05‑03

### Fixed
* **Mapper code‑gen**
  * Removed illegal trailing `?` in `toRow()` for nullable fields (e.g. now emits  
    `'locationLat': locationLat,` instead of `'locationLat': locationLat?,`).
  * Null‑safe write for `DateTime` (`createdAt?.millisecondsSinceEpoch`) and for `bool`
    (`male == true ? 1 : null`).

### Added
* **`@SqlIndex` annotation**
  * Define one or more indexes per table.  
    ```dart
    @SqlIndex(name: 'idx_user_email', columns: ['email'])
    ```
  * Generator now outputs a `createIndexes` list inside each `*Table` class.
  * `_onCreate()` automatically executes all `CREATE INDEX` statements after tables
    are created.



### Migration
No breaking API changes. Re‑run `build_runner` to regenerate code and
indexes will be created automatically the next time the database is
initialized.


## [1.0.4] - 2025-05-03

### Added
- Introduced `@SqlIndex` annotation for defining named indexes on tables.
- Generator now reads and embeds indexes as part of the generated table class.
- Database applies all defined indexes automatically during `open()` on initial creation.
- Added `createIndexes` override in `SqlEngineTable` to allow per-table index registration.
- Added test support:
  - Verify index creation using `PRAGMA index_list`.
  - Verify index usage via `EXPLAIN QUERY PLAN`.

### Tests
* New tests verify:
  * Index is present (`PRAGMA index_list`)
  * Index is used (`EXPLAIN QUERY PLAN … USING INDEX`)
  
### Example usage

```dart
@SqlTable(tableName: 'users', version: 1)
@SqlIndex(name: 'idx_user_name', columns: ['name'])
class User { ... }
```

## [1.0.3] 
- Fixed analysis error.
- Added license