# Vector search

Vector search compares embeddings (numeric representations of documents, products
or memories) to find related items. Use it for local RAG retrieval, chatbot
memory, recommendations or semantic search. SQL Engine stores and searches the
vectors offline; generate embeddings with your own on-device model or a provider
such as OpenAI, Hugging Face, Gemini or Ollama. Use the same model and dimensions
for documents and queries. This module requires no credentials or service.

The following standalone program uses illustrative three-dimensional vectors.
For genuine model-generated vectors and new natural-language questions, use the
real-embedding example described below.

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

Run the complete offline example from the package root:

```sh
dart run example/vector_search_example.dart
```

For a Flutter UI with **real MiniLM embeddings**, open “Vector search with real
embeddings” in the example app. It includes an offline preset demo and optional
local model inference for new questions. See the [example setup and live
verification commands](https://pub.dev/documentation/sql_engine/2.3.1/topics/Examples-topic.html).

## Collections and records

- `db.vector.createCollection(name:, dimensions:, metric:)` is idempotent when
  configuration matches; a conflict throws `VectorCollectionConfigurationException`.
- `getCollection(name, dimensions:, metric:)` retrieves configuration and can
  check optional expectations. Missing collections throw
  `VectorCollectionNotFoundException`.
- `listCollections()` returns collection handles in name order.
  `deleteCollection(name)` atomically removes configuration and records.
- `insert` fails on duplicate IDs (`SqlConstraintException`). `upsert` replaces
  the embedding **and metadata**, creating the record if needed; omitting metadata
  sets it to null. Creation timestamps are preserved. `insertAll` / `upsertAll`
  accept `List<VectorRecord>`, reuse a prepared statement and are atomic.
- `get(id)` returns a `VectorRecord?`; `getAll(limit:, offset:)` pages in SQLite
  binary ID order. `exists(id)`, `count()`, `delete(id)`, `deleteAll(ids)` and
  `clear()` are also available. `clear()` retains collection configuration.
- Batch writes and delete/clear return affected record counts; delete and delete
  collection return booleans. Empty batches are valid but require an open database.
- Names are non-blank, at most 255 Dart string code units; IDs are non-blank, at
  most 1024 code units. Neither allows NUL. IDs are unique per collection.
- Metadata is an optional JSON object: string keys, nested lists/objects,
  strings, finite numbers, booleans and null. Cycles and custom objects are
  rejected. Record timestamps are UTC, with millisecond resolution.
- Collection handles survive closing/reopening the same file. Deletion,
  rolled-back creation or recreating an in-memory database invalidates old handles.

## Distances, precision and storage

| Metric | Returned distance | Interpretation |
|---|---|---|
| `VectorMetric.cosine` (default) | `1 - dot(a,b)/(norm(a)*norm(b))` | 0 = aligned, 1 = orthogonal, 2 = opposite |
| `VectorMetric.euclidean` | L2 distance | 0 = identical |
| `VectorMetric.dotProduct` | Negative dot product | Higher dot products rank first; distances may be negative |

Smaller distances always rank first. Equal distances use Dart string ID order
for deterministic results. Search returns at most `topK` records (`topK > 0`).
Embeddings are omitted from search results unless `includeEmbedding: true`.

Format version 1 stores exactly `dimensions * 4` bytes per embedding as IEEE-754
Float32 values in **little-endian** order, with no header or padding. The version
lives in collection configuration. Both documents and queries use this precision.
Positive dimensions are not limited to predefined model sizes. NaN, infinity,
Float32 overflow, empty/mismatched vectors and zero Float32 cosine vectors are
rejected. Nonzero values that round to zero are allowed for L2/dot product.
Corrupt byte lengths/components and unsupported stored versions/metrics fail
explicitly with `VectorStorageException`.

The lazily created `_sql_engine_vector_v1_collections` and
`_sql_engine_vector_v1_records` tables use indexed collection/record identifiers
and bound values. Reserve the `_sql_engine_vector_` namespace. Vector tables are
independent of generated application tables, migrations and `PRAGMA user_version`.
No dependencies, native extensions or initialization steps are added for users
who do not use vectors. Batch query events and errors omit bound row payloads.
Avoid embedding sensitive content in record IDs or collection names, which can
appear in normal SQL query logging.

## Performance and platform limits

Search is **exact**, evaluating every record in the collection. It uses the
existing cursor stream and a bounded top-K heap: `O(N*D + N*log(K))` time plus
`O(K*log(K))` final sorting, for N records of D dimensions. Retained candidates
are `O(K)`; including embeddings adds `O(K*D)` memory, with cursor buffering and
one decoded candidate as additional working memory. Returned metadata also
contributes to memory use. Writes validate/encode the batch in memory before
starting the atomic database write.

Math runs on the calling isolate. Cursor slices yield between turns, but large
searches can occupy that isolate; this feature adds no automatic isolate
execution. Use an application-owned worker isolate on native platforms when
needed. Searches hold a transaction snapshot and vector operations on the same
connection queue. Inside an explicit transaction, await vector calls sequentially
as with the existing nested savepoint API. Raw SQL and other non-vector APIs
retain the existing connection behavior; serialize them with long-running vector
operations. An indexed backend may be needed when exact scans exceed your
latency budget. This release has no ANN index, native acceleration, metadata
filtering or reactive vector queries. Filtering a top-K result afterwards does
not produce the nearest K eligible records; use separate collections for coarse
partitions until candidate filtering is added.

The code uses the existing native and web SQLite drivers. Verified here: macOS
ARM64 (Dart VM and Flutter tests), plus Chrome math/codec tests and actual IndexedDB persistence/reopen. See the
[implementation report](https://pub.dev/documentation/sql_engine/2.3.1/topics/Implementation-topic.html) for browser
persistence verification and exact test conditions. Android, iOS, Windows,
Linux, Safari and Firefox were not exercised. Web needs the usual compatible
`sqlite3.wasm` at the application's root URL, with IndexedDB persistence; the
example bundles an asset matching its lockfile; update it if you change the
resolved sqlite3 version. No vector-specific setup is required.

[Reproducible benchmarks and measured results](https://pub.dev/documentation/sql_engine/2.3.1/topics/Benchmarks-topic.html) include all
six requested dataset sizes; the 10,000-record runs are opt-in.

## Connect an embedding model

The retrieval pipeline is:

1. Generate an embedding for every document using your chosen model.
2. Store each vector and document metadata in a collection with matching dimensions.
3. Generate the user's query embedding with the **same model and preprocessing**.
4. Search the collection and use the retrieved text directly, or include it in
   an LLM prompt in your own RAG pipeline.

Matching dimensions alone does not make two models compatible. Use a collection
name that identifies your model/revision/preprocessing, and re-embed all records
when changing models. SQL Engine validates dimensions and metric, but does not
infer or validate a model identity from vector numbers. The optional demo
embedding client checks the pinned MiniLM model/revision explicitly.

On-device inference, a host-local model service, or a cloud embedding provider
can all supply `List<double>` vectors. No provider integration is built into the
package. The real-embedding Flutter example includes:

- `SemanticSearchStore`: indexing and search in SQLite.
- `LocalEmbeddingClient`: example-only HTTP integration with a local MiniLM server.
- `tool/real_embeddings`: model generation and serving tools outside the Flutter process.

The bundled offline mode uses genuine precomputed document **and question**
vectors; only its preset questions work without inference. Arbitrary questions
use the optional server. See [the full setup](https://pub.dev/documentation/sql_engine/2.3.1/topics/Examples-topic.html).

## Record API reference

All operations below return futures. `embedding` is a `List<double>` and
`metadata` is an optional `Map<String, dynamic>`. Input record timestamps are
ignored; the store assigns its own timestamps.

| Operation | Returns | Behavior |
|---|---|---|
| `insert(id:, embedding:, metadata:)` | `void` | Fails on a duplicate ID |
| `insertAll(List<VectorRecord>)` | `int` | Atomic prepared batch; duplicate failure rolls back the batch |
| `upsert(id:, embedding:, metadata:)` | `void` | Creates or replaces embedding/metadata; preserves creation time |
| `upsertAll(List<VectorRecord>)` | `int` | Atomic prepared batch; returns affected records |
| `get(id)` | `VectorRecord?` | Returns null when absent; includes embedding and stored timestamps |
| `getAll(limit:, offset: 0)` | `List<VectorRecord>` | SQLite binary ID order; omitting limit fetches all |
| `exists(id)` | `bool` | Checks presence without decoding the embedding |
| `count()` | `int` | Counts records in this collection |
| `delete(id)` | `bool` | Whether a record was removed |
| `deleteAll(List<String>)` | `int` | Atomic removal; repeated IDs count once |
| `clear()` | `int` | Removes all records while retaining the collection |
| `search(embedding:, topK: 10, includeEmbedding: false)` | `List<VectorSearchResult>` | Exact ranked results, at most topK |

`getAll.limit` must be positive when provided; `offset` cannot be negative.
For large collections, page record retrieval instead of calling unbounded
`getAll`. Search itself uses a cursor rather than unbounded record loading.

A `VectorRecord` contains `id`, `embedding`, `metadata`, `createdAt` and
`updatedAt`. A `VectorSearchResult` contains `id`, `distance`, `metadata` and
optional `embedding`. Distances are not calibrated confidence probabilities.
Unrelated queries still return the nearest items; applications can define their
own relevance threshold appropriate for their model and dataset.

## Persistence and application transactions

Open the same native file path to recover existing collections after a restart:

```dart
final db = SqlEngineDatabase(dbPath: applicationDatabasePath, enableLog: false);
await db.open();
final notes = await db.vector.getCollection(
  'notes-minilm-v1',
  dimensions: 384,
  metric: VectorMetric.cosine,
);
```

Here `applicationDatabasePath` is a writable path chosen by the application;
`notes-minilm-v1` must have been created previously. `getCollection` throws for a
missing collection; use idempotent `createCollection` to initialize one instead.
The default native `:memory:` database does not survive close/reopen. The web
driver uses IndexedDB; use a distinct database name for independent applications.

Vector methods participate in existing application transactions:

```dart
await db.transaction(() async {
  await notes.upsert(
    id: 'note-1',
    embedding: revisedEmbedding,
    metadata: {'title': 'Revised note'},
  );
  // Other application writes can be awaited here; they commit or roll back
  // with this vector update.
});
```

`revisedEmbedding` must come from your collection's embedding model. Vector
batches create nested savepoints inside a surrounding transaction. Await calls
sequentially inside that callback. A rolled-back collection creation leaves no
cached-ready flag; creating/retrieving a collection later still works correctly.

## Validation and error handling

All vector exceptions extend `SqlEngineException` through `VectorException`.

| Exception | Typical cause | Recovery |
|---|---|---|
| `InvalidVectorException` | Empty/non-finite/overflowing embedding, invalid dimensions, zero cosine vector | Fix or regenerate the input |
| `VectorDimensionMismatchException` | Query/document length differs from collection dimensions | Use the same model and expected dimensionality |
| `VectorCollectionNotFoundException` | Missing/deleted collection, or an invalidated old handle | Retrieve or create the collection again |
| `VectorCollectionConfigurationException` | Existing dimensions/metric conflict with the requested configuration | Use matching configuration or a different collection |
| `VectorStorageException` | Invalid BLOB length/components, corrupt metadata, unsupported stored format/metric | Investigate stored data and restore/rebuild from a trusted source |
| `VectorException` | Invalid name, ID, topK, page limit or JSON metadata | Correct the input; error text describes the requirement |

SQLite constraint, busy and closed-connection errors retain the engine's
existing `SqlConstraintException`, `SqlBusyException` and
`SqlDatabaseClosedException` types. Duplicate inserts are constraint errors;
use upsert when replacement is intended. Catch a specific error when possible:

```dart
try {
  await notes.insert(id: 'note-1', embedding: documentEmbedding);
} on VectorDimensionMismatchException catch (error) {
  // Correct model/dimensions before retrying.
  print(error.message);
} on SqlConstraintException {
  // Decide whether replacement is appropriate; insertion has not succeeded.
}
```

Never repair a corrupt BLOB by guessing its dimensions or byte order. Version 1
is fixed little-endian Float32 and validates every candidate embedding during
search, including candidates that do not enter the final top-K. Metadata is
decoded as candidates are retained; errors do not include its payload.

## Upgrade from 2.2

Update to `sql_engine: ^2.3.1` and run `flutter pub get`. No application schema
version bump, model regeneration, native extension, API key or vector-specific
initialization is required. Existing databases continue to open normally.
Internal vector tables are only created after a vector operation is requested.

The release includes a database fixture produced by published 2.2.0; tests verify
its schema/migration history and an application upgrade while vector data is
present. Prepared batch errors no longer retain bound row values in their
exception causes/query events; callers should use the preserved exception type
and constraint kind rather than reading row payloads from an SQLite error.
