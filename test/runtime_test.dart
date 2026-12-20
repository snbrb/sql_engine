import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

SqlEngineDatabase newDb({
  String path = ':memory:',
  bool foreignKeys = true,
  void Function(SqlQueryEvent)? onQuery,
  void Function(SqlQueryEvent)? onSlow,
  Duration slow = const Duration(milliseconds: 200),
  Map<String, Object> pragmas = const <String, Object>{},
  JournalMode mode = JournalMode.delete,
}) => SqlEngineDatabase(
  dbPath: path,
  enableLog: false,
  foreignKeys: foreignKeys,
  onQuery: onQuery,
  onSlowQuery: onSlow,
  slowQueryThreshold: slow,
  pragmas: pragmas,
  mode: mode,
);

Future<SqlEngineDatabase> openWithItems({
  String path = ':memory:',
  Map<String, Object> pragmas = const <String, Object>{},
}) async {
  final SqlEngineDatabase db = newDb(path: path, pragmas: pragmas);
  await db.open();
  await db.executeScript('''
    CREATE TABLE items (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, qty INTEGER, deleted_at INTEGER);
  ''');
  return db;
}

void main() {
  late SqlEngineDatabase db;

  setUp(() async {
    db = await openWithItems();
  });
  tearDown(() async => db.close());

  group('lifecycle', () {
    test('use before open and after close throws typed error', () async {
      final SqlEngineDatabase d = newDb();
      expect(() => d.database, throwsA(isA<SqlDatabaseClosedException>()));
      expect(d.isOpen, isFalse);
      await expectLater(
        d.runSql('SELECT 1'),
        throwsA(isA<SqlDatabaseClosedException>()),
      );
      await d.open();
      expect(d.isOpen, isTrue);
      await d.close();
      expect(d.isOpen, isFalse);
      await expectLater(
        d.query('x'),
        throwsA(isA<SqlDatabaseClosedException>()),
      );
    });

    test('close is idempotent; close before open is a no-op', () async {
      await newDb().close();
      await db.close();
      await db.close();
    });

    test('open is idempotent and concurrent-safe', () async {
      final SqlEngineDatabase d = newDb();
      await Future.wait(<Future<void>>[d.open(), d.open(), d.open()]);
      await d.open();
      expect(d.isOpen, isTrue);
      await d.close();
    });

    test('registerTable rejects non-tables', () {
      expect(
        () => db.registerTable(<dynamic>['nope']),
        throwsA(isA<SqlEngineException>()),
      );
    });

    test('foreign keys on by default, can be disabled', () async {
      expect(
        (await db.runSql<List<Map<String, dynamic>>>(
          'PRAGMA foreign_keys',
        )).first.values.first,
        1,
      );
      final SqlEngineDatabase d = newDb(foreignKeys: false);
      await d.open();
      expect((await d.queryRaw('PRAGMA foreign_keys')).first.values.first, 0);
      await d.close();
    });

    test('custom pragmas applied and validated', () async {
      final SqlEngineDatabase d = await openWithItems(
        pragmas: <String, Object>{'cache_size': -2000, 'temp_store': 'MEMORY'},
      );
      expect((await d.queryRaw('PRAGMA cache_size')).first.values.first, -2000);
      expect((await d.queryRaw('PRAGMA temp_store')).first.values.first, 2);
      await d.close();
      final SqlEngineDatabase bad = newDb(
        pragmas: <String, Object>{'x; DROP TABLE a': 1},
      );
      await expectLater(bad.open(), throwsA(isA<SqlEngineException>()));
      expect(bad.isOpen, isFalse);
    });
  });

  group('runSql shapes', () {
    test('select, with, pragma, returning, insert id, update count', () async {
      final int id = await db.runSql<int>(
        'INSERT INTO items (name, qty) VALUES (?, ?)',
        positionalParams: <Object?>['a', 1],
      );
      expect(id, 1);
      final int updated = await db.runSql<int>(
        'UPDATE items SET qty = qty + 1',
      );
      expect(updated, 1);
      expect(
        (await db.runSql<List<Map<String, dynamic>>>(
          'WITH x AS (SELECT 5 AS v) SELECT v FROM x',
        )).single['v'],
        5,
      );
      final List<Map<String, dynamic>> ret = await db
          .runSql<List<Map<String, dynamic>>>(
            'INSERT INTO items (name) VALUES (?) RETURNING id, name',
            positionalParams: <Object?>['b'],
          );
      expect(ret.single['name'], 'b');
      expect(
        (await db.runSql<List<Map<String, dynamic>>>(
          'PRAGMA user_version',
        )).single['user_version'],
        1,
      );
      final dynamic generic = await db.runSql(
        'DELETE FROM items WHERE name = ?',
        positionalParams: <Object?>['b'],
      );
      expect((generic as List<Map<String, int>>).single['result'], 1);
      final int n = await db.runSql<int>(
        'SELECT 1 WHERE 0',
        mapper: (List<Map<String, dynamic>> r) => r.length,
      );
      expect(n, 0);
    });

    test('INSERT OR IGNORE that ignores returns 0', () async {
      await db.insertRow('items', <String, Object?>{'name': 'a'});
      final int id = await db.runSql<int>(
        'INSERT OR IGNORE INTO items (name) VALUES (?)',
        positionalParams: <Object?>['a'],
      );
      expect(id, 0);
    });

    test('syntax error is wrapped', () async {
      await expectLater(
        db.runSql('SELEC nope'),
        throwsA(isA<SqlEngineException>()),
      );
      await expectLater(
        db.executeScript('NOT SQL'),
        throwsA(isA<SqlEngineException>()),
      );
    });
  });

  group('typed exceptions', () {
    test('unique / not null / FK', () async {
      await db.insertRow('items', <String, Object?>{'name': 'a'});
      await expectLater(
        db.insertRow('items', <String, Object?>{'name': 'a'}),
        throwsA(
          isA<SqlConstraintException>().having(
            (SqlConstraintException e) => e.kind,
            'kind',
            SqlConstraintKind.unique,
          ),
        ),
      );
      await expectLater(
        db.insertRow('items', <String, Object?>{'name': null}),
        throwsA(
          isA<SqlConstraintException>().having(
            (SqlConstraintException e) => e.kind,
            'kind',
            SqlConstraintKind.notNull,
          ),
        ),
      );
      await db.executeScript(
        'CREATE TABLE child (id INTEGER PRIMARY KEY, item_id INTEGER REFERENCES items(id))',
      );
      await expectLater(
        db.insertRow('child', <String, Object?>{'item_id': 999}),
        throwsA(
          isA<SqlConstraintException>().having(
            (SqlConstraintException e) => e.kind,
            'kind',
            SqlConstraintKind.foreignKey,
          ),
        ),
      );
      expect(await db.foreignKeyCheck(), isEmpty);
    });

    test('busy when another connection holds a write lock', () async {
      final Directory dir = await Directory.systemTemp.createTemp('se_busy');
      final String path = '${dir.path}/b.db';
      final SqlEngineDatabase a = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        busyTimeout: const Duration(milliseconds: 50),
      );
      final SqlEngineDatabase b = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        busyTimeout: const Duration(milliseconds: 50),
      );
      await a.open();
      await b.open();
      await a.executeScript('CREATE TABLE t (x)');
      await a.transaction(() async {
        await a.insertRow('t', <String, Object?>{'x': 1});
        await expectLater(
          b.insertRow('t', <String, Object?>{'x': 2}),
          throwsA(isA<SqlBusyException>()),
        );
      }, mode: TransactionMode.immediate);
      await b.insertRow('t', <String, Object?>{'x': 2});
      expect(await b.count('t'), 2);
      await a.close();
      await b.close();
      await dir.delete(recursive: true);
    });
  });

  group('transactions', () {
    test('commit', () async {
      await db.transaction(() async {
        await db.insertRow('items', <String, Object?>{'name': 'a'});
        expect(db.isInTransaction, isTrue);
      });
      expect(db.isInTransaction, isFalse);
      expect(await db.count('items'), 1);
    });

    test('rollback on exception, error is wrapped with cause', () async {
      await expectLater(
        db.transaction(() async {
          await db.insertRow('items', <String, Object?>{'name': 'a'});
          throw StateError('boom');
        }),
        throwsA(
          isA<SqlEngineException>().having(
            (SqlEngineException e) => e.cause,
            'cause',
            isA<StateError>(),
          ),
        ),
      );
      expect(await db.count('items'), 0);
      expect(db.isInTransaction, isFalse);
    });

    test('constraint error inside tx keeps its type', () async {
      await db.insertRow('items', <String, Object?>{'name': 'a'});
      await expectLater(
        db.transaction(
          () => db.insertRow('items', <String, Object?>{'name': 'a'}),
        ),
        throwsA(isA<SqlConstraintException>()),
      );
    });

    test('nested transactions use savepoints', () async {
      await db.transaction(() async {
        await db.insertRow('items', <String, Object?>{'name': 'outer'});
        await expectLater(
          db.transaction(() async {
            await db.insertRow('items', <String, Object?>{'name': 'inner'});
            throw StateError('inner fails');
          }),
          throwsA(isA<SqlEngineException>()),
        );
        await db.transaction(() async {
          await db.insertRow('items', <String, Object?>{'name': 'inner2'});
          await db.transaction(
            () => db.insertRow('items', <String, Object?>{'name': 'deep'}),
          );
        });
      });
      final List<Map<String, Object?>> rows = await db.query(
        'items',
        orderBy: <OrderBy>[const OrderBy('id')],
      );
      expect(rows.map((Map<String, Object?> r) => r['name']), <String>[
        'outer',
        'inner2',
        'deep',
      ]);
    });

    test('outer rollback undoes committed inner savepoints', () async {
      await expectLater(
        db.transaction(() async {
          await db.transaction(
            () => db.insertRow('items', <String, Object?>{'name': 'x'}),
          );
          throw StateError('outer fails');
        }),
        throwsA(isA<SqlEngineException>()),
      );
      expect(await db.count('items'), 0);
    });

    test('modes work', () async {
      for (final TransactionMode m in TransactionMode.values) {
        await db.transaction(() async => db.count('items'), mode: m);
      }
    });

    test('concurrent top-level transactions are serialized', () async {
      final List<int> order = <int>[];
      await Future.wait(<Future<void>>[
        for (int i = 0; i < 5; i++)
          db.transaction(() async {
            order.add(i);
            await Future<void>.delayed(const Duration(milliseconds: 2));
            await db.insertRow('items', <String, Object?>{'name': 'n$i'});
            order.add(i);
          }),
      ]);
      // each tx's two entries are adjacent -> no interleaving
      for (int i = 0; i < order.length; i += 2) {
        expect(order[i], order[i + 1]);
      }
      expect(await db.count('items'), 5);
    });

    test('commit failure from deferred FK rolls back', () async {
      await db.executeScript('''
        CREATE TABLE p (id INTEGER PRIMARY KEY);
        CREATE TABLE c (id INTEGER PRIMARY KEY, p_id INTEGER REFERENCES p(id) DEFERRABLE INITIALLY DEFERRED);
      ''');
      await expectLater(
        db.transaction(() => db.insertRow('c', <String, Object?>{'p_id': 5})),
        throwsA(isA<SqlConstraintException>()),
      );
      expect(db.isInTransaction, isFalse);
      expect(await db.count('c'), 0);
      // connection still usable
      await db.insertRow('p', <String, Object?>{'id': 1});
    });
  });

  group('query builder', () {
    setUp(() async {
      await db.insertAll('items', <Map<String, Object?>>[
        for (int i = 1; i <= 10; i++)
          <String, Object?>{'name': 'item$i', 'qty': i, 'deleted_at': null},
      ]);
    });

    test('where / order / limit / offset / columns', () async {
      final List<Map<String, Object?>> rows = await db.query(
        'items',
        columns: <String>['name'],
        where: Where.gt('qty', 3) & Where.lte('qty', 8),
        orderBy: <OrderBy>[OrderBy.desc('qty')],
        limit: 2,
        offset: 1,
      );
      expect(rows.map((Map<String, Object?> r) => r['name']), <String>[
        'item7',
        'item6',
      ]);
      expect(rows.first.keys, <String>['name']);
    });

    test('offset without limit; negative values rejected', () async {
      expect((await db.query('items', offset: 8)).length, 2);
      expect(() => db.query('items', limit: -1), throwsArgumentError);
      expect(() => db.query('items', offset: -1), throwsArgumentError);
    });

    test('keyset pagination walks every row exactly once', () async {
      final List<int> seen = <int>[];
      int? last;
      while (true) {
        final List<Map<String, Object?>> page = await db.query(
          'items',
          where: last == null ? null : Where.gt('id', last),
          orderBy: <OrderBy>[OrderBy.asc('id')],
          limit: 3,
        );
        if (page.isEmpty) {
          break;
        }
        seen.addAll(page.map((Map<String, Object?> r) => r['id']! as int));
        last = seen.last;
      }
      expect(seen, List<int>.generate(10, (int i) => i + 1));
    });

    test('count / exists / aggregates', () async {
      expect(await db.count('items'), 10);
      expect(await db.count('items', where: Where.gt('qty', 5)), 5);
      expect(
        await db.exists('items', where: Where.eq('name', 'item3')),
        isTrue,
      );
      expect(
        await db.exists('items', where: Where.eq('name', 'nope')),
        isFalse,
      );
      expect(await db.aggregate('items', AggregateFn.sum, 'qty'), 55);
      expect(await db.aggregate('items', AggregateFn.avg, 'qty'), 5.5);
      expect(await db.aggregate('items', AggregateFn.min, 'qty'), 1);
      expect(await db.aggregate('items', AggregateFn.max, 'qty'), 10);
      expect(
        await db.aggregate(
          'items',
          AggregateFn.max,
          'qty',
          where: Where.gt('qty', 100),
        ),
        isNull,
      );
      expect(
        await db.aggregate(
          'items',
          AggregateFn.total,
          'qty',
          where: Where.gt('qty', 100),
        ),
        0.0,
      );
    });

    test('distinct and group by', () async {
      await db.insertRow('items', <String, Object?>{'name': 'dup', 'qty': 1});
      final List<Map<String, Object?>> d = await db.query(
        'items',
        columns: <String>['qty'],
        distinct: true,
      );
      expect(d.length, 10);
      final List<Map<String, Object?>> g = await db.query(
        'items',
        columns: <String>['qty'],
        groupBy: <String>['qty'],
        where: Where.eq('qty', 1),
      );
      expect(g.length, 1);
    });

    test('inList with small, empty and very large lists', () async {
      expect(
        await db.count('items', where: Where.inList('qty', <int>[1, 2, 3])),
        3,
      );
      expect(await db.count('items', where: Where.inList('qty', <int>[])), 0);
      expect(
        await db.count('items', where: Where.notIn('qty', <int>[1, 2])),
        8,
      );
      final List<int> huge = List<int>.generate(100000, (int i) => i);
      expect(await db.count('items', where: Where.inList('qty', huge)), 10);
    });

    test('injection attempts in values and identifiers are inert', () async {
      expect(
        await db.count(
          'items',
          where: Where.eq('name', "x'; DROP TABLE items; --"),
        ),
        0,
      );
      await expectLater(
        db.query('items; DROP TABLE items'),
        throwsA(isA<SqlEngineException>()),
      );
      expect(await db.count('items'), 10);
    });

    test('queryStream yields lazily and handles errors/cancel', () async {
      await db.insertAll('items', <Map<String, Object?>>[
        for (int i = 0; i < 500; i++)
          <String, Object?>{'name': 'bulk$i', 'qty': i},
      ]);
      int n = 0;
      await for (final Map<String, Object?> _ in db.queryStream(
        'SELECT * FROM items WHERE qty >= ?',
        <Object?>[0],
      )) {
        n++;
      }
      expect(
        n,
        510,
      ); // qty >= 0: 10 items(1..10) + 500 bulk = 510 minus none null
      final Map<String, Object?> first =
          await db.queryStream('SELECT * FROM items').first;
      expect(first['name'], 'item1');
      await expectLater(
        db.queryStream('SELECT * FROM missing').toList(),
        throwsA(isA<SqlEngineException>()),
      );
    });
  });

  group('queryStream backpressure', () {
    setUp(() async {
      await db.insertAll('items', <Map<String, Object?>>[
        for (int i = 0; i < 2000; i++)
          <String, Object?>{'name': 'n$i', 'qty': i},
      ]);
    });

    test('empty result completes', () async {
      expect(
        await db.queryStream('SELECT * FROM items WHERE qty < 0').toList(),
        isEmpty,
      );
    });

    test('pause stops production, resume continues, order preserved', () async {
      final List<int> got = <int>[];
      final Completer<void> done = Completer<void>();
      late StreamSubscription<Map<String, Object?>> sub;
      sub = db.queryStream('SELECT qty FROM items ORDER BY qty').listen((
        Map<String, Object?> r,
      ) {
        got.add(r['qty']! as int);
        if (got.length == 10) {
          sub.pause();
          Future<void>.delayed(const Duration(milliseconds: 50)).then((_) {
            expect(
              got.length,
              lessThan(600),
              reason: 'producer must not run ahead while paused',
            );
            sub.resume();
          });
        }
      }, onDone: done.complete);
      await done.future;
      expect(got, List<int>.generate(2000, (int i) => i));
    });

    test(
      'cancel mid-stream releases the statement and DB stays usable',
      () async {
        int n = 0;
        await for (final Map<String, Object?> _ in db.queryStream(
          'SELECT * FROM items',
        )) {
          if (++n == 5) {
            break;
          }
        }
        expect(await db.count('items'), 2000);
        await db
            .vacuum(); // would fail with SQLITE_LOCKED if a statement leaked
      },
    );

    test('listening on a closed database yields a typed error', () async {
      final SqlEngineDatabase d = newDb();
      await expectLater(
        d.queryStream('SELECT 1').toList(),
        throwsA(isA<SqlDatabaseClosedException>()),
      );
    });
  });

  group('writes', () {
    test('insertRow default values & conflict algorithms', () async {
      await db.executeScript(
        'CREATE TABLE d (id INTEGER PRIMARY KEY, v TEXT DEFAULT "x")',
      );
      expect(await db.insertRow('d', <String, Object?>{}), 1);
      await db.insertRow('items', <String, Object?>{'name': 'a', 'qty': 1});
      expect(
        await db.insertRow('items', <String, Object?>{
          'name': 'a',
          'qty': 2,
        }, conflict: ConflictAlgorithm.ignore),
        0,
      );
      await db.insertRow('items', <String, Object?>{
        'name': 'a',
        'qty': 3,
      }, conflict: ConflictAlgorithm.replace);
      expect((await db.query('items')).single['qty'], 3);
      for (final ConflictAlgorithm c in <ConflictAlgorithm>[
        ConflictAlgorithm.rollback,
        ConflictAlgorithm.fail,
      ]) {
        await expectLater(
          db.insertRow('items', <String, Object?>{'name': 'a'}, conflict: c),
          throwsA(isA<SqlConstraintException>()),
        );
      }
    });

    test('insertAll: empty, mismatched keys, atomic on failure', () async {
      expect(await db.insertAll('items', <Map<String, Object?>>[]), 0);
      await expectLater(
        db.insertAll('items', <Map<String, Object?>>[
          <String, Object?>{'name': 'a'},
          <String, Object?>{'name': 'b', 'qty': 1},
        ]),
        throwsA(isA<SqlEngineException>()),
      );
      expect(await db.count('items'), 0);
      await expectLater(
        db.insertAll('items', <Map<String, Object?>>[
          <String, Object?>{'name': 'a'},
          <String, Object?>{'name': 'a'},
        ]),
        throwsA(isA<SqlConstraintException>()),
      );
      expect(await db.count('items'), 0, reason: 'whole batch rolled back');
    });

    test('upsertAll updates, ignores and validates', () async {
      await db.insertAll('items', <Map<String, Object?>>[
        <String, Object?>{'name': 'a', 'qty': 1},
      ]);
      await db.upsertAll(
        'items',
        <Map<String, Object?>>[
          <String, Object?>{'name': 'a', 'qty': 9},
          <String, Object?>{'name': 'b', 'qty': 2},
        ],
        conflictColumns: <String>['name'],
      );
      expect(await db.aggregate('items', AggregateFn.sum, 'qty'), 11);
      await db.upsertAll(
        'items',
        <Map<String, Object?>>[
          <String, Object?>{'name': 'a', 'qty': 100},
        ],
        conflictColumns: <String>['name'],
        updateColumns: <String>[],
      );
      expect(
        (await db.query('items', where: Where.eq('name', 'a'))).single['qty'],
        9,
      );
      expect(
        await db.upsertAll(
          'items',
          <Map<String, Object?>>[],
          conflictColumns: <String>['name'],
        ),
        0,
      );
      expect(
        () => db.upsertAll('items', <Map<String, Object?>>[
          <String, Object?>{'name': 'a'},
        ], conflictColumns: <String>[]),
        throwsArgumentError,
      );
    });

    test('updateWhere / deleteWhere / flush / truncate', () async {
      await db.insertAll('items', <Map<String, Object?>>[
        for (int i = 1; i <= 5; i++) <String, Object?>{'name': 'n$i', 'qty': i},
      ]);
      expect(
        await db.updateWhere('items', <String, Object?>{
          'qty': 0,
        }, Where.gt('qty', 3)),
        2,
      );
      expect(await db.count('items', where: Where.eq('qty', 0)), 2);
      expect(
        () => db.updateWhere('items', <String, Object?>{}, const Where.all()),
        throwsArgumentError,
      );
      expect(await db.deleteWhere('items', Where.eq('qty', 0)), 2);
      await db.flush('items');
      expect(await db.count('items'), 0);
      await db.insertRow('items', <String, Object?>{'name': 'x'});
      await db.truncate('items');
      expect(
        await db.insertRow('items', <String, Object?>{'name': 'y'}),
        1,
        reason: 'autoincrement reset',
      );
      await db.executeScript('CREATE TABLE plain (a)');
      await db.truncate('plain');
      await expectLater(db.flush('nope'), throwsA(isA<SqlEngineException>()));
    });

    test('purgeDeleted', () async {
      final int old = DateTime(2020).millisecondsSinceEpoch;
      final int recent = DateTime.now().millisecondsSinceEpoch;
      await db.insertAll('items', <Map<String, Object?>>[
        <String, Object?>{'name': 'live', 'qty': 1, 'deleted_at': null},
        <String, Object?>{'name': 'old', 'qty': 1, 'deleted_at': old},
        <String, Object?>{'name': 'new', 'qty': 1, 'deleted_at': recent},
      ]);
      expect(await db.purgeDeleted('items', olderThan: DateTime(2021)), 1);
      expect(await db.purgeDeleted('items'), 1);
      expect(await db.count('items'), 1);
    });

    test('unicode, large values, nulls', () async {
      final String big = 'é😀' * 100000;
      await db.insertRow('items', <String, Object?>{'name': big, 'qty': null});
      final Map<String, Object?> r = (await db.query('items')).single;
      expect(r['name'], big);
      expect(r['qty'], isNull);
      await db.executeScript('CREATE TABLE b (data BLOB)');
      await db.insertRow('b', <String, Object?>{
        'data': List<int>.filled(1 << 20, 7),
      });
      expect(
        ((await db.query('b')).single['data']! as List<int>).length,
        1 << 20,
      );
      expect(await db.count('items', where: Where.eq('qty', null)), 1);
    });
  });

  group('reactive', () {
    test('tableChanges emits for the written table only', () async {
      await db.executeScript('CREATE TABLE other (x)');
      final List<String> seen = <String>[];
      final StreamSubscription<String> sub = db
          .tableChanges(tables: <String>['ITEMS'])
          .listen(seen.add);
      await db.insertRow('items', <String, Object?>{'name': 'a'});
      await db.insertRow('other', <String, Object?>{'x': 1});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();
      expect(seen, <String>['items']);
      // all-tables variant
      final List<String> all = <String>[];
      final StreamSubscription<String> sub2 = db.tableChanges().listen(all.add);
      await db.insertRow('other', <String, Object?>{'x': 2});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub2.cancel();
      expect(all, <String>['other']);
    });

    test('watch emits initial and refreshed results, once per tx', () async {
      final List<int> counts = <int>[];
      final StreamSubscription<int> sub = db
          .watch<int>(
            'SELECT COUNT(*) AS c FROM items',
            tables: <String>['items'],
            mapper: (List<Map<String, Object?>> r) => r.first['c']! as int,
          )
          .listen(counts.add);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await db.transaction(() async {
        await db.insertRow('items', <String, Object?>{'name': 'a'});
        await db.insertRow('items', <String, Object?>{'name': 'b'});
      });
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await sub.cancel();
      expect(counts.first, 0);
      expect(counts.last, 2);
      expect(counts.length, lessThanOrEqualTo(3));
    });

    test('watch without mapper and with query error', () async {
      final Completer<Object> err = Completer<Object>();
      final StreamSubscription<List<Map<String, Object?>>> sub = db
          .watch<List<Map<String, Object?>>>(
            'SELECT * FROM nope',
            tables: <String>['items'],
          )
          .listen((_) {}, onError: err.complete);
      expect(await err.future, isA<SqlEngineException>());
      await sub.cancel();
      final List<List<Map<String, Object?>>> got =
          <List<Map<String, Object?>>>[];
      final StreamSubscription<List<Map<String, Object?>>> s2 = db
          .watch<List<Map<String, Object?>>>(
            'SELECT * FROM items',
            tables: <String>['items'],
          )
          .listen(got.add);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s2.cancel();
      expect(got, isNotEmpty);
    });
  });

  group('observability', () {
    test('onQuery and onSlowQuery fire with timing', () async {
      final List<SqlQueryEvent> events = <SqlQueryEvent>[];
      final List<SqlQueryEvent> slow = <SqlQueryEvent>[];
      final SqlEngineDatabase d = newDb(
        onQuery: events.add,
        onSlow: slow.add,
        slow: Duration.zero,
      );
      await d.open();
      await d.executeScript('CREATE TABLE t (x)');
      await d.insertRow('t', <String, Object?>{'x': 1});
      await expectLater(d.runSql('BAD'), throwsA(isA<SqlEngineException>()));
      expect(events.length, greaterThanOrEqualTo(3));
      expect(events.any((SqlQueryEvent e) => e.error != null), isTrue);
      expect(slow, isNotEmpty);
      expect(events.first.toString(), contains('ms'));
      await d.close();
    });

    test('observer exceptions never break queries', () async {
      final SqlEngineDatabase d = newDb(onQuery: (_) => throw StateError('x'));
      await d.open();
      expect(
        await d.runSql<int>(
          'SELECT 1',
          mapper: (List<Map<String, dynamic>> r) => r.length,
        ),
        1,
      );
      await d.close();
    });

    test('enableLog prints without failing', () async {
      final SqlEngineDatabase d = SqlEngineDatabase();
      d.registerTable(<dynamic>[]);
      await d.open();
      await d.runSql('SELECT ?', positionalParams: <Object?>[1]);
      await expectLater(d.runSql('BAD'), throwsA(isA<SqlEngineException>()));
      await d.close();
    });
  });

  group('operations', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('se_ops'));
    tearDown(() async => dir.delete(recursive: true));

    test('integrity, analyze, optimize, vacuum', () async {
      expect(await db.integrityCheck(), isEmpty);
      await db.analyze();
      await db.optimize();
      await db.vacuum();
    });

    test('backupTo creates a consistent copy; refuses inside tx', () async {
      await db.insertRow('items', <String, Object?>{'name': 'a'});
      final String path = '${dir.path}/copy.db';
      await db.backupTo(path);
      final SqlEngineDatabase copy = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
      );
      await copy.open();
      expect(await copy.count('items'), 1);
      await copy.close();
      await expectLater(db.backupTo(path), throwsA(isA<SqlEngineException>()));
      await db.transaction(() async {
        await expectLater(
          db.backupTo('${dir.path}/x.db'),
          throwsA(isA<SqlEngineException>()),
        );
      });
    });

    test('deleteDatabase removes db and sidecars', () async {
      final String path = '${dir.path}/w.db';
      final SqlEngineDatabase d = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        mode: JournalMode.wal,
      );
      await d.open();
      await d.executeScript('CREATE TABLE t (x); INSERT INTO t VALUES (1);');
      expect(File('$path-wal').existsSync(), isTrue);
      await d.close();
      await SqlEngineDatabase.deleteDatabase(path);
      expect(File(path).existsSync(), isFalse);
      expect(File('$path-wal').existsSync(), isFalse);
      await SqlEngineDatabase.deleteDatabase(':memory:');
      await SqlEngineDatabase.deleteDatabase(path); // missing is fine
    });

    test('WAL: reader sees committed data while a writer works', () async {
      final String path = '${dir.path}/r.db';
      final SqlEngineDatabase w = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        mode: JournalMode.wal,
      );
      final SqlEngineDatabase r = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        mode: JournalMode.wal,
      );
      await w.open();
      await r.open();
      await w.executeScript('CREATE TABLE t (x)');
      await w.insertRow('t', <String, Object?>{'x': 1});
      await w.transaction(() async {
        await w.insertRow('t', <String, Object?>{'x': 2});
        expect(await r.count('t'), 1, reason: 'reader sees last commit');
      }, mode: TransactionMode.immediate);
      expect(await r.count('t'), 2);
      await w.close();
      await r.close();
    });

    test('fts5 helpers and identifier safety', () async {
      expect(db.fts5Supported, isTrue);
      expect(db.isFTS5Available(), isTrue);
      db.createFTSTable(
        tableName: 'docs',
        columns: <String>['title', 'body UNINDEXED'],
        tokenize: 'unicode61 remove_diacritics 2',
        prefix: '2,3',
      );
      db.createFTSTable(
        tableName: 'docs2',
        columns: <String>['t'],
        externalContentTable: 'items',
      );
      expect(
        () => db.createFTSTable(
          tableName: 'bad',
          columns: <String>['a); DROP TABLE items; --'],
        ),
        throwsArgumentError,
      );
    });
  });
}
