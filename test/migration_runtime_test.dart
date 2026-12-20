import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

class TestTable extends SqlEngineTable {
  final Map<int, String> history;
  final List<String> indexes;
  const TestTable(String name, this.history, [this.indexes = const <String>[]])
    : super(tableName: name);

  @override
  Map<int, String> get createTableHistory => history;

  @override
  List<String> get createIndexes => indexes;

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[
    <String, dynamic>{'a': 1},
  ];
}

const TestTable a = TestTable(
  'a',
  <int, String>{
    1: 'CREATE TABLE a (id INTEGER PRIMARY KEY, a INTEGER)',
    2: 'CREATE TABLE a (id INTEGER PRIMARY KEY, a INTEGER, extra TEXT)',
    3: 'CREATE TABLE a (id INTEGER PRIMARY KEY, a INTEGER, extra TEXT, more TEXT)',
  },
  <String>['CREATE INDEX idx_a_a ON a (a)'],
);
const TestTable b = TestTable('b', <int, String>{
  1: 'CREATE TABLE b (id INTEGER PRIMARY KEY, a INTEGER)',
  2: 'CREATE TABLE b (id INTEGER PRIMARY KEY, a INTEGER, extra TEXT)',
  3: 'CREATE TABLE b (id INTEGER PRIMARY KEY, a INTEGER, extra TEXT)',
});

const List<SqlEngineMigration> migs = <SqlEngineMigration>[
  SqlEngineMigration(
    version: 2,
    up: 'ALTER TABLE a ADD COLUMN extra TEXT;',
    down: 'ALTER TABLE a DROP COLUMN extra;',
    description: 'a v2',
  ),
  SqlEngineMigration(
    version: 2,
    up: 'ALTER TABLE b ADD COLUMN extra TEXT;',
    down: 'ALTER TABLE b DROP COLUMN extra;',
    description: 'b v2',
  ),
  SqlEngineMigration(
    version: 3,
    up: 'ALTER TABLE a ADD COLUMN more TEXT;',
    down: 'ALTER TABLE a DROP COLUMN more;',
    description: 'a v3',
  ),
];

SqlEngineDatabase make(
  String path,
  int version, {
  List<SqlEngineMigration> migrations = migs,
}) => SqlEngineDatabase(
  dbPath: path,
  version: version,
  enableLog: false,
  migrations: migrations,
)..registerTable(<dynamic>[a, b]);

Future<List<String>> cols(SqlEngineDatabase db, String t) async =>
    (await db.queryRaw(
      'PRAGMA table_info($t)',
    )).map((Map<String, dynamic> r) => r['name'] as String).toList();

