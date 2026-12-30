# Vector search implementation report

## Scope and architecture

The public entry point is `SqlEngineDatabase.vector`. `VectorEngine` manages
collections; `VectorCollection` provides insert/insertAll, upsert/upsertAll,
get/getAll, delete/deleteAll, count, exists, clear and search. Search results
contain ID, distance, metadata and an optional embedding. Collection operations
are createCollection, getCollection, listCollections and deleteCollection.

All vector operations use existing database transactions, including savepoints
when called inside an application transaction. Batch insertion/upsert reuses the
existing prepared batch executor. Search uses the existing backpressure-aware
cursor stream and a private bounded max heap; no full candidate list is loaded
or sorted. Only final K hits are sorted. Per-hit metadata decoding is deferred
until a candidate enters the heap. Float32 decoding validates every candidate,
including losers. SQL identifiers are fixed internal constants; application
values are bound. There are no query-generator changes.

Schema initialization is lazy, transactional and deliberately not cached: rolling
back schema creation or reopening a connection cannot leave a stale ready flag.
Collection format version 1 is checked before operations. Collection identity
includes a SQLite-generated random token, protecting handles even when a rolled
back insert reuses an integer ID. Collection names and record IDs have explicit
validation. Application `user_version`, registered schemas and migrations are
untouched. Deleting records explicitly before a collection also works with
foreign keys disabled.

Codec, distance math and bounded selection are private implementation files.
The collection facade is separate from those components; a future accelerated
search path can replace its private search implementation without changing
collection methods. There is no speculative public backend or extension API.
No automatic background-isolate architecture exists in this repository, and none
was introduced. See README for transaction concurrency and isolate limitations.

Version 1 uses little-endian IEEE-754 Float32 bytes without a header, exactly
4D bytes for D components. Metadata is independent JSON text. Record creation
and modification timestamps are UTC milliseconds; upserts preserve creation.
Collections have a creation timestamp. No collection modification timestamp is
exposed. Byte lengths, finite values and cosine norms are checked on read.

## Compatibility and dependencies

No dependencies were added and no public APIs were removed. SDK declarations
remain Dart >=3.7.2 <4.0.0 and Flutter >=3.22.0. Verification uses the installed
Dart 3.14.3 / Flutter 3.50.3, with sqlite3 3.9.3 and SQLite 3.54.1 on macOS.
Minimum SDK and all dependency lower-bound combinations were not tested.

A checked-in SQLite fixture was created with the published pub.dev 2.2.0 package
in an isolated temporary package. Tests copy/open it, verify application schema
and migration history before/after vector use, reopen it, then apply an
application migration while preserving vector data. Fixture provenance and
regeneration instructions are in `test/fixtures/README.md`.

One shared executor change removes bound parameters from SQLite batch errors
before events and exception wrapping, preserving error codes/types. Successful
batch events already report only a row count. No new logging framework was
introduced; vector validation/corruption errors contain no payloads.

## Native accelerator investigation

No extension was installed or bundled. The existing `sqlite3` dependency exposes
native `ensureExtensionLoaded(SqliteExtension)` through `sqlite3_auto_extension`;
its `CommonDatabase` abstraction and existing WASM initializer do not provide a
portable load-extension operation. Supporting acceleration would require a
separately built native library/asset and a compatible web build, plus platform
integration testing.

