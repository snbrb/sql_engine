// Run in example/: dart run tool/verify_real_embeddings.dart [--live=http://127.0.0.1:8766]
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:sql_engine/sql_engine.dart';

import 'package:example/local_embedding_client.dart';
import 'package:example/semantic_search_data.dart';
import 'package:example/semantic_search_store.dart';

Future<void> main(List<String> args) async {
  final SemanticDataset data = SemanticDataset.fromJson(
    File('assets/minilm_embeddings.json').readAsStringSync(),
  );
  final Directory directory = Directory.systemTemp.createTempSync(
    'sql_real_embeddings_',
  );
  final SemanticSearchStore store = SemanticSearchStore(
    dbPath: '${directory.path}/notes.sqlite',
  );
  LocalEmbeddingClient? client;
  try {
    final List<List<double>> documentEmbeddings;
    final List<List<double>> queryEmbeddings;
    if (args.isEmpty) {
      documentEmbeddings =
          data.documents.map((SemanticText d) => d.embedding).toList();
      queryEmbeddings =
          data.queries.map((SemanticText q) => q.embedding).toList();
    } else {
      final String url = args.single;
      if (!url.startsWith('--live=')) {
        throw ArgumentError('Use --live=http://127.0.0.1:8766');
      }
      client = LocalEmbeddingClient(
        baseUrl: Uri.parse(url.substring('--live='.length)),
      );
      documentEmbeddings = await client.embed(
        data.documents.map((SemanticText d) => d.text).toList(),
      );
      queryEmbeddings = await client.embed(
        data.queries.map((SemanticText q) => q.text).toList(),
      );
    }
    await store.open();
    await store.index(data.documents, embeddings: documentEmbeddings);
    // Force a disk round trip before validating retrieval.
    await store.close();
    await store.open();
    int correct = 0;
    final List<Map<String, Object?>> results = <Map<String, Object?>>[];
    for (int i = 0; i < data.queries.length; i++) {
      final SemanticText query = data.queries[i];
      final List<VectorSearchResult> hits = await store.search(
        queryEmbeddings[i],
        topK: data.documents.length,
      );
      if (hits.first.id == query.expectedId) {
        correct++;
      }
      for (int rank = 0; rank < hits.length; rank++) {
        final Map<String, dynamic> reference = query.referenceResults[rank];
        if (hits[rank].id != reference['id'] ||
            (hits[rank].distance - (reference['distance'] as num)).abs() >
                0.00001) {
          throw StateError(
            'NumPy reference mismatch for ${query.id} at rank $rank.',
          );
        }
      }
      results.add(<String, Object?>{
        'query': query.text,
        'expectedId': query.expectedId,
        'actualId': hits.first.id,
        'distance': hits.first.distance,
        'top3': hits.take(3).map((VectorSearchResult h) => h.id).toList(),
      });
      print(
        '${query.id}: ${hits.first.id} (distance ${hits.first.distance.toStringAsFixed(6)})',
      );
    }
    Map<String, Object?>? novelQuery;
    if (client != null) {
      const String question =
          'What should I recommend for dinner to a guest who avoids animal meat?';
      final List<double> vector =
          (await client.embed(<String>[question])).single;
      final VectorSearchResult hit = (await store.search(vector)).first;
      if (hit.id != 'vegetarian') {
        throw StateError('Unexpected result for the new live question.');
      }
      novelQuery = <String, Object?>{
        'query': question,
        'expectedId': 'vegetarian',
        'actualId': hit.id,
        'distance': hit.distance,
      };
    }
    final Map<String, Object?> report = <String, Object?>{
      'mode':
          client == null
              ? 'bundled-real-embeddings'
              : 'fresh-local-onnx-inference',
      'model': miniLmModel,
      'revision': miniLmRevision,
      'dimensions': miniLmDimensions,
      'documents': data.documents.length,
      'queries': data.queries.length,
      'top1Correct': correct,
      'allRanksMatchNumpy': true,
      'persistedAndReopened': true,
      'platform': Platform.operatingSystem,
      'dart': Platform.version,
      'results': results,
      if (novelQuery != null) 'novelLiveQuery': novelQuery,
    };
    print(const JsonEncoder.withIndent('  ').convert(report));
    if (correct != data.queries.length) {
      throw StateError('Not all labeled queries retrieved the intended note.');
    }
  } finally {
    client?.close();
    await store.close();
    directory.deleteSync(recursive: true);
  }
}
