import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';
import 'package:sql_engine/src/generators/extract_sql_create_table_query.dart';
import 'package:sql_engine/src/generators/generate_binary_serializer.dart';
import 'package:sql_engine/src/generators/generate_crud_methods.dart';
import 'package:sql_engine/src/generators/generate_index_statement.dart';
import 'package:sql_engine/src/generators/generate_mapper_extension.dart';
import 'package:sql_engine/src/generators/generate_migrations.dart';
import 'package:sql_engine/src/generators/generate_seed_data.dart';
import 'package:sql_engine/src/utils/string_utils.dart';

const List<SqlColumn> cols = <SqlColumn>[
  SqlColumn(
    name: 'id',
    type: SqlType.integer,
    primaryKey: true,
    autoincrement: true,
    nullable: false,
  ),
  SqlColumn(name: 'user_name', type: SqlType.text, nullable: false),
  SqlColumn(name: 'is_active', type: SqlType.boolean, nullable: false),
  SqlColumn(name: 'ratio', type: SqlType.real),
  SqlColumn(name: 'born', type: SqlType.date, nullable: false),
  SqlColumn(name: 'photo', type: SqlType.blob),
];

void main() {
  group('DDL', () {
    test('quotes identifiers and renders constraints', () {
      final String sql = extractSqlCreateTableQuery(
        'order',
        const SqlSchema(
          version: 1,
          columns: <SqlColumn>[
            SqlColumn(
              name: 'id',
              type: SqlType.integer,
              primaryKey: true,
              autoincrement: true,
              nullable: false,
            ),
            SqlColumn(
              name: 'group',
              type: SqlType.text,
              unique: true,
              defaultValue: "it's",
            ),
            SqlColumn(
              name: 'owner',
              type: SqlType.integer,
              references: 'users',
              referenceColumn: 'id',
            ),
            SqlColumn(name: 'flag', type: SqlType.boolean, defaultValue: true),
            SqlColumn(name: 'n', type: SqlType.real, defaultValue: 1.5),
          ],
        ),
      );
      expect(sql, contains('CREATE TABLE "order"'));
      expect(sql, contains('"id" integer PRIMARY KEY AUTOINCREMENT NOT NULL'));
      expect(sql, contains('"group" text UNIQUE DEFAULT \'it\'\'s\''));
      expect(sql, contains('REFERENCES "users"("id")'));
      expect(sql, contains('DEFAULT 1'));
      expect(sql, contains('DEFAULT 1.5'));
      expect(formatSqlDefault(null), 'NULL');
      expect(formatSqlDefault(DateTime.utc(2020)), contains('2020'));
    });

    test('generated DDL is accepted by SQLite', () async {
      final SqlEngineDatabase db = SqlEngineDatabase(enableLog: false);
      await db.open();
      await db.executeScript(
        extractSqlCreateTableQuery(
          'select',
          const SqlSchema(version: 1, columns: cols),
        ),
      );
      await db.executeScript(
        generateIndexStatements('select', const <SqlIndex>[
          SqlIndex(name: 'index', columns: <String>['user_name', 'born']),
        ]).join('\n'),
      );
      await db.close();
    });

    test('index statements', () {
      expect(
        generateIndexStatements('t', const <SqlIndex>[
          SqlIndex(name: 'i', columns: <String>['a', 'b']),
        ]),
        <String>['CREATE INDEX "i" ON "t" ("a", "b");'],
      );
    });
  });

  group('mapper / CRUD generation', () {
    test('mapper uses SqlCodec and handles non-null bool/date', () {
      final String src = generateMapperExtension('Foo', cols);
      expect(
        src,
        contains("isActive: SqlCodec.toBool(row['is_active']) ?? false"),
      );
      expect(src, contains("'is_active': SqlCodec.fromBool(isActive)"));
      expect(
        src,
        contains(
          "born: SqlCodec.toDate(row['born']) ?? DateTime.fromMillisecondsSinceEpoch(0)",
        ),
      );
      expect(src, contains("ratio: (row['ratio'] as num?)?.toDouble()"));
      expect(src, contains("photo: row['photo'] as List<int>?"));
      expect(src, contains("userName: row['user_name'] as String"));
      expect(src, isNot(contains('== true ? 1 : null')));
    });

    test('CRUD: bound params, quoted identifiers, allow-list, soft delete', () {
      final String soft = generateCrudMethods(
        originalClassName: 'Foo',
        tableName: 'foo',
        columns: cols,
        softDelete: true,
      );
      expect(
        soft,
        contains('UPDATE "foo" SET "deleted_at" = ? WHERE "id" = ?'),
      );
      expect(soft, contains('DateTime.now().millisecondsSinceEpoch'));
      expect(soft, isNot(contains('CURRENT_TIMESTAMP')));
      expect(soft, contains('FooTable.columnNames.contains(field)'));
      expect(soft, contains('quoteIdentifier(field)'));
      expect(soft, isNot(contains(r'WHERE $field')));
      expect(soft, contains('"deleted_at" IS NULL'));
      expect(soft, contains('SqlCodec.fromBool(entity.isActive)'));
      expect(soft, contains('SqlCodec.fromDate(entity.born)'));

      final String hard = generateCrudMethods(
        originalClassName: 'Foo',
        tableName: 'foo',
        columns: cols,
        softDelete: false,
      );
      expect(hard, contains('DELETE FROM "foo" WHERE "id" = ?'));
      expect(hard, isNot(contains('includeDeleted ?')));
    });

    test('pk-only table upserts with DO NOTHING', () {
      final String src = generateCrudMethods(
        originalClassName: 'K',
        tableName: 'k',
        columns: const <SqlColumn>[
          SqlColumn(
            name: 'id',
            type: SqlType.integer,
            primaryKey: true,
            nullable: false,
          ),
        ],
        softDelete: false,
      );
      expect(src, contains('DO NOTHING'));
    });

    test('binary serializer decodes through offset-aware view', () {
      final String src = generateBinarySerializer('Foo', cols);
      expect(
        src,
        contains('asByteData(input.offsetInBytes, input.lengthInBytes)'),
      );
    });
  });

  group('migrations', () {
    SqlSchema s(int v, List<SqlColumn> c) => SqlSchema(version: v, columns: c);

    test('add / rename / remove / no-change', () {
      final List<SqlEngineMigration> m = generateMigrations('t', <SqlSchema>[
        s(1, const <SqlColumn>[
          SqlColumn(name: 'id', type: SqlType.integer),
          SqlColumn(name: 'old', type: SqlType.text),
          SqlColumn(name: 'gone', type: SqlType.text),
        ]),
        s(2, const <SqlColumn>[
          SqlColumn(name: 'id', type: SqlType.integer),
          SqlColumn(name: 'neu', type: SqlType.text, renamedFrom: 'old'),
          SqlColumn(
            name: 'added',
            type: SqlType.integer,
            nullable: false,
            defaultValue: 0,
          ),
          SqlColumn(name: 'bad', type: SqlType.integer, nullable: false),
        ]),
        s(3, const <SqlColumn>[
          SqlColumn(name: 'id', type: SqlType.integer),
          SqlColumn(name: 'neu', type: SqlType.text),
          SqlColumn(
            name: 'added',
            type: SqlType.integer,
            nullable: false,
            defaultValue: 0,
          ),
          SqlColumn(name: 'bad', type: SqlType.integer, nullable: false),
        ]),
      ]);
      expect(m.map((SqlEngineMigration e) => e.version), <int>[2, 3]);
      expect(m[0].up, contains('RENAME COLUMN "old" TO "neu"'));
      expect(
        m[0].up,
        contains('ADD COLUMN "added" integer NOT NULL DEFAULT 0'),
      );
      expect(
        m[0].up,
        contains('WARNING: Cannot add NOT NULL column without default'),
      );
      expect(m[0].up, contains('Column "gone" removed'));
      expect(m[1].up, contains('No changes from v2 to v3'));
      expect(m[0].description, contains('version 2'));
    });

    test('generated migrations execute on SQLite', () async {
      final List<SqlEngineMigration> m = generateMigrations('t', <SqlSchema>[
        s(1, const <SqlColumn>[
          SqlColumn(name: 'id', type: SqlType.integer),
          SqlColumn(name: 'old', type: SqlType.text),
        ]),
        s(2, const <SqlColumn>[
          SqlColumn(name: 'id', type: SqlType.integer),
          SqlColumn(name: 'neu', type: SqlType.text, renamedFrom: 'old'),
          SqlColumn(name: 'x', type: SqlType.integer, defaultValue: 3),
        ]),
      ]);
      final SqlEngineDatabase db = SqlEngineDatabase(enableLog: false);
      await db.open();
      await db.executeScript('CREATE TABLE t (id INTEGER, old TEXT)');
      await db.executeScript(m.single.up);
      expect(
        (await db.queryRaw(
          'PRAGMA table_info(t)',
        )).map((Map<String, dynamic> r) => r['name']),
        <String>['id', 'neu', 'x'],
      );
      await db.close();
    });
  });

  group('misc generator helpers', () {
    test('snakeToCamel and type inference', () {
      expect(StringUtils.snakeToCamel('a_b_c'), 'aBC');
      expect(StringUtils.snakeToCamel('abc'), 'abc');
      expect(cols.map(StringUtils.inferDartType), <String>[
        'int',
        'String',
        'bool',
        'double',
        'DateTime',
        'List<int>',
      ]);
    });

    test('seed data literal', () {
      final String src = generateSeedData(<Map<String, Object?>>[
        <String, Object?>{'a': 1, 'b': "it's", 'c': null, 'd': true},
      ]);
      expect(src, contains("'a': 1"));
      expect(src, contains('null'));
    });

    test('SqlType parsing', () {
      expect(SqlType.fromAccessor('SqlType.date'), SqlType.date);
      expect(SqlType.fromName('real'), SqlType.real);
      expect(() => SqlType.fromName('nope'), throwsArgumentError);
      expect(SqlType.date.sqlName, 'DATE');
      expect(SqlType.integer.sqlName, 'integer');
      expect(JournalMode.wal.toString(), 'WAL');
    });

    test('SqlEngineTable.createSqlFor fails for unknown version', () {
      const SqlEngineTable t = _Plain();
      expect(() => t.createSqlFor(9), throwsArgumentError);
      expect(t.createTable, 'CREATE TABLE p(x)');
      expect(t.initialSeedData, isEmpty);
      expect(t.createIndexes, isEmpty);
    });
  });
}

class _Plain extends SqlEngineTable {
  const _Plain() : super(tableName: 'p');

  @override
  Map<int, String> get createTableHistory => <int, String>{
    1: 'CREATE TABLE p(x)',
  };
}
