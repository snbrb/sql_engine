# sql_engine gap analysis (baseline v2.0.7)

Not shipped in the package (listed in `.pubignore`). Severity: **C** critical, **I** important, **N** nice-to-have.
Status column: ✅ implemented in 2.1.0, 📝 documented only, ⏭ roadmap.

## Bugs found in existing code (verified by running them)

| # | Sev | Finding | Status |
|---|-----|---------|--------|
| B1 | C | `transaction()` is unusable: every `runSql` write issues its own `BEGIN`, which fails with "cannot start a transaction within a transaction". | ✅ |
| B2 | C | Soft delete writes `CURRENT_TIMESTAMP` (text) into an epoch-millis column; reading back with `includeDeleted` yields 1970-01-01. | ✅ |
| B3 | C | Generated `deleteXWhere(field, value)` interpolates `field` into SQL (injection). `createFTSTable` interpolates names/options. | ✅ |
| B4 | I | Generated `toRow()` maps `false` to `null` for nullable bools; `fromRow` maps NULL bool to `false`. | ✅ |
| B5 | I | `runSql` detects reads with `startsWith('SELECT')`: `WITH`, `PRAGMA`, `INSERT … RETURNING` return the wrong shape. | ✅ |
| B6 | I | `journal_mode` is only applied on first creation; never re-applied on later opens. `_migrations` table only created on a fresh DB, so upgraded legacy DBs have no table to insert into. | ✅ |
| B7 | I | No downgrade protection: opening a DB with `user_version` > `version` silently proceeds. | ✅ |
| B8 | I | `close()` throws `NullPatternError` if never opened; DB handle is kept after close; use after close gives obscure errors. | ✅ |
| B9 | I | `fromBytes` uses `input.buffer.asByteData()` ignoring `offsetInBytes` (wrong data for typed-data views). `toBytes()` casts `this.id as int` when the column is declared `nullable: false` but the Dart field is nullable (crash for unsaved rows). | offset ✅, nullable-PK cast ⏭ |
| B10 | I | `rollbackToVersion` does not delete/mark `_migrations` rows and runs outside `open()` safety. | ✅ |
| B11 | N | `print` logging only; no timing, no hook. | ✅ |
| B12 | N | Web driver reloads the wasm module on each `open()`; IndexedDB file path hard-coded; `isNewDatabase` always true on web (re-create tables on 2nd open). | fresh-detection ✅ (untested on web), rest 📝 |
| B13 | C | Only the first migration with a given version ran when several tables changed at the same version. | ✅ |
| B14 | N | `sqlite3_web` is a dependency but is not imported anywhere in `lib/`. | 📝 kept |
| B15 | I | `queryStream` built on `async*` buffered the entire result (synchronous producer never yields) — found by measurement. | ✅ |

## Gaps by area

### Query building
| Sev | Gap | Recommendation | Status |
|---|---|---|---|
| I | Only raw `WHERE` string + params | `Where` expression builder (eq/ne/lt/gt/like/in/isNull/and/or/not) that always binds params | ✅ |
| I | No ORDER BY / LIMIT / OFFSET | `OrderBy`, `limit`, `offset` on `query()` | ✅ |
| I | No pagination helpers | offset paging + keyset (`after:` cursor) | ✅ |
| I | No COUNT / EXISTS / aggregates | `count`, `exists`, `aggregate(sum/avg/min/max)` | ✅ |
| N | GROUP BY / DISTINCT / joins | `groupBy`, `distinct`; joins via raw `runSql` (documented) | ✅/📝 |
| I | `IN (...)` with >32766 vars (SQLite limit) | `Where.inList` chunking with OR groups; `chunked` helper for batch ops | ✅ |
| C | Identifier interpolation | `quoteIdentifier` everywhere in new APIs | ✅ |