void main() {
  late Directory dir;
  late String path;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('se_mig');
    path = '${dir.path}/m.db';
  });
  tearDown(() async => dir.delete(recursive: true));

  test(
    'fresh install at latest version creates schema + seed + index',
    () async {
      final SqlEngineDatabase db = make(path, 3);
      await db.open();
      expect(await cols(db, 'a'), contains('more'));
      expect(await db.count('a'), 1, reason: 'seed data');
      expect(
        await db.queryRaw(
          "SELECT name FROM sqlite_master WHERE name = 'idx_a_a'",
        ),
        hasLength(1),
      );
      expect(db.database.userVersion, 3);
      expect(await db.validateSchema(), isEmpty);
      await db.close();
    },
  );

  for (final List<int> p in <List<int>>[
    <int>[1, 2],
    <int>[1, 3],
    <int>[2, 3],
  ]) {
    test(
      'upgrade path v${p[0]} -> v${p[1]} (multi-table, same version)',
      () async {
        SqlEngineDatabase db = make(path, p[0]);
        await db.open();
        await db.close();
        db = make(path, p[1]);
        await db.open();
        expect(db.database.userVersion, p[1]);
        expect(await cols(db, 'a'), contains('extra'));
        expect(
          await cols(db, 'b'),
          contains('extra'),
          reason: 'every table migration of the version must run',
        );
        expect(
          await cols(db, 'a'),
          p[1] == 3 ? contains('more') : isNot(contains('more')),
        );
        final List<Map<String, dynamic>> hist = await db.queryRaw(
          'SELECT version, description FROM _migrations ORDER BY version',
        );
        expect(hist.last['version'], p[1]);
        await db.close();
      },
    );
  }

  test('reopen at same version is a no-op', () async {
    final SqlEngineDatabase db = make(path, 2);
    await db.open();
    await db.close();
    final SqlEngineDatabase again = make(path, 2);
    await again.open();
    expect(await again.count('a'), 1);
    await again.close();
  });

  test('partial failure rolls everything back', () async {
    SqlEngineDatabase db = make(path, 1);
    await db.open();
    await db.close();
    final List<SqlEngineMigration> broken = <SqlEngineMigration>[
      migs[0],
      const SqlEngineMigration(
        version: 2,
        up: 'ALTER TABLE nope ADD COLUMN x TEXT;',
        down: '',
        description: 'broken',
      ),
    ];
    db = make(path, 2, migrations: broken);
    await expectLater(db.open(), throwsA(isA<SqlMigrationException>()));
    expect(db.isOpen, isFalse);
    // reopen at v1: schema untouched, version unchanged
    db = make(path, 1);
    await db.open();
    expect(db.database.userVersion, 1);
    expect(await cols(db, 'a'), isNot(contains('extra')));
    await db.close();
  });

  test('missing migration is reported', () async {
    SqlEngineDatabase db = make(path, 1);
    await db.open();
    await db.close();
    db = make(path, 2, migrations: const <SqlEngineMigration>[]);
    await expectLater(
      db.open(),
      throwsA(
        isA<SqlMigrationException>().having(
          (SqlMigrationException e) => e.message,
          'message',
          contains('Missing migration'),
        ),
      ),
    );
  });

  test('downgrade protection', () async {
    SqlEngineDatabase db = make(path, 3);
    await db.open();
    await db.close();
    db = make(path, 2);
    await expectLater(db.open(), throwsA(isA<SqlMigrationException>()));
    expect(db.isOpen, isFalse);
    // data intact
    db = make(path, 3);
    await db.open();
    expect(db.database.userVersion, 3);
    await db.close();
  });

  test('legacy database without _migrations table can be upgraded', () async {
    SqlEngineDatabase db = make(path, 1);
    await db.open();
    await db.executeScript('DROP TABLE _migrations');
    await db.close();
    db = make(path, 2);
    await db.open();
    expect(await db.count('_migrations'), 1);
    await db.close();
  });

  test('rollbackToVersion runs down scripts and marks history', () async {
    final SqlEngineDatabase db = make(path, 3);
    await db.open();
    await db.rollbackToVersion(1);
    expect(db.database.userVersion, 1);
    expect(await cols(db, 'a'), isNot(contains('extra')));
    expect(await cols(db, 'b'), isNot(contains('extra')));
    final List<Map<String, dynamic>> rolled = await db.queryRaw(
      'SELECT version FROM _migrations WHERE rolled_back_at IS NOT NULL',
    );
    expect(rolled, isEmpty, reason: 'fresh install has only the v0 row');
    await db.close();
  });

  test('rollback marks applied versions, validates args, is atomic', () async {
    SqlEngineDatabase db = make(path, 1);
    await db.open();
    await db.close();
    db = make(path, 3);
    await db.open();
    await expectLater(db.rollbackToVersion(3), throwsArgumentError);
    await expectLater(db.rollbackToVersion(-1), throwsArgumentError);
    await db.rollbackToVersion(2);
    expect(await cols(db, 'a'), isNot(contains('more')));
    final List<Map<String, dynamic>> rolled = await db.queryRaw(
      'SELECT version FROM _migrations WHERE rolled_back_at IS NOT NULL',
    );
    expect(rolled.single['version'], 3);
    await db.close();

    // missing down script -> error and nothing changes
    db = SqlEngineDatabase(
      dbPath: path,
      version: 2,
      enableLog: false,
      migrations: const <SqlEngineMigration>[],
    )..registerTable(<dynamic>[a, b]);
    await db.open();
    await expectLater(
      db.rollbackToVersion(1),
      throwsA(isA<SqlMigrationException>()),
    );
    expect(db.database.userVersion, 2);
    await db.close();

    db = make(path, 2);
    await db.open();
    await expectLater(
      SqlEngineDatabase(
        dbPath: path,
        version: 2,
        enableLog: false,
        migrations: const <SqlEngineMigration>[
          SqlEngineMigration(
            version: 2,
            up: '',
            down: 'BROKEN SQL',
            description: 'x',
          ),
        ],
      ).rollbackToVersion(1),
      throwsA(isA<SqlDatabaseClosedException>()),
    );
    await db.close();
  });

  test('failed creation leaves no half-created database', () async {
    final SqlEngineDatabase db = SqlEngineDatabase(
      dbPath: path,
      version: 1,
      enableLog: false,
    )..registerTable(<dynamic>[
      a,
      const TestTable('bad', <int, String>{1: 'CREATE TABLE ((('}),
    ]);
    await expectLater(db.open(), throwsA(isA<SqlEngineException>()));
    expect(db.isOpen, isFalse);
    final SqlEngineDatabase check = SqlEngineDatabase(
      dbPath: path,
      enableLog: false,
    );
    await check.open();
    expect(
      await check.queryRaw("SELECT name FROM sqlite_master WHERE name = 'a'"),
      isEmpty,
    );
    await check.close();
  });

  test('validateSchema reports drift', () async {
    final SqlEngineDatabase db = make(path, 2);
    await db.open();
    await db.executeScript(
      'ALTER TABLE a ADD COLUMN rogue TEXT; DROP TABLE b;',
    );
    final List<String> problems = await db.validateSchema();
    expect(problems.any((String p) => p.contains('rogue')), isTrue);
    expect(
      problems.any((String p) => p.contains('Table b is missing')),
      isTrue,
    );
    await db.executeScript('ALTER TABLE a DROP COLUMN extra');
    expect(
      (await db.validateSchema()).any(
        (String p) => p.contains('a.extra is missing'),
      ),
      isTrue,
    );
    await db.close();
  });

  test('journal mode is re-applied on every open', () async {
    SqlEngineDatabase db = SqlEngineDatabase(
      dbPath: path,
      enableLog: false,
      mode: JournalMode.delete,
    );
    await db.open();
    await db.close();
    db = SqlEngineDatabase(
      dbPath: path,
      enableLog: false,
      mode: JournalMode.wal,
    );
    await db.open();
    expect(
      (await db.queryRaw('PRAGMA journal_mode')).first.values.first,
      'wal',
    );
    await db.close();
  });
}