`sqlite-vec` is a possible future backend: its upstream repository describes a C
extension for native and WASM environments and includes [MIT](https://github.com/asg017/sqlite-vec/blob/main/LICENSE-MIT)
and [Apache-2.0](https://github.com/asg017/sqlite-vec/blob/main/LICENSE-APACHE)
license files. [SQLite-Vector](https://github.com/sqliteai/sqlite-vector) is
another candidate with an Apache-2.0 license and native/WASM build instructions.
These licenses and build approaches were inspected; binary compatibility across
SQL Engine's targets has **not** been validated. Neither is a supported backend
in this release. Dynamic loading cannot be assumed on mobile or WASM. Baseline
exact search works without an extension and is not an ANN index.

## Files

Added:

- `lib/src/vector/vector_engine.dart`: collection management and lazy schema.
- `lib/src/vector/vector_collection.dart`: collection persistence and search.
- `lib/src/vector/vector_metric.dart`: distance semantics.
- `lib/src/vector/vector_record.dart`: records and strongly typed search results.
- `lib/src/vector/vector_exception.dart`: typed errors in SQL Engine hierarchy.
- `lib/src/vector/vector_codec.dart`: internal Float32 serialization/validation.
- `lib/src/vector/vector_math.dart`: internal distance calculation.
- `lib/src/vector/vector_top_k.dart`: internal bounded max heap.
- `test/vector_math_test.dart`, `test/vector_test.dart`, `test/fixtures/*`.
- `example/vector_search_example.dart`: runnable offline retrieval example.
- `benchmark/vector_benchmark.dart`, `benchmark/README.md`, `benchmark/results/*`.
- `tool/create_vector_legacy_fixture.dart`, `tool/vector_web_smoke.dart`,
  `tool/run_vector_web_smoke.mjs`.
- This report.

Modified: `lib/sql_engine.dart` (public exports),
`lib/src/classes/sql_engine_database.dart` (lazy vector accessor and batch error
redaction), `README.md` and `CHANGELOG.md`.

## Release scope and deferred work

Introduced in **2.3.0** as an optional additive feature. Metadata candidate filtering,
accelerated backends, ANN/HNSW/IVF, quantization, hybrid FTS ranking, vector code
generation and reactive vector queries are deferred. Embedding generation,
models and full RAG pipelines remain outside this module.

Search time is O(ND + N log K), plus O(K log K) final sorting. Large workloads can
occupy the calling isolate and serialize other vector operations on this
connection. Benchmark data is provided for assessing the baseline, not as a
claim that exact scans meet arbitrary production latency budgets. General
application metadata is stored and retrieved, but cannot yet filter candidates.

## Verification

Verified on Apple M1 (8 cores), 16 GiB RAM, macOS 27.2.1 ARM64:

| Check | Result |
|---|---|
| Baseline `flutter test` before changes | 208 passed |
| Final complete `flutter test`, including existing million-row stress tests | 244 passed (36 new vector tests) |
| `flutter test --platform chrome test/vector_math_test.dart` | 15 passed |
| `flutter analyze` | No issues |
| `dart analyze lib test benchmark tool example/vector_search_example.dart` | No issues |
| `dart format --output=none --set-exit-if-changed lib test benchmark tool example/vector_search_example.dart` | 97 files, zero changes |
| `dart run example/vector_search_example.dart` | Passed: Flutter result then Dart result |
| Browser persistence smoke runner | Passed, actual SQLite WASM/IndexedDB persistence and reopen |
| `dart run benchmark/vector_benchmark.dart --large` | All six cases completed |

Chrome 159.0.8154.113 ran the JS-compiled persistence smoke test against the
existing web driver, on localhost in an isolated temporary browser profile.
It checked collection creation, Float32 BLOB round trips, metadata, all three
metrics, batch insertion, upsert/delete/clear, isolation, and close/reopen using
IndexedDB. It did not test Flutter UI integration, browser-process restart,
mobile browsers or Safari/Firefox.

The original `example/web/sqlite3.wasm` failed to instantiate with the
installed sqlite3 3.9.3 binding (WASM import mismatch). No vector operation ran
with that asset. Browser persistence was then verified with the matching official
[sqlite3-3.9.3 release asset](https://github.com/simolus3/sqlite3.dart/releases/tag/sqlite3-3.9.3),
SHA-256 `e7451780e78c56ff864fe9317a0fbcd6aeb2e8de3beba7f5efd963202f7ec3d9`,
matching the release's published asset digest. The downloaded asset was used only
in a temporary test directory; no binary or driver initialization was changed.
Use a matching upstream WASM asset in web applications, as required by the
existing sqlite3 setup. The subsequent real-embedding Flutter example updates
its checked-in asset to sqlite3 3.5.2, matching `example/pubspec.lock`; see
[the example verification report](https://pub.dev/documentation/sql_engine/2.3.1/topics/Verification-topic.html).

Reproduce the browser smoke check from the repository root:

```sh
# Supply the sqlite3.wasm matching your resolved sqlite3 package version.
node --experimental-websocket tool/run_vector_web_smoke.mjs /path/to/sqlite3.wasm
# Node 22+ does not need --experimental-websocket.
# Outside macOS, set CHROME_EXECUTABLE to your Chrome/Chromium executable.
```

The runner compiles Dart to JavaScript, serves temporary assets over localhost,
launches a temporary headless Chrome profile, reports assertions and cleans up.
It uses only Node built-ins and requires no npm packages. Network access is not
needed once the SDK, browser and compatible WASM asset are installed.

Android, iOS, Windows and Linux persistence were not tested here. There is no
claim of production validation for those targets or minimum SDK combinations.
Metadata filtering is intentionally deferred: the existing `Where` abstraction
addresses table columns and exposes trusted raw SQL, so a safe JSON-field
adapter and its type/null semantics merit separate coverage. No unimplemented
filter API is exported. Basic metadata storage/retrieval is complete.

[Benchmark methodology/results](https://pub.dev/documentation/sql_engine/2.3.1/topics/Benchmarks-topic.html)
include all six requested dataset combinations and process memory measurements.

## Benchmark summary

All six requested combinations completed, from 100×384 to 10,000×1536.
The final 10,000×1536 run measured 941.29 ms for one atomic batch,
351.38 ms median top-5 and 313.26 ms median top-10, with a 78.40 MiB
SQLite file. The 10,000×384 case measured 419.44 ms batch and 519.04 ms
median top-10. Timings varied substantially on this uncontrolled desktop;
no performance guarantee is inferred. Process-lifetime peak RSS was 577.06 MiB,
including datasets, VM/JIT and SQLite memory. Full figures and conditions are in
the benchmark README and raw JSONL.
