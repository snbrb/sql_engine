# sql_engine

Save and search data with SQLite in Dart and Flutter.

Use it to store app data, find rows, search text, or find similar AI embeddings.
You do not need a separate database server.

## 1. Install

Add this to your `pubspec.yaml`:

```yaml
dependencies:
  sql_engine: ^2.3.1
```

Then run:

```sh
flutter pub get
```

## 2. Save and read a note

Create `example.dart` in your project and paste this:

```dart
import 'package:sql_engine/sql_engine.dart';

Future<void> main() async {
  final db = SqlEngineDatabase(enableLog: false);
  await db.open();

  await db.executeScript(
    'CREATE TABLE notes (id INTEGER PRIMARY KEY, title TEXT)',
  );

  await db.insertRow('notes', {'title': 'Buy milk'});

  final notes = await db.query('notes');
  print(notes.first['title']); // Buy milk

  await db.close();
}
```

Run it:

```sh
dart run example.dart
```

This example uses a temporary database on native platforms. To keep data between
runs, give `dbPath` a writable file path in your app. When using a saved file,
create tables once or use `CREATE TABLE IF NOT EXISTS`.

## 3. Update, find, and delete

Try these lines inside the example above, **before `db.close()`**:

```dart
// Change the note.
await db.updateWhere('notes', {'title': 'Buy eggs'}, Where.eq('id', 1));

// Find it by its title.
final matches = await db.query('notes', where: Where.eq('title', 'Buy eggs'));
print(matches.first['title']); // Buy eggs

// Remove it.
await db.deleteWhere('notes', Where.eq('id', 1));
```

You can use these methods without code generation.

## 4. Find similar AI embeddings

An **embedding** is a list of numbers from an AI model. Similar text usually
has similar embeddings.

SQL Engine saves these numbers and finds the closest matches. Your app supplies
the embeddings; SQL Engine does not generate them.

Here is a complete example. The small numbers are made up to show how the API
works. The next section shows a demo with real embeddings.

```dart
import 'package:sql_engine/sql_engine.dart';

Future<void> main() async {
  final db = SqlEngineDatabase(enableLog: false);
  await db.open();

  final documents = await db.vector.createCollection(
    name: 'documents',
    dimensions: 2, // Each embedding has two numbers in this example.
  );

  await documents.insert(
    id: 'flutter',
    embedding: [1.0, 0.0],
    metadata: {'text': 'Build a Flutter app'},
  );

  await documents.insert(
    id: 'cooking',
    embedding: [0.0, 1.0],
    metadata: {'text': 'Bake some bread'},
  );

  final hits = await documents.search(
    embedding: [1.0, 0.1],
    topK: 1, // Return the closest match.
  );

  print(hits.first.metadata?['text']); // Build a Flutter app

  await db.close();
}
```

Use the **same embedding model** for your documents and questions. Set
`dimensions` to the number of values that model returns.

Results come back with the closest match first. A smaller `distance` means a
closer match. Use `upsert` instead of `insert` when you want to replace a record
with the same ID.

## 5. Try the Flutter demo with real embeddings

Download and extract the [package source](https://pub.dev/api/archives/sql_engine-2.3.1.tar.gz).
Open a terminal in that folder, then run:

```sh
cd example
flutter pub get
flutter run -d chrome
```

Open **Vector search with real embeddings**.

Choose a sample question to search the saved notes. This mode uses real,
precomputed embeddings and works without an API key or model server.

To type your own questions, follow the [local embedding server setup](https://pub.dev/documentation/sql_engine/2.3.1/topics/Examples-topic.html).
The server makes the embedding; Flutter searches the data in SQLite.

## More examples

- [Database guide](https://pub.dev/documentation/sql_engine/2.3.1/topics/Database-topic.html): saving data, generated models, transactions, and migrations.
- [Vector search guide](https://pub.dev/documentation/sql_engine/2.3.1/topics/Vector%20search-topic.html): batches, distance types, errors, and performance.
- [Text search guide](https://pub.dev/documentation/sql_engine/2.3.1/topics/Full-text%20search-topic.html): find words and phrases with SQLite FTS5.
- [API reference](https://pub.dev/documentation/sql_engine/2.3.1/): all public classes and methods.
- [Changelog](https://pub.dev/packages/sql_engine/versions/2.3.1/changelog): what changed in each release.

## A few things to know

- Web apps need a matching `sqlite3.wasm` file. The example app includes one.
- Large vector searches can slow down your app. For big collections, consider
  running search in a background isolate on native platforms.
- Vector search cannot filter by metadata yet. See the vector guide for limits.
- Vector storage and search were tested on macOS ARM64 and Chrome. See the
  guides for platform details and setup.

SQL Engine is [MIT licensed](https://opensource.org/license/mit/).
[Report an issue](https://github.com/snbrb/sql_engine/issues).
