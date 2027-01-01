import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';
import 'package:sql_engine/src/generators/generate_migration_code.dart';
import 'package:sql_engine/src/generators/generate_migrations.dart';

import 'models/task.dart';

const SqlColumn id = SqlColumn(
  name: 'id',
  type: SqlType.integer,
  primaryKey: true,
  nullable: false,
);
SqlColumn text(String name, {String? renamedFrom}) =>
    SqlColumn(name: name, type: SqlType.text, renamedFrom: renamedFrom);

List<SqlEngineMigration> diff(
  List<List<SqlColumn>> versions, {
  void Function(String)? onWarning,
}) => generateMigrations('t', <SqlSchema>[
  for (int i = 0; i < versions.length; i++)
    SqlSchema(version: i + 1, columns: versions[i]),
], onWarning: onWarning);

Matcher throwsUnsafe(String message) => throwsA(
  isA<UnsafeMigrationException>().having(
    (UnsafeMigrationException e) => e.message,
    'message',
    contains(message),
  ),
);

void main() {
  late Directory dir;
  late String path;

  SqlEngineDatabase tasks(int version) => SqlEngineDatabase(
    dbPath: path,
    version: version,
    enableLog: false,
    migrations: TaskTable.migrations,
  )..registerTable(<SqlEngineTable>[const TaskTable()]);

  /// A database created by version 1 of an app, without the (v3) index.
  Future<void> createV1({String extra = ''}) async {
    final SqlEngineDatabase db = SqlEngineDatabase(
      dbPath: path,
      enableLog: false,
    );
    await db.open();
    await db.executeScript('''
      ${const TaskTable().createSqlFor(1)}
      CREATE INDEX idx_body ON tasks (body, title);
      CREATE INDEX idx_title ON tasks (title);
      INSERT INTO tasks (title, body, code) VALUES ('a', 'x', 'A'), ('b', 'y', 'B'), ('c', 'z', 'C');
      DELETE FROM tasks WHERE id = 3;
      $extra
    ''');
    await db.close();
  }

  Future<List<Object?>> names(SqlEngineDatabase db, String sql) async =>
      (await db.queryRaw(
        sql,
      )).map((Map<String, dynamic> r) => r['name']).toList();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sql_engine_removal');
    path = '${dir.path}/app.sqlite';
  });
  tearDown(() => dir.delete(recursive: true));

  group('upgrading a generated table', () {
    test('drops an indexed NOT NULL column and keeps the rest', () async {
      await createV1();
      final SqlEngineDatabase db = tasks(2);
      await db.open();
      expect(await names(db, 'PRAGMA table_info(tasks)'), <String>[
        'id',
        'title',
        'code',
      ]);
      expect(
        await names(db, 'PRAGMA index_list(tasks)'),
        contains('idx_title'),
      );
      await db.insertRow('tasks', <String, Object?>{'title': 'd', 'code': 'D'});
      expect(await db.count('tasks'), 3);
      await db.close();
    });

    test('rebuilds for a UNIQUE column, then renames and adds', () async {
      await createV1(
        extra: '''
          CREATE TABLE notes (id INTEGER PRIMARY KEY,
            task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE);
          INSERT INTO notes VALUES (1, 1), (2, 2);
          CREATE TABLE log (n INTEGER);
          CREATE TRIGGER on_task AFTER INSERT ON tasks BEGIN
            INSERT INTO log VALUES (new.id); END;
          CREATE VIEW titles AS SELECT title FROM tasks;
        ''',
      );
      final SqlEngineDatabase db = tasks(3);
      await db.open();

      final List<Task> rows = await db.findAllTasks();
      expect(rows.map((Task t) => t.name), <String>['a', 'b']);
      expect(rows.map((Task t) => t.priority), <int>[0, 0]);
      expect(await db.validateSchema(), isEmpty);
      expect(await db.count('notes'), 2, reason: 'no cascade');
      expect(await names(db, 'PRAGMA index_list(tasks)'), <String>[
        'idx_title',
      ]);

      expect(
        await TaskCrudHelpers.insert(db, name: 'd', priority: 1),
        4,
        reason: 'the id of the deleted row is not reused',
      );
      expect(await db.query('log'), <Map<String, Object?>>[
        <String, Object?>{'n': 4},
      ]);
      expect(await db.count('titles'), 3);

      // Foreign keys are enforced again and still point at the table.
      await db.deleteTaskById(1);
      expect(await db.count('notes'), 1);
      await expectLater(
        db.insertRow('notes', <String, Object?>{'id': 9, 'task_id': 99}),
        throwsA(isA<SqlConstraintException>()),
      );
      expect(
        (await db.queryRaw('PRAGMA legacy_alter_table')).single.values.single,
        0,
      );
      await db.close();
    });

    test('a failed rebuild changes nothing', () async {
      await createV1();
      final SqlEngineDatabase db = SqlEngineDatabase(
        dbPath: path,
        version: 3,
        enableLog: false,
        migrations: <SqlEngineMigration>[
          ...TaskTable.migrations,
          const SqlEngineMigration(
            version: 3,
            up: 'ALTER TABLE nope ADD COLUMN x TEXT;',
            down: '',
            description: 'broken',
          ),
        ],
      );
      await expectLater(db.open(), throwsA(isA<SqlMigrationException>()));
      final SqlEngineDatabase v1 = tasks(1);
      await v1.open();
      expect(await names(v1, 'PRAGMA table_info(tasks)'), contains('body'));
      expect(await v1.count('tasks'), 2);
      await v1.close();
    });

    test('a rebuild that would orphan rows is rolled back', () async {
      await createV1(
        extra: '''
          CREATE TABLE notes (id INTEGER PRIMARY KEY,
            task_id INTEGER NOT NULL REFERENCES tasks(id));
          INSERT INTO notes VALUES (1, 1);
        ''',
      );
      final SqlEngineDatabase db = SqlEngineDatabase(
        dbPath: path,
        version: 3,
        enableLog: false,
        migrations: <SqlEngineMigration>[
          ...TaskTable.migrations,
          const SqlEngineMigration(
            version: 3,
            up: 'DELETE FROM tasks WHERE id = 1;',
            down: '',
            description: 'orphan',
          ),
        ],
      );
      await expectLater(
        db.open(),
        throwsA(
          isA<SqlMigrationException>().having(
            (SqlMigrationException e) => e.message,
            'message',
            contains('foreign keys'),
          ),
        ),
      );
    });

    test('is skipped when the column is already gone', () async {
      await createV1();
      SqlEngineDatabase db = tasks(1);
      await db.open();
      await db.executeScript(
        'DROP INDEX idx_body; ALTER TABLE tasks DROP COLUMN body;',
      );
      await db.close();
      db = tasks(2);
      await db.open();
      expect(await db.count('tasks'), 2);
      await db.close();
    });

    test('a fresh install has the latest columns and index', () async {
      final SqlEngineDatabase db = tasks(3);
      await db.open();
      expect(await TaskCrudHelpers.insert(db, name: 'x', priority: 2), 1);
      expect(
        await TaskCrudHelpers.insert(db, id: 7, name: 'y', priority: 2),
        7,
      );
      expect(await names(db, 'PRAGMA index_list(tasks)'), <String>[
        'idx_tasks_name',
      ]);
      await db.close();
    });
  });

  group('generateMigrations', () {
    test('rejects changes it cannot apply to existing rows', () {
      expect(
        () => diff(<List<SqlColumn>>[
          <SqlColumn>[id],
          <SqlColumn>[
            id,
            const SqlColumn(name: 'n', type: SqlType.text, nullable: false),
          ],
        ]),
        throwsUnsafe('defaultValue'),
      );
      expect(
        () => diff(<List<SqlColumn>>[
          <SqlColumn>[id, text('a')],
          <SqlColumn>[text('a')],
        ]),
        throwsUnsafe('primary key'),
      );
      expect(
        () => diff(<List<SqlColumn>>[
          <SqlColumn>[text('a')],
          <SqlColumn>[text('b')],
        ]),
        throwsUnsafe('every existing column'),
      );
    });

    test('warns when a removal looks like a forgotten rename', () {
      final List<String> warnings = <String>[];
      diff(<List<SqlColumn>>[
        <SqlColumn>[id, text('a')],
        <SqlColumn>[id, text('b')],
      ], onWarning: warnings.add);
      expect(warnings.single, contains("renamedFrom: 'a'"));

      warnings.clear();
      diff(<List<SqlColumn>>[
        <SqlColumn>[id, text('a')],
        <SqlColumn>[id, text('b', renamedFrom: 'a')],
        <SqlColumn>[id],
      ], onWarning: warnings.add);
      expect(warnings, isEmpty);
    });

    test('a renamedFrom left in later versions is not applied again', () {
      final List<SqlEngineMigration> m = diff(<List<SqlColumn>>[
        <SqlColumn>[id, text('a')],
        <SqlColumn>[id, text('b', renamedFrom: 'a')],
        <SqlColumn>[id, text('b', renamedFrom: 'a'), text('a')],
        <SqlColumn>[id, text('b', renamedFrom: 'a')],
      ]);
      expect(m.map((SqlEngineMigration e) => e.up), <String>[
        'ALTER TABLE "t" RENAME COLUMN "a" TO "b";',
        'ALTER TABLE "t" ADD COLUMN "a" text;',
        'ALTER TABLE "t" DROP COLUMN "a";',
      ]);
    });

    test('a rename can take the name of a removed column', () {
      expect(
        diff(<List<SqlColumn>>[
          <SqlColumn>[id, text('a'), text('b')],
          <SqlColumn>[id, text('a', renamedFrom: 'b')],
        ]).map((SqlEngineMigration e) => e.up),
        <String>[
          'ALTER TABLE "t" DROP COLUMN "a";',
          'ALTER TABLE "t" RENAME COLUMN "b" TO "a";',
        ],
      );
    });

    test('generated code escapes names', () {
      expect(
        generateMigrationCode(const <SqlEngineMigration>[
          SqlEngineMigration(
            version: 2,
            up: '',
            down: '',
            description: '',
            table: r"a$'\",
            removedColumns: <String>['b'],
          ),
        ]),
        contains(r"table: 'a\$\'\\'"),
      );
    });
  });
}
