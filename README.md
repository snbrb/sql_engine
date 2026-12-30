# sql_engine

SQLite storage, queries and local AI retrieval for Dart and Flutter.

![sql_engine banner](https://raw.githubusercontent.com/snbrb/sql_engine/main/assets/banner01.png)

SQL Engine combines a small database API with optional model generation,
migrations, live queries, full-text search and persistent vector collections.
Generate embeddings with your preferred model, store them locally, and retrieve
related records without running a separate vector database.

## Install

```yaml
dependencies:
  sql_engine: ^2.3.0
```

```sh
flutter pub get
```

Add `build_runner: ^2.15.1` to `dev_dependencies` only if you use model/code
generation. Raw SQL and vector search work without generating code.

## Features

- **Vector search:** Float32 BLOB storage, cosine/L2/negative-dot-product
  distances, exact top-K retrieval, JSON metadata and atomic batches.
- **Full-text search:** FTS5 annotations, ranked queries, prefix/phrase modes,
  filtering, highlights and snippets.
- **Typed queries:** `Where`, `OrderBy`, paging, aggregates and bound values.
- **Generated models:** table definitions, row mappers, CRUD helpers, indexes,
  seed data, binary serializers and versioned migrations.
- **Transactions:** queued top-level transactions, nested savepoints and typed
  constraint/busy errors.
- **Streaming:** cursor-based queries, change notifications and watched SQL.
- **SQLite access:** raw SQL, pragmas, schema validation, integrity checks and
  native database maintenance.

## Vector search quick start

This complete example uses small illustrative vectors. Real applications supply
embeddings from the same model for documents and queries.

```dart
import 'package:sql_engine/sql_engine.dart';

Future<void> main() async {
  final db = SqlEngineDatabase(enableLog: false);
  await db.open();
  try {
    final notes = await db.vector.createCollection(
      name: 'notes',
      dimensions: 3,
      metric: VectorMetric.cosine,
    );
    await notes.upsertAll([
      VectorRecord(
        id: 'flutter',
        embedding: [1.0, 0.1, 0.0],
        metadata: {'title': 'Building Flutter interfaces'},
      ),
      VectorRecord(
        id: 'cooking',
        embedding: [0.0, 1.0, 0.0],
        metadata: {'title': 'Baking bread'},
      ),
    ]);

    final hits = await notes.search(embedding: [1.0, 0.0, 0.0], topK: 2);
    for (final hit in hits) {
      print('${hit.metadata?['title']}: ${hit.distance}');
    }
  } finally {
    await db.close();
  }
}
```

Native connections default to a temporary in-memory database. For native
persistence, pass `dbPath` pointing to a writable application database file.
Web uses the existing IndexedDB driver and requires a compatible SQLite WASM
asset. Vector tables are created lazily, independently of application migrations.
No new package dependency, native vector extension, cloud service or API key is
required by vector storage/search.

Collection methods: `createCollection`, `getCollection`, `listCollections` and
`deleteCollection`. Record methods: `insert`, `insertAll`, `upsert`, `upsertAll`,
`get`, `getAll`, `exists`, `count`, `delete`, `deleteAll`, `clear` and `search`.
Insert rejects duplicate IDs; upsert creates or replaces embedding/metadata.
Clear retains the collection; deleting a collection removes its records too.

| Metric | Returned distance | Ranking |
|---|---|---|
| `cosine` | `1 - cosine similarity` | Smaller is better; zero vectors rejected |
| `euclidean` | L2 distance | Smaller is better |
| `dotProduct` | Negative dot product | Higher dot products rank first |

Equal distances use deterministic ID ordering. Search omits embeddings from
hits unless `includeEmbedding: true`. Empty/mismatched vectors, non-finite
numbers, Float32 overflow and corrupt stored vectors fail explicitly.

## Flutter demo with real embeddings

```sh
cd example
flutter pub get
flutter run -d chrome
```

Open **Vector search with real embeddings**:

- **Offline mode:** genuine MiniLM document and question embeddings are bundled,
  so eight preset questions work immediately without inference or credentials.
- **Live mode:** a host-local MiniLM ONNX server embeds arbitrary new questions;
  Flutter performs the SQLite search on the device/browser.

Actual tested question: “Which garment would protect me from icy wind?” ranked
the winter jacket first, cosine distance **0.3898**. The eight labeled sample
questions all retrieved their expected first match, with complete rankings
checked against independent NumPy results after database close/reopen. These
small sample results are not a general embedding-quality benchmark.

See the [example setup](https://pub.dev/documentation/sql_engine/2.3.0/topics/Examples-topic.html) for the optional local server,
model provenance, mobile networking notes and live verification commands.
The model runs on the host computer in live mode, not inside the Flutter app.
Embedding generation and LLM inference are outside the SQL Engine module.

## Database quick start

```dart
final db = SqlEngineDatabase(enableLog: false);
await db.open();
try {
  await db.executeScript('''
    CREATE TABLE notes (id INTEGER PRIMARY KEY, title TEXT NOT NULL);
  ''');
  await db.insertRow('notes', {'title': 'Learn Flutter'});
  final rows = await db.query(
    'notes',
    where: Where.like('title', '%Flutter%'),
    orderBy: [OrderBy.asc('id')],
  );
  print(rows);
} finally {
  await db.close();
}
```

Define models with `@SqlTable` and `@SqlSchema`, then run
`dart run build_runner build` for generated table/CRUD/mapping helpers. The
`@SqlDatabase` annotation can generate an application database that registers
its models automatically. Add `@SqlSearchable(columns: ['title'])` to enable a
managed FTS5 index on an appropriate table.

## Guides and API reference

| Documentation | Contents |
|---|---|
| [Documentation index](https://pub.dev/documentation/sql_engine/2.3.0/topics/Documentation-topic.html) | All guides, examples and verification tools |
| [Database guide](https://pub.dev/documentation/sql_engine/2.3.0/topics/Database-topic.html) | Models, queries, batches, transactions, migrations, streams and platform setup |
| [Vector search guide](https://pub.dev/documentation/sql_engine/2.3.0/topics/Vector%20search-topic.html) | API reference, validation, metrics, storage, embedding integration and error handling |
| [Full-text search guide](https://pub.dev/documentation/sql_engine/2.3.0/topics/Full-text%20search-topic.html) | FTS5 setup, query modes, filtering, highlights and index behavior |
| [Real-embedding example](https://pub.dev/documentation/sql_engine/2.3.0/topics/Examples-topic.html) | Offline Flutter demo and fresh host-local inference |
| [API reference](https://pub.dev/documentation/sql_engine/2.3.0/) | Public classes, methods and developer-guide topics |
| [Benchmarks](https://pub.dev/documentation/sql_engine/2.3.0/topics/Benchmarks-topic.html) | Reproduction commands, full dataset matrix and measured memory/timings |
| [Changelog](https://pub.dev/packages/sql_engine/versions/2.3.0/changelog) | Release history and upgrade notes |

The database/vector/FTS guides are included as topic pages in the hosted API
reference as well as Markdown files in the package archive. Generate them
locally with `dart doc --validate-links`.

## Performance and platform limits

Vector search evaluates every candidate: `O(ND + N log K)` time, plus sorting the
final K results. A cursor and bounded heap avoid loading/sorting all candidates.
Math runs on the calling isolate; large searches can affect UI responsiveness.
Use an application-owned worker isolate on native platforms where appropriate.
There is no automatic background execution, ANN index, native acceleration,
metadata candidate filtering, hybrid FTS/vector ranking or reactive vector API
in 2.3.0. Post-filtering top-K hits does not produce the nearest K eligible items.

Vector persistence/retrieval was verified with macOS ARM64 Dart/Flutter tests and
Chrome SQLite WASM/IndexedDB, including the live Flutter demo. Android, iOS,
Windows, Linux, Safari and Firefox were not exercised for this feature. The
package declares Dart `>=3.7.2 <4.0.0` and Flutter `>=3.22.0`; selected dependencies
may require a newer SDK. Release checks used Dart 3.14.3 and Flutter 3.50.3.

The web example includes the SQLite WASM asset matching its dependency lockfile.
Serve the corresponding upstream `sqlite3.wasm` in other web applications and
update it when changing sqlite3 versions. Native file paths and mobile access
to a host-local model server need normal application/platform configuration.

## Support and license

[Report an issue](https://github.com/snbrb/sql_engine/issues) or contribute through
[GitHub](https://github.com/snbrb/sql_engine). SQL Engine is [MIT licensed](https://opensource.org/license/mit/).
Third-party model and SQLite WASM provenance are documented with the example;
model weights are not distributed with this package.
