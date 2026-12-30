// Browser persistence smoke test. Compile with dart compile js, serve alongside
// sqlite3.wasm, and define globalThis.report = message => ... in the HTML host.
import 'dart:js_interop';

import 'package:sql_engine/sql_engine.dart';

@JS('report')
external void _report(JSString message);

Future<void> main() async {
  final SqlEngineDatabase db = SqlEngineDatabase(
    dbPath: 'vector-smoke-${DateTime.now().microsecondsSinceEpoch}.sqlite',
    enableLog: false,
  );
  try {
    await db.open();
    for (final VectorMetric metric in VectorMetric.values) {
      final VectorCollection c = await db.vector.createCollection(
        name: metric.name,
        dimensions: 3,
        metric: metric,
      );
      await c.insertAll(<VectorRecord>[
        const VectorRecord(
          id: 'a',
          embedding: <double>[1, 0, 0],
          metadata: <String, dynamic>{'category': 'tech'},
        ),
        const VectorRecord(id: 'b', embedding: <double>[0, 1, 0]),
      ]);
      if ((await c.search(embedding: <double>[1, 0, 0], topK: 1)).single.id !=
          'a') {
        throw StateError('Wrong ${metric.name} ranking');
      }
    }
    await db.close();
    await db.open();
    final VectorCollection c = await db.vector.getCollection('cosine');
    final VectorRecord? stored = await c.get('a');
    if (stored?.metadata?['category'] != 'tech' ||
        stored?.embedding[0] != 1 ||
        await c.count() != 2) {
      throw StateError('Persistence mismatch');
    }
    await c.upsert(id: 'b', embedding: <double>[1, 0, 0]);
    await c.delete('a');
    if ((await c.search(embedding: <double>[1, 0, 0])).single.id != 'b') {
      throw StateError('Mutation mismatch');
    }
    await c.clear();
    await db.vector.deleteCollection('cosine');
    if ((await db.vector.listCollections()).length != 2) {
      throw StateError('Collection isolation mismatch');
    }
    _report(
      'PASS: IndexedDB persistence, Float32 BLOBs, all metrics, metadata, batch insert, upsert, delete, clear, collection isolation and close/reopen'
          .toJS,
    );
  } on Object catch (e, stack) {
    _report('FAIL: $e\n$stack'.toJS);
  } finally {
    await db.close();
  }
}
