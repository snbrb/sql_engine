@Tags(<String>['stress'])
library;

import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

const int rows = 1000000;

String ms(Stopwatch sw) => '${sw.elapsedMilliseconds} ms';

Future<void> _readerIsolate(List<Object> args) async {
  final SendPort out = args[0] as SendPort;
  final String path = args[1] as String;
  final SqlEngineDatabase r = SqlEngineDatabase(
    dbPath: path,
    enableLog: false,
    mode: JournalMode.wal,
  );
  await r.open();
  int reads = 0;
  int maxCount = 0;
  final Stopwatch sw = Stopwatch()..start();
  while (sw.elapsedMilliseconds < 1500) {
    maxCount = await r.count('big');
    reads++;
  }
  await r.close();
  out.send(<int>[reads, maxCount]);
}

void main() {
  late Directory dir;
  late String path;
  late SqlEngineDatabase db;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('se_stress');
    path = '${dir.path}/big.db';
    db = SqlEngineDatabase(
      dbPath: path,
      enableLog: false,
      mode: JournalMode.wal,
      pragmas: <String, Object>{'synchronous': 'NORMAL'},
    );
    await db.open();
    await db.executeScript(
      'CREATE TABLE big (id INTEGER PRIMARY KEY, k INTEGER NOT NULL, v TEXT NOT NULL)',
    );
  });
  tearDownAll(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test('1M-row bulk insert (batched insertAll, 50k per tx)', () async {
    final Stopwatch sw = Stopwatch()..start();
    const int batch = 50000;
    for (int start = 0; start < rows; start += batch) {
      await db.insertAll('big', <Map<String, Object?>>[
        for (int i = start; i < start + batch; i++)
          <String, Object?>{'id': i + 1, 'k': i % 100000, 'v': 'value-$i'},
      ]);
    }
    sw.stop();
    expect(await db.count('big'), rows);
    // ignore: avoid_print
    print(
      '[STRESS] insert $rows rows: ${ms(sw)} '
      '(${(rows / sw.elapsedMilliseconds * 1000).round()} rows/s)',
    );
  });

  test('indexed vs unindexed lookups', () async {
    Future<int> probe() async {
      final Stopwatch sw = Stopwatch()..start();
      for (int i = 0; i < 50; i++) {
        await db.query('big', where: Where.eq('k', i * 1997 % 100000));
      }
      return sw.elapsedMilliseconds;
    }

    final int before = await probe();
    final Stopwatch ix = Stopwatch()..start();
    await db.executeScript('CREATE INDEX idx_big_k ON big (k)');
    final int createMs = ix.elapsedMilliseconds;
    final int after = await probe();
    // ignore: avoid_print
    print(
      '[STRESS] 50 lookups on 1M rows: unindexed $before ms, indexed $after ms '
      '(index build $createMs ms)',
    );
    expect(after, lessThan(before));
  });

  test('keyset vs offset pagination at depth', () async {
    final Stopwatch off = Stopwatch()..start();
    await db.query(
      'big',
      orderBy: <OrderBy>[OrderBy.asc('id')],
      limit: 50,
      offset: 900000,
    );
    final int offMs = off.elapsedMilliseconds;
    final Stopwatch key = Stopwatch()..start();
    await db.query(
      'big',
      where: Where.gt('id', 900000),
      orderBy: <OrderBy>[OrderBy.asc('id')],
      limit: 50,
    );
    final int keyMs = key.elapsedMilliseconds;
    // ignore: avoid_print
    print('[STRESS] page @900k: offset $offMs ms, keyset $keyMs ms');
  });

  test('streaming 1M rows keeps memory flat vs loading all', () async {
    final int rssBefore = ProcessInfo.currentRss;
    int peak = rssBefore;
    int n = 0;
    final Stopwatch sw = Stopwatch()..start();
    await for (final Map<String, Object?> _ in db.queryStream(
      'SELECT * FROM big',
    )) {
      n++;
      if (n % 50000 == 0) {
        final int cur = ProcessInfo.currentRss;
        if (cur > peak) {
          peak = cur;
        }
      }
    }
    final int streamMs = sw.elapsedMilliseconds;
    final int streamDelta = (peak - rssBefore) ~/ (1024 * 1024);
    expect(n, rows);

    final int rss2 = ProcessInfo.currentRss;
    sw
      ..reset()
      ..start();
    final List<Map<String, Object?>> all = await db.query('big');
    final int loadMs = sw.elapsedMilliseconds;
    final int loadDelta = (ProcessInfo.currentRss - rss2) ~/ (1024 * 1024);
    expect(all.length, rows);
    // ignore: avoid_print
    print(
      '[STRESS] 1M rows: stream $streamMs ms (+$streamDelta MB RSS), '
      'load-all $loadMs ms (+$loadDelta MB RSS)',
    );
    expect(streamDelta, lessThan(loadDelta));
  });

  test('aggregates over 1M rows', () async {
    final Stopwatch sw = Stopwatch()..start();
    final num? sum = await db.aggregate('big', AggregateFn.sum, 'id');
    final int c = await db.count('big', where: Where.lt('k', 10));
    // ignore: avoid_print
    print('[STRESS] sum/count over 1M: ${ms(sw)} (sum=$sum count=$c)');
    expect(sum, rows * (rows + 1) ~/ 2);
    expect(c, 100);
  });

  test('concurrent reader isolates during a long write (WAL)', () async {
    final ReceivePort port = ReceivePort();
    final List<Isolate> isos = <Isolate>[
      for (int i = 0; i < 3; i++)
        await Isolate.spawn(_readerIsolate, <Object>[port.sendPort, path]),
    ];
    final Stopwatch sw = Stopwatch()..start();
    int written = 0;
    while (sw.elapsedMilliseconds < 1200) {
      written += await db.insertAll('big', <Map<String, Object?>>[
        for (int i = 0; i < 2000; i++)
          <String, Object?>{'id': rows + written + i + 1, 'k': 1, 'v': 'w'},
      ]);
    }
    final List<List<int>> results =
        await port.take(3).cast<List<int>>().toList();
    port.close();
    for (final Isolate i in isos) {
      i.kill();
    }
    final int totalReads = results.fold(0, (int s, List<int> r) => s + r[0]);
    // ignore: avoid_print
    print(
      '[STRESS] writer inserted $written rows while 3 reader isolates '
      'completed $totalReads count() reads without SQLITE_BUSY',
    );
    expect(totalReads, greaterThan(0));
    expect(written, greaterThan(0));
  });

  test('integrity check on the big database', () async {
    final Stopwatch sw = Stopwatch()..start();
    expect(await db.integrityCheck(), isEmpty);
    // ignore: avoid_print
    print('[STRESS] integrity_check: ${ms(sw)}');
  });
}
