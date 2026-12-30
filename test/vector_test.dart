import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

const String recordsTable = '_sql_engine_vector_v1_records';
const String collectionsTable = '_sql_engine_vector_v1_collections';

VectorRecord record(
  String id, [
  List<double> embedding = const <double>[1, 0],
]) => VectorRecord(id: id, embedding: embedding);

class PublishedLegacyTable extends SqlEngineTable {
  const PublishedLegacyTable() : super(tableName: 'legacy_documents');

  @override
  Map<int, String> get createTableHistory => <int, String>{
    1: 'CREATE TABLE legacy_documents (id INTEGER PRIMARY KEY, title TEXT NOT NULL)',
    2: 'CREATE TABLE legacy_documents (id INTEGER PRIMARY KEY, title TEXT NOT NULL, extra TEXT)',
  };
}

void main() {
  late SqlEngineDatabase db;
  late VectorCollection collection;

  setUp(() async {
    db = SqlEngineDatabase(enableLog: false);
    await db.open();
    collection = await db.vector.createCollection(name: 'docs', dimensions: 2);
  });
  tearDown(() async => db.close());

  test(
    'matching creation is idempotent, list is sorted, configuration checked',
    () async {
      await db.vector.createCollection(
        name: 'aaa',
        dimensions: 7,
        metric: VectorMetric.euclidean,
      );
      expect(
        (await db.vector.listCollections()).map((VectorCollection c) => c.name),
        <String>['aaa', 'docs'],
      );
      expect(
        (await db.vector.createCollection(name: 'docs', dimensions: 2)).metric,
        VectorMetric.cosine,
      );
      expect(
        (await db.vector.getCollection(
          'docs',
          dimensions: 2,
          metric: VectorMetric.cosine,
        )).dimensions,
        2,
      );
      expect(collection.createdAt.isUtc, isTrue);
      await expectLater(
        db.vector.createCollection(name: 'docs', dimensions: 3),
        throwsA(isA<VectorCollectionConfigurationException>()),
      );
      await expectLater(
        db.vector.createCollection(
          name: 'docs',
          dimensions: 2,
          metric: VectorMetric.dotProduct,
        ),
        throwsA(isA<VectorCollectionConfigurationException>()),
      );
      await expectLater(
        db.vector.getCollection('docs', dimensions: 9),
        throwsA(isA<VectorCollectionConfigurationException>()),
      );
      await expectLater(
        db.vector.getCollection('missing'),
        throwsA(isA<VectorCollectionNotFoundException>()),
      );
      for (final String name in <String>['', '  ', 'x\u0000y', 'x' * 256]) {
        await expectLater(
          db.vector.createCollection(name: name, dimensions: 2),
          throwsA(isA<VectorException>()),
        );
      }
      for (final int dimensions in <int>[0, -1]) {
        await expectLater(
          db.vector.createCollection(name: 'invalid', dimensions: dimensions),
          throwsA(isA<InvalidVectorException>()),
        );
      }
    },
  );

  test(
    'insert/get/upsert, metadata, timestamps and Float32 precision',
    () async {
      final Map<String, dynamic> metadata = <String, dynamic>{
        'title': 'private',
        'nested': <String, dynamic>{
          'x': <Object?>[null, true, 3, 0.1],
        },
        'category': 'tech',
      };
      await collection.insert(
        id: "doc'1",
        embedding: <double>[0.1, -0.2],
        metadata: metadata,
      );
      final VectorRecord fetched = (await collection.get("doc'1"))!;
      expect(fetched.embedding.first, closeTo(0.1, 1e-8));
      expect(fetched.metadata, metadata);
      expect(fetched.createdAt, fetched.updatedAt);
      expect(fetched.createdAt!.isUtc, isTrue);
      expect(await collection.exists("doc'1"), isTrue);
      expect(await collection.exists('missing'), isFalse);
      expect(await collection.get('missing'), isNull);
      await expectLater(
        collection.insert(id: "doc'1", embedding: <double>[1, 0]),
        throwsA(isA<SqlConstraintException>()),
      );
      await collection.upsert(id: "doc'1", embedding: <double>[0, 1]);
      final VectorRecord updated = (await collection.get("doc'1"))!;
      expect(updated.createdAt, fetched.createdAt);
      expect(updated.updatedAt!.isBefore(fetched.updatedAt!), isFalse);
      expect(updated.metadata, isNull);
      expect(updated.embedding, <double>[0, 1]);
      await collection.upsert(id: 'new', embedding: <double>[1, 0]);
      expect(await collection.count(), 2);
      expect(await collection.getAll(limit: 1, offset: 1), hasLength(1));
      await expectLater(
        collection.getAll(limit: 0),
        throwsA(isA<VectorException>()),
      );
      await expectLater(
        collection.getAll(offset: -1),
        throwsA(isA<VectorException>()),
      );
    },
  );

  test(
    'atomic insert/upsert batches, duplicates, delete, clear and isolation',
    () async {
      expect(
        await collection.insertAll(<VectorRecord>[record('b'), record('a')]),
        2,
      );
      expect(
        (await collection.getAll()).map((VectorRecord r) => r.id),
        <String>['a', 'b'],
      );
      await expectLater(
        collection.insertAll(<VectorRecord>[record('c'), record('a')]),
        throwsA(isA<SqlConstraintException>()),
      );
      expect(await collection.exists('c'), isFalse);
      expect(
        await collection.upsertAll(<VectorRecord>[
          record('a', <double>[0, 1]),
          record('c'),
        ]),
        2,
      );
      expect((await collection.get('a'))!.embedding, <double>[0, 1]);
      final VectorCollection other = await db.vector.createCollection(
        name: 'other',
        dimensions: 3,
      );
      await other.insert(id: 'a', embedding: <double>[1, 0, 0]);
      expect(await collection.deleteAll(<String>['a', 'a', 'b', 'missing']), 2);
      expect(await collection.delete('c'), isTrue);
      expect(await collection.delete('c'), isFalse);
      expect(await other.count(), 1);
      expect(await other.clear(), 1);
      expect((await db.vector.getCollection('other')).dimensions, 3);
      expect(await collection.insertAll(<VectorRecord>[]), 0);
      expect(await collection.upsertAll(<VectorRecord>[]), 0);
      expect(await collection.deleteAll(<String>[]), 0);
    },
  );

  test('large ID deletion does not exceed bind limits', () async {
    final List<VectorRecord> records = List<VectorRecord>.generate(
      1001,
      (int i) => record('$i'),
    );
    await collection.insertAll(records);
    expect(
      await collection.deleteAll(
        records.map((VectorRecord r) => r.id).toList(),
      ),
      1001,
    );
  });

  test(
    'failed input batch writes nothing, invalid metadata and IDs rejected',
    () async {
      await expectLater(
        collection.insertAll(<VectorRecord>[
          record('good'),
          record('bad', <double>[0, 0]),
        ]),
        throwsA(isA<InvalidVectorException>()),
      );
      expect(await collection.count(), 0);
      for (final String id in <String>['', ' ', 'x\u0000y', 'x' * 1025]) {
        await expectLater(
          collection.insert(id: id, embedding: <double>[1, 0]),
          throwsA(isA<VectorException>()),
        );
        await expectLater(collection.get(id), throwsA(isA<VectorException>()));
        await expectLater(
          collection.delete(id),
          throwsA(isA<VectorException>()),
        );
      }
      final Map<String, dynamic> cyclic = <String, dynamic>{};
      cyclic['self'] = cyclic;
      for (final Map<String, dynamic> value in <Map<String, dynamic>>[
        <String, dynamic>{'x': double.nan},
        <String, dynamic>{'x': Object()},
        <String, dynamic>{
          'x': <int, int>{1: 2},
        },
        cyclic,
      ]) {
        await expectLater(
          collection.insert(
            id: 'bad',
            embedding: <double>[1, 0],
            metadata: value,
          ),
          throwsA(isA<VectorException>()),
        );
      }
    },
  );

  test(
    'collection deletion invalidates handles, including same-name replacement',
    () async {
      await collection.insert(id: 'x', embedding: <double>[1, 0]);
      expect(await db.vector.deleteCollection('docs'), isTrue);
      expect(await db.vector.deleteCollection('docs'), isFalse);
      await db.vector.createCollection(name: 'docs', dimensions: 2);
      await expectLater(
        collection.count(),
        throwsA(isA<VectorCollectionNotFoundException>()),
      );
      expect(await db.queryRaw('SELECT * FROM $recordsTable'), isEmpty);
    },
  );

  test(
    'rolled-back creation and fresh in-memory reopen invalidate handles',
    () async {
      VectorCollection? rolled;
      await expectLater(
        db.transaction<void>(() async {
          rolled = await db.vector.createCollection(
            name: 'transient',
            dimensions: 2,
          );
          throw StateError('rollback');
        }),
        throwsA(isA<SqlEngineException>()),
      );
      await db.vector.createCollection(name: 'transient', dimensions: 2);
      await expectLater(
        rolled!.count(),
        throwsA(isA<VectorCollectionNotFoundException>()),
      );
      final VectorCollection stale = collection;
      await db.close();
      await db.open();
      await db.vector.createCollection(name: 'docs', dimensions: 2);
      await expectLater(
        stale.count(),
        throwsA(isA<VectorCollectionNotFoundException>()),
      );
    },
  );

  test(
    'nested rollback undoes records and lazy DDL without cached schema state',
    () async {
      await expectLater(
        db.transaction<void>(() async {
          await collection.insert(id: 'rolled', embedding: <double>[1, 0]);
          throw StateError('rollback');
        }),
        throwsA(isA<SqlEngineException>()),
      );
      expect(await collection.count(), 0);
      await db.transaction<void>(() async {
        await collection.insert(id: 'outer', embedding: <double>[1, 0]);
        await expectLater(
          collection.insertAll(<VectorRecord>[record('new'), record('outer')]),
          throwsA(isA<SqlConstraintException>()),
        );
        expect(await collection.exists('new'), isFalse);
      });
      expect(await collection.count(), 1);
      final SqlEngineDatabase fresh = SqlEngineDatabase(enableLog: false);
      await fresh.open();
      try {
        await expectLater(
          fresh.transaction<void>(() async {
            await fresh.vector.createCollection(name: 'rolled', dimensions: 2);
            throw StateError('rollback');
          }),
          throwsA(isA<SqlEngineException>()),
        );
        expect(
          await fresh.queryRaw(
            "SELECT name FROM sqlite_master WHERE name LIKE '_sql_engine_vector_%'",
          ),
          isEmpty,
        );
        expect(await fresh.vector.listCollections(), isEmpty);
      } finally {
        await fresh.close();
      }
    },
  );

  test('upsert batch failure rolls back earlier updates', () async {
    await collection.insert(id: 'a', embedding: <double>[1, 0]);
    await db.executeScript(
      "CREATE TRIGGER fail_vector_insert BEFORE INSERT ON $recordsTable WHEN NEW.id = 'fail' BEGIN SELECT RAISE(ABORT, 'forced'); END;",
    );
    await expectLater(
      collection.upsertAll(<VectorRecord>[
        record('a', <double>[0, 1]),
        record('fail'),
      ]),
      throwsA(isA<SqlConstraintException>()),
    );
    expect((await collection.get('a'))!.embedding, <double>[1, 0]);
  });

  test(
    'all vector operations reject a closed database, reopen keeps handles valid',
    () async {
      await collection.insert(id: 'a', embedding: <double>[1, 0]);
      await db.close();
      final List<Future<Object?> Function()> operations =
          <Future<Object?> Function()>[
            () => collection.count(),
            () => collection.insert(id: 'b', embedding: <double>[1, 0]),
            () => collection.get('a'),
            () => collection.getAll(),
            () => collection.exists('a'),
            () => collection.clear(),
            () => collection.deleteAll(<String>[]),
            () => collection.insertAll(<VectorRecord>[]),
            () => collection.upsertAll(<VectorRecord>[]),
            () => collection.search(embedding: <double>[1, 0]),
            () => db.vector.listCollections(),
            () => db.vector.getCollection('docs'),
            () => db.vector.deleteCollection('docs'),
          ];
      for (final Future<Object?> Function() op in operations) {
        await expectLater(op(), throwsA(isA<SqlDatabaseClosedException>()));
      }
      // An in-memory connection is a new database on reopen.
      await db.open();
      expect(await db.vector.listCollections(), isEmpty);
    },
  );

  test(
    'concurrent vector operations queue and do not enter another transaction',
    () async {
      final Completer<void> entered = Completer<void>();
      final Completer<void> release = Completer<void>();
      final Future<void> rollback = db.transaction<void>(() async {
        await collection.insert(id: 'rolled', embedding: <double>[1, 0]);
        entered.complete();
        await release.future;
        throw StateError('rollback');
      });
      final Future<void> assertion = expectLater(
        rollback,
        throwsA(isA<SqlEngineException>()),
      );
      await entered.future;
      final Future<void> independent = collection.insert(
        id: 'kept',
        embedding: <double>[1, 0],
      );
      release.complete();
      await assertion;
      await independent;
      await Future.wait(<Future<void>>[
        for (int i = 0; i < 20; i++)
          collection.insert(id: '$i', embedding: <double>[1, i.toDouble()]),
      ]);
      expect(await collection.count(), 21);
      expect(await collection.exists('rolled'), isFalse);
    },
  );

  test(
    'corrupt storage and unsupported versions/metrics fail explicitly',
    () async {
      await collection.insert(id: 'a', embedding: <double>[1, 0]);
      for (final Object value in <Object>[
        Uint8List(3),
        Uint8List(8),
        'not a blob',
        (ByteData(8)
          ..setFloat32(0, double.infinity, Endian.little)).buffer.asUint8List(),
      ]) {
        await db.runSql<int>(
          'UPDATE $recordsTable SET embedding = ?',
          positionalParams: <Object?>[value],
        );
        await expectLater(
          collection.get('a'),
          throwsA(isA<VectorStorageException>()),
        );
        await expectLater(
          collection.search(embedding: <double>[1, 0]),
          throwsA(isA<VectorStorageException>()),
        );
      }
      await collection.upsert(id: 'a', embedding: <double>[1, 0]);
      await db.executeScript("UPDATE $recordsTable SET metadata = '[]';");
      await expectLater(
        collection.get('a'),
        throwsA(isA<VectorStorageException>()),
      );
      await db.executeScript(
        'UPDATE $collectionsTable SET format_version = 99;',
      );
      await expectLater(
        db.vector.getCollection('docs'),
        throwsA(isA<VectorStorageException>()),
      );
      await db.executeScript(
        "UPDATE $collectionsTable SET format_version = 1, metric = 'unknown';",
      );
      await expectLater(
        db.vector.listCollections(),
        throwsA(isA<VectorStorageException>()),
      );
    },
  );

  test(
    'query events and duplicate errors do not contain embedding or metadata',
    () async {
      final List<SqlQueryEvent> events = <SqlQueryEvent>[];
      final SqlEngineDatabase observed = SqlEngineDatabase(
        enableLog: false,
        onQuery: events.add,
      );
      await observed.open();
      try {
        final VectorCollection c = await observed.vector.createCollection(
          name: 'private',
          dimensions: 2,
        );
        await c.insert(
          id: 'a',
          embedding: <double>[12345, 1],
          metadata: <String, dynamic>{'secret': 'sensitive_payload'},
        );
        try {
          await c.insert(
            id: 'a',
            embedding: <double>[12345, 1],
            metadata: <String, dynamic>{'secret': 'sensitive_payload'},
          );
          fail('Expected duplicate');
        } on SqlConstraintException catch (e) {
          expect(e.toString(), isNot(contains('sensitive_payload')));
        }
        for (final SqlQueryEvent event in events) {
          expect(
            '${event.parameters} ${event.error}',
            isNot(contains('sensitive_payload')),
          );
          expect(
            '${event.parameters} ${event.error}',
            isNot(contains('12345')),
          );
        }
      } finally {
        await observed.close();
      }
    },
  );

  for (final VectorMetric metric in VectorMetric.values) {
    test(
      'exact ranking, ties, empty, updates and deletion: ${metric.name}',
      () async {
        final VectorCollection c = await db.vector.createCollection(
          name: metric.name,
          dimensions: 2,
          metric: metric,
        );
        expect(await c.search(embedding: <double>[1, 0]), isEmpty);
        await c.insertAll(<VectorRecord>[
          record('z', <double>[1, 0]),
          record('a', <double>[1, 0]),
          record('orthogonal', <double>[0, 1]),
          record('opposite', <double>[-1, 0]),
        ]);
        expect(
          (await c.search(
            embedding: <double>[1, 0],
            topK: 2,
          )).map((VectorSearchResult r) => r.id),
          <String>['a', 'z'],
        );
        final List<VectorSearchResult> all = await c.search(
          embedding: <double>[1, 0],
          topK: 99,
          includeEmbedding: true,
        );
        expect(all.map((VectorSearchResult r) => r.id), <String>[
          'a',
          'z',
          'orthogonal',
          'opposite',
        ]);
        expect(all.first.embedding, <double>[1, 0]);
        expect(all.first.distance, metric == VectorMetric.dotProduct ? -1 : 0);
        expect(
          (await c.search(embedding: <double>[1, 0])).first.embedding,
          isNull,
        );
        await c.upsert(id: 'opposite', embedding: <double>[1, 0]);
        await c.deleteAll(<String>['a', 'z']);
        expect(
          (await c.search(embedding: <double>[1, 0])).first.id,
          'opposite',
        );
        await expectLater(
          c.search(embedding: <double>[1, 0], topK: 0),
          throwsA(isA<VectorException>()),
        );
        await expectLater(
          c.search(embedding: <double>[1, 0], topK: -1),
          throwsA(isA<VectorException>()),
        );
        await expectLater(
          c.search(embedding: <double>[1]),
          throwsA(isA<VectorDimensionMismatchException>()),
        );
        await expectLater(
          c.search(embedding: <double>[double.nan, 1]),
          throwsA(isA<InvalidVectorException>()),
        );
        if (metric == VectorMetric.cosine) {
          await expectLater(
            c.search(embedding: <double>[0, 0]),
            throwsA(isA<InvalidVectorException>()),
          );
        }
      },
    );

    test(
      'seeded brute force comparison across cursor slices: ${metric.name}',
      () async {
        final math.Random random = math.Random(42);
        final VectorCollection c = await db.vector.createCollection(
          name: metric.name,
          dimensions: 13,
          metric: metric,
        );
        final List<VectorRecord> records = List<VectorRecord>.generate(
          1100,
          (int i) => record(
            '$i',
            List<double>.generate(13, (_) => random.nextDouble() * 2 - 1),
          ),
        );
        await c.insertAll(records);
        final List<VectorRecord> stored = await c.getAll();
        for (int trial = 0; trial < 3; trial++) {
          final List<double> query = Float32List.fromList(
            List<double>.generate(13, (_) => random.nextDouble() * 2 - 1),
          );
          double reference(List<double> v) {
            double dot = 0;
            double aa = 0;
            double bb = 0;
            double sq = 0;
            for (int j = 0; j < v.length; j++) {
              dot += query[j] * v[j];
              aa += query[j] * query[j];
              bb += v[j] * v[j];
              sq += math.pow(query[j] - v[j], 2).toDouble();
            }
            return switch (metric) {
              VectorMetric.cosine =>
                1 - (dot / math.sqrt(aa * bb)).clamp(-1.0, 1.0),
              VectorMetric.euclidean => math.sqrt(sq),
              VectorMetric.dotProduct => -dot,
            };
          }

          final List<VectorSearchResult> expected =
              stored
                  .map(
                    (VectorRecord r) => VectorSearchResult(
                      id: r.id,
                      distance: reference(r.embedding),
                    ),
                  )
                  .toList()
                ..sort((VectorSearchResult a, VectorSearchResult b) {
                  final int d = a.distance.compareTo(b.distance);
                  return d == 0 ? a.id.compareTo(b.id) : d;
                });
          for (final int k in <int>[1, 5, 10, 1500]) {
            final List<VectorSearchResult> actual = await c.search(
              embedding: query,
              topK: k,
            );
            expect(
              actual.map((VectorSearchResult r) => r.id),
              expected.take(k).map((VectorSearchResult r) => r.id),
            );
            for (int i = 0; i < actual.length; i++) {
              expect(actual[i].distance, closeTo(expected[i].distance, 1e-12));
            }
          }
        }
      },
    );
  }

  test(
    'database created by published 2.2.0 upgrades without application drift',
    () async {
      final Directory dir = Directory.systemTemp.createTempSync(
        'sql_published_upgrade_',
      );
      final String path = '${dir.path}/legacy.sqlite';
      File('test/fixtures/sql_engine_2_2_0.sqlite').copySync(path);
      SqlEngineDatabase legacy = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
      )..registerTable(<SqlEngineTable>[const PublishedLegacyTable()]);
      try {
        await legacy.open();
        expect(await legacy.validateSchema(), isEmpty);
        expect(
          await legacy.queryRaw(
            "SELECT name FROM sqlite_master WHERE name LIKE '_sql_engine_vector_%'",
          ),
          isEmpty,
        );
        final List<Map<String, dynamic>> history = await legacy.queryRaw(
          'SELECT * FROM _migrations',
        );
        final VectorCollection vectors = await legacy.vector.createCollection(
          name: 'new_feature',
          dimensions: 2,
        );
        await vectors.insert(id: '1', embedding: <double>[1, 0]);
        expect(legacy.database.userVersion, 1);
        expect(await legacy.queryRaw('SELECT * FROM _migrations'), history);
        expect(await legacy.validateSchema(), isEmpty);
        await legacy.close();
        legacy = SqlEngineDatabase(
          dbPath: path,
          version: 2,
          enableLog: false,
          migrations: <SqlEngineMigration>[
            const SqlEngineMigration(
              version: 2,
              up: 'ALTER TABLE legacy_documents ADD COLUMN extra TEXT',
              down: 'ALTER TABLE legacy_documents DROP COLUMN extra',
              description: 'add extra',
            ),
          ],
        )..registerTable(<SqlEngineTable>[const PublishedLegacyTable()]);
        await legacy.open();
        expect(await legacy.validateSchema(), isEmpty);
        expect(
          (await legacy.queryRaw(
            'SELECT title FROM legacy_documents',
          )).single['title'],
          'Created by published sql_engine 2.2.0',
        );
        expect(
          await (await legacy.vector.getCollection('new_feature')).count(),
          1,
        );
      } finally {
        await legacy.close();
        dir.deleteSync(recursive: true);
      }
    },
  );

  test(
    'file persistence, legacy schema/migration compatibility and foreign keys off',
    () async {
      final Directory dir = Directory.systemTemp.createTempSync('sql_vector_');
      final String path = '${dir.path}/app.sqlite';
      SqlEngineDatabase file = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        foreignKeys: false,
      );
      try {
        await file.open();
        await file.executeScript(
          "CREATE TABLE legacy (id INTEGER PRIMARY KEY, title TEXT); INSERT INTO legacy VALUES (1, 'kept');",
        );
        expect(
          await file.queryRaw(
            "SELECT name FROM sqlite_master WHERE name LIKE '_sql_engine_vector_%'",
          ),
          isEmpty,
        );
        await file.close();
        file = SqlEngineDatabase(
          dbPath: path,
          version: 2,
          enableLog: false,
          foreignKeys: false,
          migrations: <SqlEngineMigration>[
            const SqlEngineMigration(
              version: 2,
              up: 'ALTER TABLE legacy ADD COLUMN extra TEXT;',
              down: 'ALTER TABLE legacy DROP COLUMN extra;',
              description: 'add extra',
            ),
          ],
        );
        await file.open();
        final VectorCollection c = await file.vector.createCollection(
          name: 'persist',
          dimensions: 2,
        );
        await c.insert(
          id: 'doc',
          embedding: <double>[1, 2],
          metadata: <String, dynamic>{'x': 1},
        );
        await file.close();
        await file.open();
        expect((await c.get('doc'))!.embedding, <double>[1, 2]);
        expect((await file.vector.getCollection('persist')).dimensions, 2);
        expect(
          (await file.queryRaw('SELECT * FROM legacy')).single['title'],
          'kept',
        );
        expect(file.database.userVersion, 2);
        expect(await file.validateSchema(), isEmpty);
        await file.rollbackToVersion(1);
        expect(await c.count(), 1);
        await file.vector.deleteCollection('persist');
        expect(await file.queryRaw('SELECT * FROM $recordsTable'), isEmpty);
      } finally {
        await file.close();
        dir.deleteSync(recursive: true);
      }
    },
  );
}
