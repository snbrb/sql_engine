// Run from the package root: dart run example/vector_search_example.dart
// ignore_for_file: avoid_print

import 'package:sql_engine/sql_engine.dart';

Future<void> main() async {
  final SqlEngineDatabase db = SqlEngineDatabase(
    dbPath: ':memory:', // Use 'knowledge.sqlite' to keep data between runs.
    enableLog: false,
  );
  await db.open();
  try {
    final VectorCollection documents = await db.vector.createCollection(
      name: 'knowledge',
      dimensions: 3,
    );
    // Handcrafted illustrative embeddings with axes for Flutter, cooking and
    // travel. Real embeddings come from a model/provider of your choice.
    await documents.upsertAll(<VectorRecord>[
      const VectorRecord(
        id: 'flutter',
        embedding: <double>[1, 0.05, 0],
        metadata: <String, dynamic>{'title': 'Building Flutter interfaces'},
      ),
      const VectorRecord(
        id: 'dart',
        embedding: <double>[0.9, 0.1, 0.1],
        metadata: <String, dynamic>{'title': 'Dart programming fundamentals'},
      ),
      const VectorRecord(
        id: 'cooking',
        embedding: <double>[0, 1, 0],
        metadata: <String, dynamic>{'title': 'Baking bread at home'},
      ),
      const VectorRecord(
        id: 'travel',
        embedding: <double>[0, 0, 1],
        metadata: <String, dynamic>{'title': 'Planning a mountain holiday'},
      ),
    ]);
    // Illustrative embedding for "How do I build a Flutter app?".
    // Replace both document and query vectors with outputs of the SAME model.
    final List<VectorSearchResult> hits = await documents.search(
      embedding: <double>[1, 0, 0],
      topK: 2,
    );
    for (final VectorSearchResult hit in hits) {
      print(
        '${hit.metadata?['title']} (${hit.id}): ${hit.distance.toStringAsFixed(4)}',
      );
    }
  } finally {
    await db.close();
  }
}