### Writes
| Sev | Gap | Status |
|---|---|---|
| I | Batch insert/update/delete in one transaction with a single prepared statement | ✅ `insertAll`, `updateWhere`, `deleteWhere` |
| I | `INSERT OR REPLACE/IGNORE`, bulk upsert, generated id returned | ✅ `insertRow(conflict:)`, `upsertAll` |
| I | `RETURNING` | ✅ via `runSql` shape fix (B5) |
| N | `deleteAll/truncate`, soft-delete purge | ✅ `truncate`, `purgeDeleted` |

### Transactions
| Sev | Gap | Status |
|---|---|---|
| C | Working transactions (B1) | ✅ |
| I | Nested via SAVEPOINT, rollback on exception, original error preserved in `cause` | ✅ |
| I | deferred / immediate / exclusive | ✅ `TransactionMode` |
| I | `busy_timeout` + retry on SQLITE_BUSY | ✅ `busyTimeout`, `SqlBusyException` |
| N | read vs write transaction distinction | 📝 SQLite has one writer; use `deferred` for reads |

### Migrations
| Sev | Gap | Status |
|---|---|---|
| I | transactional, ordered, `user_version`, downgrade protection | ✅ (B6/B7) |
| I | `down` / rollback records history | ✅ (B10) |
| I | schema validation vs annotations | ✅ `validateSchema()` compares `PRAGMA table_info` |
| N | Code-first migrations, schema diff CLI | ⏭ (acknowledged by author) |
| N | data migrations | 📝 `up` may contain any SQL; multi-statement allowed |

### Reactive
| Sev | Gap | Status |
|---|---|---|
| I | Table change streams / watch queries | ✅ `tableChanges`, `watch` (uses sqlite update hook, coalesced) |

### Concurrency & performance
| Sev | Gap | Status |
|---|---|---|
| I | PRAGMAs: foreign_keys, synchronous, cache_size, mmap_size, temp_store | ✅ constructor options + `pragmas` map |
| I | Streaming large result sets | ✅ `queryStream` (cursor based) |
| I | prepared-statement reuse in batch ops | ✅ |
| I | Connection pool / background isolate | ⏭ sqlite3 handles cannot cross isolates; recommended design: one `SqlEngineDatabase` per isolate on same WAL file (supported now: WAL + busy timeout). A built-in pool is roadmap. |

### Data integrity
| Sev | Gap | Status |
|---|---|---|
| I | `foreign_keys` enforcement | ✅ default **on** (see CHANGELOG) |
| N | CHECK constraints, composite PK, BigInt/JSON/enum column types | ⏭ |
| N | SQLCipher open hook (`PRAGMA key` must be the first statement) | ⏭ |
| 📝 | `SqlType` currently: integer, text, real, boolean, date, blob | |

### Operations
| Sev | Gap | Status |
|---|---|---|
| I | idempotent close, `isOpen`, closed-use error | ✅ |
| I | `integrityCheck`, `vacuum`, `analyze`, `optimize` | ✅ |
| I | backup / export | ✅ `backupTo` (`VACUUM INTO`) |
| N | `deleteDatabase`, in-memory | ✅ |
| N | Encryption | 📝 use sqlcipher-linked sqlite3 build via `sqlite3` hooks; documented |

### Observability
| Sev | Gap | Status |
|---|---|---|
| I | Typed exceptions | ✅ `SqlConstraintException`, `SqlBusyException`, `SqlDatabaseClosedException`, `SqlMigrationException` (all extend `SqlEngineException`) |
| N | Timings + slow-query hook | ✅ `onQuery`, `slowQueryThreshold` |

### Codegen
| Sev | Gap | Status |
|---|---|---|
| C | Injection via `deleteXWhere` | ✅ validated against column allowlist |
| I | bool/NULL handling, soft-delete timestamps | ✅ |
| N | reserved keywords as column names | ✅ generated SQL quotes identifiers in new paths; legacy DDL unchanged |
| N | inheritance / name clashes | ⏭ |

### Web
`sqlite3_web` 0.9 is a dependency but the runtime driver still uses `sqlite3/wasm` + IndexedDB directly. Behaviour differences (no file path, no `VACUUM INTO` to disk, WAL unavailable, wasm asset required) are documented in README. Not executed in this environment unless noted in the release report.
