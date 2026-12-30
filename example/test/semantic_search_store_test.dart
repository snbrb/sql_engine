import 'dart:io';
import 'dart:math' as math;

import 'package:example/semantic_search_data.dart';
import 'package:example/semantic_search_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

void main() {
  final SemanticDataset data = SemanticDataset.fromJson(
    File('assets/minilm_embeddings.json').readAsStringSync(),
  );

  test('fixture contains finite normalized real MiniLM embeddings', () {
    expect(data.documents, hasLength(9));
    expect(data.queries, hasLength(8));
    for (final SemanticText item in <SemanticText>[
      ...data.documents,
      ...data.queries,
    ]) {
      expect(item.embedding, hasLength(384));
      expect(item.embedding.every((double n) => n.isFinite), isTrue);
      expect(
        math.sqrt(
          item.embedding.fold<double>(0, (double sum, double n) => sum + n * n),
        ),
        closeTo(1, 1e-6),
      );
      if (item.expectedId != null) {
        expect(item.referenceResults, hasLength(data.documents.length));
      }
    }
  });

  for (final SemanticText query in data.queries) {
    test(
      'real embedding retrieves ${query.expectedId} and matches independent NumPy ranking',
      () async {
        final SemanticSearchStore store = SemanticSearchStore();
        try {
          await store.open();
          await store.index(data.documents);
          final List<VectorSearchResult> hits = await store.search(
            query.embedding,
            topK: data.documents.length,
          );
          expect(hits.first.id, query.expectedId);
          for (int i = 0; i < hits.length; i++) {
            expect(hits[i].id, query.referenceResults[i]['id']);
            expect(
              hits[i].distance,
              closeTo(
                (query.referenceResults[i]['distance'] as num).toDouble(),
                1e-12,
              ),
            );
            expect(hits[i].embedding, isNull);
          }
          expect(hits.first.metadata?['model'], miniLmModel);
        } finally {
          await store.close();
        }
      },
    );
  }

  test('actual embeddings and metadata survive file close/reopen', () async {
    final Directory directory = Directory.systemTemp.createTempSync(
      'real_embeddings_',
    );
    final SemanticSearchStore store = SemanticSearchStore(
      dbPath: '${directory.path}/notes.sqlite',
    );
    try {
      await store.open();
      expect(await store.index(data.documents), 9);
      await store.close();
      await store.open();
      final VectorCollection collection = await store.database.vector
          .getCollection('minilm_documents');
      expect(await collection.count(), 9);
      expect(
        (await collection.get('jacket'))!.metadata?['title'],
        'An insulated winter jacket',
      );
      final List<Map<String, dynamic>> sizes = await store.database.queryRaw(
        'SELECT length(embedding) AS bytes FROM _sql_engine_vector_v1_records',
      );
      expect(
        sizes.every((Map<String, dynamic> row) => row['bytes'] == 384 * 4),
        isTrue,
      );
      for (final SemanticText query in data.queries) {
        expect(
          (await store.search(query.embedding)).first.id,
          query.expectedId,
        );
      }
      expect(await store.index(data.documents), 9);
      expect(
        await collection.count(),
        9,
        reason: 'Reindex uses upsert, not duplicate insert.',
      );
    } finally {
      await store.close();
      directory.deleteSync(recursive: true);
    }
  });

  test(
    'bad dataset identity and incomplete embedding batches are rejected',
    () async {
      final Map<String, dynamic> original =
          jsonDecode(File('assets/minilm_embeddings.json').readAsStringSync())
              as Map<String, dynamic>;
      original['revision'] = 'different-model';
      expect(
        () => SemanticDataset.fromJson(jsonEncode(original)),
        throwsFormatException,
      );
      final SemanticSearchStore store = SemanticSearchStore();
      try {
        await store.open();
        await expectLater(
          store.index(data.documents, embeddings: <List<double>>[]),
          throwsArgumentError,
        );
        expect(
          await (await store.database.vector.getCollection(
            'minilm_documents',
          )).count(),
          0,
        );
      } finally {
        await store.close();
      }
    },
  );
}
