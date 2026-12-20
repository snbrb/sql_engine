import 'package:sql_engine/sql_engine.dart';

import 'models/user.dart';

/// Walks through the 2.1 APIs against an open database that contains the
/// generated `users` table. Returns a human-readable log.
Future<List<String>> runAdvancedExamples(SqlEngineDatabase db) async {
  final List<String> log = <String>[];

  // 1. Typed, always-bound queries ----------------------------------------
  final adults = await db.query(
    'users',
    where: Where.isNotNull('name') & Where.like('name', 'A%'),
    orderBy: [OrderBy.asc('name')],
    limit: 10,
  );
  log.add('query -> ${adults.length} row(s)');

  // 2. Generated typed finders ---------------------------------------------
  final List<User> page = await db.findUsersBy(
    orderBy: [OrderBy.desc('id')],
    limit: 20,
    offset: 0,
  );
  log.add('findUsersBy -> ${page.length}, total ${await db.countUsers()}');

  // 3. Transactions with savepoints ----------------------------------------
  await db.transaction(() async {
    await db.insertUser(User(name: 'Grace Hopper', male: false));
    try {
      await db.transaction(() async {
        await db.insertUser(User(name: 'rolled back'));
        throw StateError('inner work fails');
      });
    } on SqlEngineException {
      log.add('inner savepoint rolled back, outer continues');
    }
  }, mode: TransactionMode.immediate);

  // 4. Batch writes ----------------------------------------------------------
  final int inserted = await db.insertAll('users', <Map<String, Object?>>[
    for (int i = 0; i < 1000; i++) <String, Object?>{'name': 'bulk $i'},
  ]);
  log.add('insertAll -> $inserted rows');

  // 5. Typed errors -----------------------------------------------------------
  try {
    await db.runSql('INSERT INTO users (id, name) VALUES (1, NULL)');
  } on SqlConstraintException catch (e) {
    log.add('constraint violated: ${e.kind.name}');
  }

  // 6. Aggregates, streaming, watching ---------------------------------------
  log.add('max id = ${await db.aggregate('users', AggregateFn.max, 'id')}');
  int streamed = 0;
  await for (final _ in db.queryStream('SELECT * FROM users')) {
    streamed++;
  }
  log.add('streamed $streamed rows with flat memory');

  final sub = db
      .watch<int>(
        'SELECT COUNT(*) AS c FROM users',
        tables: ['users'],
        mapper: (rows) => rows.first['c']! as int,
      )
      .listen((count) => log.add('watch: $count users'));
  await db.insertUser(User(name: 'triggers watch'));
  await Future<void>.delayed(const Duration(milliseconds: 50));
  await sub.cancel();

  // 7. Operations ------------------------------------------------------------------
  log.add('integrity: ${await db.integrityCheck()}');
  log.add('schema drift: ${await db.validateSchema()}');
  return log;
}
