# SQL Engine documentation

SQL Engine 2.3.0 adds optional, persistent vector search to the existing SQLite
toolkit. Embedding generation remains an application responsibility.

## Developer guides

| Guide | Contents |
|---|---|
| [Database](https://pub.dev/documentation/sql_engine/2.3.1/topics/Database-topic.html) | Installation, database lifecycle, generated models, typed queries, batches, transactions, migrations, streaming and platform setup |
| [Vector search](https://pub.dev/documentation/sql_engine/2.3.1/topics/Vector%20search-topic.html) | Collections, record CRUD, exact nearest neighbours, metrics, validation, persistence, embedding integration, error handling and performance |
| [Full-text search](https://pub.dev/documentation/sql_engine/2.3.1/topics/Full-text%20search-topic.html) | FTS5 annotations, query modes, highlights, snippets, filtering and indexing behavior |
| [Flutter example](https://pub.dev/documentation/sql_engine/2.3.1/topics/Examples-topic.html) | Offline real-embedding demo and live host-local MiniLM inference |

The database, vector and FTS guides are also included as topics in the generated
[2.3.1 API reference](https://pub.dev/documentation/sql_engine/2.3.1/), so they can
be read without checking out the repository.

## Examples

- `dart run example/vector_search_example.dart`: a small executable with
  handcrafted vectors demonstrating storage and ranking, without dependencies
  on a model or server.
- `cd example && flutter run -d chrome`: Flutter UI with real MiniLM embeddings.
- `cd example && dart run tool/verify_real_embeddings.dart`: test bundled real
  embeddings against independent NumPy rankings after a file close/reopen.
- `cd example && dart run tool/verify_real_embeddings.dart --live=http://127.0.0.1:8766`:
  generate fresh vectors with the optional local server and verify retrieval.

## Evidence and release information

- [Changelog](https://pub.dev/packages/sql_engine/versions/2.3.1/changelog).
- [Benchmark methodology, results and memory limits](https://pub.dev/documentation/sql_engine/2.3.1/topics/Benchmarks-topic.html).
- [Vector implementation and platform verification](https://pub.dev/documentation/sql_engine/2.3.1/topics/Implementation-topic.html).
- [Real-embedding provenance, test results and screenshot](https://pub.dev/documentation/sql_engine/2.3.1/topics/Verification-topic.html).

## Build the API documentation locally

```sh
flutter pub get
dart doc --validate-links
```

Generated HTML is written to `doc/api/` and is not included in the package
archive. Serve that directory with a local HTTP server to browse it. Publishing
this package lets pub.dev generate its hosted API reference from the same source
and `dartdoc_options.yaml` topics.
