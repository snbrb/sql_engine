import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';
import 'package:sql_engine/src/drivers/sqlite_driver_factory_stub.dart' as stub;
import 'package:sql_engine/src/drivers/unsupported_sqlite_driver_factory.dart';
import 'package:sql_engine/src/generators/generate_app_database_class.dart';
import 'package:sql_engine/src/generators/generate_migration_code.dart';
import 'package:sql_engine/src/generators/generate_model_crud_helpers.dart';
import 'package:sql_engine/src/generators/generate_sql_engine_table_class.dart';
import 'package:sql_engine/src/utils/db_utils_stub.dart' as utils_stub;

void main() {
  test('app database class forwards runtime options', () {
    final String src = generateAppDatabaseClass(
      dbClassName: 'App',
      version: 4,
      tableList: 'ATable()',
      migrationList: '...ATable.migrations',
    );
    expect(src, contains('class \$App extends SqlEngineDatabase'));
    expect(src, contains('version: 4'));
    for (final String opt in <String>[
      'foreignKeys',
      'busyTimeout',
      'pragmas',
      'onQuery',
      'onSlowQuery',
      'slowQueryThreshold',
      'enableLog',
    ]) {
      expect(src, contains('$opt: $opt'));
    }
  });

  test('migration code embeds up/down as raw strings', () {
    final String src = generateMigrationCode(<SqlEngineMigration>[
      const SqlEngineMigration(
        version: 2,
        up: 'ALTER TABLE t ADD COLUMN x TEXT;',
        down: '-- none',
        description: 'd',
      ),
    ]);
    expect(src, contains('version: 2'));
    expect(src, contains('ALTER TABLE t ADD COLUMN x TEXT;'));
    expect(generateMigrationCode(const <SqlEngineMigration>[]), isEmpty);
  });

  test('CrudHelpers delegate to the extension methods', () {
    final String src = generateModelCrudHelpers(
      className: 'Foo',
      tableName: 'foo',
      columns: const <SqlColumn>[
        SqlColumn(
          name: 'id',
          type: SqlType.integer,
          primaryKey: true,
          nullable: false,
        ),
        SqlColumn(name: 'note', type: SqlType.text),
      ],
    );
    expect(src, contains('class FooCrudHelpers'));
    expect(src, contains('static Future<int> insert('));
    expect(src, contains('db.restoreFooById(id)'));
    expect(src, contains('db.findFoosBy('));
    expect(src, contains('db.countFoos('));
    expect(src, isNot(contains('WHERE id = ?')));
  });

  test('table class contains columnNames, history, seeds and migrations', () {
    const List<SqlColumn> cols = <SqlColumn>[
      SqlColumn(
        name: 'id',
        type: SqlType.integer,
        primaryKey: true,
        nullable: false,
      ),
      SqlColumn(name: 'deleted_at', type: SqlType.date),
    ];
    final String src = generateSqlEngineTableClass(
      originalClassName: 'Foo',
      tableName: 'foo',
      createTableSql: 'CREATE TABLE "foo" ()',
      migrations: const <SqlEngineMigration>[],
      columns: cols,
      schemas: const <SqlSchema>[
        SqlSchema(
          version: 1,
          columns: cols,
          seedData: <Map<String, dynamic>>[
            <String, dynamic>{'id': 1},
          ],
        ),
      ],
      createIndexes: <String>['CREATE INDEX "i" ON "foo" ("id");'],
      softDelete: true,
    );
    expect(src, contains("static const String tableNameConst = 'foo'"));
    expect(src, contains("'id', 'deleted_at'"));
    expect(src, contains('class FooTable extends SqlEngineTable'));
    expect(src, contains('extension FooCrud on SqlEngineDatabase'));
    expect(src, contains('extension FooBinary on Foo'));
    expect(src, contains('CREATE INDEX "i"'));
  });

  test('unsupported-platform drivers and utils throw', () {
    expect(
      () => UnsupportedSqliteDriverFactory().open('x'),
      throwsUnsupportedError,
    );
    expect(() => stub.createDriverFactory().open('x'), throwsUnsupportedError);
    expect(() => utils_stub.isNewDatabase('x'), throwsUnsupportedError);
    expect(() => utils_stub.deleteDatabaseFiles('x'), throwsUnsupportedError);
  });
}
