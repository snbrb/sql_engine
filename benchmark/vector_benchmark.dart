// Run: dart run benchmark/vector_benchmark.dart [--large]
// Each case uses a temporary on-disk database, DELETE journal, synchronous=FULL,
// seeded Float32 inputs, cosine distance and one calling isolate. No native
// vector extension is used. Results are JSON lines for reproducibility.
// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:math';

import 'package:sql_engine/sql_engine.dart';

Future<double> milliseconds(Future<void> Function() action) async {
  final Stopwatch watch = Stopwatch()..start();
  await action();
  return watch.elapsedMicroseconds / 1000;
}

Future<void> main(List<String> args) async {
  print(
    jsonEncode(<String, Object?>{
      'platform': Platform.operatingSystem,
      'os': Platform.operatingSystemVersion,
      'dart': Platform.version,
      'processors': Platform.numberOfProcessors,
      'metric': 'cosine',
      'seed': 42,
      'journal': 'delete',
      'synchronous': 'FULL',
      'searchRepetitions': 5,
      'memory':
          'ProcessInfo.maxRss is process-lifetime high water, not per-case allocation',
    }),
  );
  final List<(int, int)> cases = <(int, int)>[
    (100, 384),
    (1000, 384),
    (1000, 768),
    (1000, 1536),
    if (args.contains('--large')) ...<(int, int)>[(10000, 384), (10000, 1536)],
  ];
  for (final (int count, int dimensions) in cases) {
    final Directory directory = Directory.systemTemp.createTempSync(
      'sql_vector_bench_',
    );
    final String path = '${directory.path}/vectors.sqlite';
    final SqlEngineDatabase db = SqlEngineDatabase(
      dbPath: path,
      enableLog: false,
      pragmas: <String, Object>{'synchronous': 'FULL'},
    );
    try {
      await db.open();
      final VectorCollection collection = await db.vector.createCollection(
        name: 'bench',
        dimensions: dimensions,
      );
      final Random random = Random(42);
      final List<VectorRecord> records = List<VectorRecord>.generate(
        count,
        (int i) => VectorRecord(
          id: i.toString().padLeft(6, '0'),
          embedding: List<double>.generate(
            dimensions,
            (_) => random.nextDouble() * 2 - 1,
          ),
          metadata: <String, dynamic>{
            'category': i.isEven ? 'even' : 'odd',
            'ordinal': i,
          },
        ),
      );
      final List<double> query = records.first.embedding;
      final double singleMs = await milliseconds(() async {
        for (final VectorRecord record in records) {
          await collection.insert(
            id: record.id,
            embedding: record.embedding,
            metadata: record.metadata,
          );
        }
      });
      await collection.clear();
      final double batchMs = await milliseconds(() async {
        await collection.insertAll(records);
      });
      // Warm up JIT/cursor path. No candidate truncation in measured searches.
      await collection.search(embedding: query);
      final Map<String, Object?> result = <String, Object?>{
        'records': count,
        'dimensions': dimensions,
        'sqlite':
            (await db.queryRaw('SELECT sqlite_version() AS v')).single['v'],
        'individualInsertTotalMs': singleMs,
        'batchInsertTotalMs': batchMs,
      };
      for (final int k in <int>[5, 10]) {
        final List<double> timings = <double>[];
        for (int i = 0; i < 5; i++) {
          timings.add(
            await milliseconds(() async {
              final List<VectorSearchResult> hits = await collection.search(
                embedding: query,
                topK: k,
              );
              if (hits.length != k || hits.first.id != records.first.id) {
                throw StateError('Incorrect benchmark search');
              }
            }),
          );
        }
        timings.sort();
        result['top${k}MedianMs'] = timings[2];
      }
      result['recordCount'] = await collection.count();
      await db.close();
      result['databaseBytes'] = File(path).lengthSync();
      result['rssBytes'] = ProcessInfo.currentRss;
      result['processLifetimePeakRssBytes'] = ProcessInfo.maxRss;
      print(jsonEncode(result));
    } finally {
      await db.close();
      directory.deleteSync(recursive: true);
    }
  }
}
