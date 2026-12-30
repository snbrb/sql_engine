import 'package:sql_engine/sql_engine.dart';

import 'semantic_search_data.dart';

/// Local SQLite storage used identically for bundled and freshly generated vectors.
class SemanticSearchStore {
  final SqlEngineDatabase database;
  VectorCollection? _documents;

  SemanticSearchStore({String dbPath = ':memory:'})
    : database = SqlEngineDatabase(dbPath: dbPath, enableLog: false);

  Future<void> open() async {
    await database.open();
    _documents = await database.vector.createCollection(
      name: 'minilm_documents',
      dimensions: miniLmDimensions,
    );
  }

  VectorCollection get _collection =>
      _documents ?? (throw StateError('Open the semantic store first.'));

  Future<int> index(
    List<SemanticText> documents, {
    List<List<double>>? embeddings,
  }) async {
    if (embeddings != null && embeddings.length != documents.length) {
      throw ArgumentError('Each document needs one embedding.');
    }
    return _collection.upsertAll(<VectorRecord>[
      for (int i = 0; i < documents.length; i++)
        VectorRecord(
          id: documents[i].id,
          embedding: embeddings?[i] ?? documents[i].embedding,
          metadata: <String, dynamic>{
            'title': documents[i].title,
            'text': documents[i].text,
            'category': documents[i].category,
            'model': miniLmModel,
            'revision': miniLmRevision,
          },
        ),
    ]);
  }

  Future<List<VectorSearchResult>> search(
    List<double> embedding, {
    int topK = 3,
  }) => _collection.search(embedding: embedding, topK: topK);

  Future<void> close() async {
    _documents = null;
    await database.close();
  }
}
