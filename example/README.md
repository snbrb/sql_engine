# SQL Engine examples

The Flutter app includes CRUD, transactions, FTS5 and a semantic-search example
using real model-generated embeddings.

## Run the Flutter app

```sh
cd example
flutter pub get
flutter run -d chrome
# Or choose a configured native device with flutter run.
```

On the home screen, open **Vector search with real embeddings**.

The default mode works immediately without a model download, server, API key or
network connection. Choose one of eight questions; the app searches nine notes
using genuine 384-dimensional embeddings from
[`sentence-transformers/all-MiniLM-L6-v2`](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2).
The nearest three notes are displayed with cosine distances. This is retrieval,
not an LLM-generated answer or a confidence score.

The bundled vectors include the document embeddings **and preset question
embeddings**. Offline mode does not generate vectors for arbitrary new text.
Enable **Generate embeddings locally** for that workflow, as described below.
The Flutter page indexes notes in SQLite and runs exact search locally in both
modes. The native demo requests an in-memory database; on web it uses a dedicated
IndexedDB-backed `sql_engine_semantic_demo.sqlite` database, separate from the
other example pages. The verification tools also exercise on-disk persistence.
Use `SemanticSearchStore(dbPath: yourApplicationDatabasePath)` to persist notes
on native platforms.

### Web SQLite asset

Web uses SQL Engine's existing `sqlite3.wasm` + IndexedDB driver. The included
asset has been updated to the official sqlite3 3.5.2 release, matching
`example/pubspec.lock`, and verified against its published SHA-256 digest.
Its source and license are recorded in `web/sqlite3.wasm.README.md`.
If you upgrade the resolved sqlite3 dependency, update the asset to match:

```sh
# For sqlite3 3.5.2, currently resolved by example/pubspec.lock:
curl --fail --location \
  https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.5.2/sqlite3.wasm \
  --output web/sqlite3.wasm
```

Official assets are available in the
[sqlite3 releases](https://github.com/simolus3/sqlite3.dart/releases). No vector
extension is needed. Do not mix a WASM asset from sql.js or a different binding.

## Type a new question with real local inference

The optional embedding server is example tooling, separate from SQL Engine.
It runs MiniLM ONNX on your computer's CPU. The Flutter app sends the question
to that server, receives a vector and searches its own SQLite collection. No
cloud inference service is called. This is **host-local inference**, not a model
running in the Flutter process or on the phone itself.

From the repository root (Python 3.13 was tested):

```sh
python3 -m venv /tmp/sql-engine-embeddings
/tmp/sql-engine-embeddings/bin/python -m pip install \
  -r tool/real_embeddings/requirements.txt

# One-time model/tokenizer download (~87 MiB) from Hugging Face.
# Also regenerates the bundled fixture and independent NumPy reference rankings.
/tmp/sql-engine-embeddings/bin/python tool/real_embeddings/generate.py --download

# Subsequent runs use cached files only and work without internet.
/tmp/sql-engine-embeddings/bin/python tool/real_embeddings/serve.py
```

In the Flutter page, enable **Generate embeddings locally** and leave the server
URL as `http://127.0.0.1:8766` when the app and server share the same computer.
Type a question such as “Which garment would protect me from icy wind?” and
press **Search notes**. The server uses the same pinned model revision as the
bundled document embeddings; the Dart client rejects a mismatched model,
revision, dimension or incomplete batch.

The server binds to loopback by default. For Android emulators the host address
is commonly `10.0.2.2`. A physical device needs a reachable host address and
appropriate development network permissions; `127.0.0.1` on a phone means the
phone itself. Serving on a LAN requires an explicit `--host` setting. This small
HTTP server is for local development; it is not an authenticated production
service. macOS client network entitlements are included for the optional live
mode. Platform transport-security settings still apply on mobile. Native-device
live networking has not been verified here.

MiniLM inputs are truncated to 256 tokens. Both documents and questions use
attention-mask-weighted mean pooling followed by L2 normalization. Model files
are cached under `~/.cache/sql_engine/minilm`; pass `--cache` to change the path.
No weights are included in this repository or downloaded by the Flutter app.
The requirements are Python tooling dependencies; `http` is added only to the
example app, not to the SQL Engine package.

## Verify real embeddings

From `example/`:

```sh
# Uses bundled, model-generated vectors. No network or Python required.
dart run tool/verify_real_embeddings.dart

# While the Python server is running: generate NEW document/query embeddings,
# persist them in a temporary SQLite file, close/reopen and compare every rank
# and distance against the independent NumPy reference.
dart run tool/verify_real_embeddings.dart --live=http://127.0.0.1:8766

flutter test
```

The live verification additionally submits a new question that has no bundled
query embedding. Both tools delete their temporary database after verification.
Normal tests use the bundled vectors and mock HTTP only for client error cases;
the actual inference path is checked by the separate live command above.

[Recorded model provenance and test results](https://pub.dev/documentation/sql_engine/2.3.0/topics/Verification-topic.html)
include the pinned revision, file checksums and retrieval results. The original
handcrafted-vector CLI example remains available at
`dart run example/vector_search_example.dart` from the repository root.
