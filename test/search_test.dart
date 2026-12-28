import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';
import 'package:sql_engine/src/generators/generate_sql_engine_table_class.dart';
import 'package:sql_engine/src/search/search_sql.dart';

import 'models/product.dart';

/// `products` as it was before `@SqlSearchable` was added.
class PlainProductTable extends SqlEngineTable {
  const PlainProductTable() : super(tableName: 'products');

  @override
  Map<int, String> get createTableHistory =>
      const ProductTable().createTableHistory;
}

/// A hand-written table whose searchable columns grow with a migration.
class NoteTable extends SqlEngineTable {
  final SqlSearchable? config;
  const NoteTable(this.config) : super(tableName: 'note "book"');

  @override
  Map<int, String> get createTableHistory => <int, String>{
    1: 'CREATE TABLE "note ""book""" (id INTEGER PRIMARY KEY, title TEXT)',
    2: 'CREATE TABLE "note ""book""" (id INTEGER PRIMARY KEY, title TEXT, body TEXT)',
  };

  @override
  SqlSearchable? get searchable => config;
}

const SqlEngineMigration addBody = SqlEngineMigration(
  version: 2,
  up:
      'ALTER TABLE "note ""book""" ADD COLUMN body TEXT;'
      'UPDATE "note ""book""" SET body = \'migrated\';',
  down: 'ALTER TABLE "note ""book""" DROP COLUMN body;',
  description: 'add body',
);

class TextKeyTable extends SqlEngineTable {
  const TextKeyTable() : super(tableName: 'k');

  @override
  Map<int, String> get createTableHistory => <int, String>{
    1: 'CREATE TABLE k (id TEXT PRIMARY KEY, title TEXT)',
  };

  @override
  SqlSearchable get searchable =>
      const SqlSearchable(columns: <String>['title']);
}

/// Stands in for a SQLite build without FTS5.
class NoFtsDatabase extends SqlEngineDatabase {
  NoFtsDatabase() : super(enableLog: false);

  @override
  bool get fts5Supported => false;
}

SqlEngineDatabase database(
  List<SqlEngineTable> tables, {
  String path = ':memory:',
  int version = 1,
  List<SqlEngineMigration> migrations = const <SqlEngineMigration>[],
}) => SqlEngineDatabase(
  dbPath: path,
  version: version,
  migrations: migrations,
  enableLog: false,
)..registerTable(tables);

Product product(
  int id,
  String name, {
  String? description,
  double price = 10,
}) => Product(id: id, name: name, description: description, price: price);

/// FTS5 verifies an external-content index against the content table.
Future<void> expectIndexConsistent(SqlEngineDatabase db) => db.executeScript(
  'INSERT INTO products_fts (products_fts, rank) '
  "VALUES ('integrity-check', 1)",
);

Future<List<int?>> ids(
  SqlEngineDatabase db,
  String query, {
  SqlSearchMode mode = SqlSearchMode.keywords,
}) async => <int?>[
  for (final SqlSearchResult<Product> r in await db.searchProducts(
    query,
    mode: mode,
  ))
    r.model.id,
];

void main() {
  late SqlEngineDatabase db;

  setUp(() async {
    db = database(<SqlEngineTable>[const ProductTable()]);
    await db.open();
    await db.insertAllProducts(<Product>[
      product(1, 'Wireless Headphones', description: 'Noise cancelling'),
      product(2, 'USB Cable', description: 'For wireless headphones', price: 5),
      product(3, 'Wired Headset', description: 'Café edition', price: 30),
      product(4, 'Desk Lamp', description: null, price: 20),
    ]);
  });

  tearDown(() async => db.close());

  group('annotation validation', () {
    const List<SqlColumn> columns = <SqlColumn>[
      SqlColumn(name: 'id', type: SqlType.integer, primaryKey: true),
      SqlColumn(name: 'title', type: SqlType.text),
      SqlColumn(name: 'size', type: SqlType.integer),
    ];
    String? check(SqlSearchable s, [List<SqlColumn> c = columns]) =>
        searchableSchemaError(s, c);

    test('accepts a valid configuration', () {
      expect(
        check(
          const SqlSearchable(
            columns: <String>['title'],
            tokenizer: 'porter unicode61',
            prefix: <int>[2],
            weights: <String, double>{'title': 0},
          ),
        ),
        isNull,
      );
    });

    test('rejects bad columns, options and keys', () {
      const List<String> title = <String>['title'];
      final Map<SqlSearchable, String> cases = <SqlSearchable, String>{
        const SqlSearchable(columns: <String>[]): 'empty',
        const SqlSearchable(columns: <String>['nope']): 'does not exist',
        const SqlSearchable(columns: <String>['size']): 'SqlType.text',
        const SqlSearchable(columns: <String>['title', 'Title']): 'twice',
        const SqlSearchable(columns: <String>['rank']): 'reserved',
        const SqlSearchable(columns: <String>['a b']): 'letters',
        const SqlSearchable(columns: title, tokenizer: 'icu'): 'tokenizer',
        const SqlSearchable(columns: title, prefix: <int>[0]): 'prefix',
        const SqlSearchable(
              columns: title,
              weights: <String, double>{'size': 1},
            ):
            'not a searchable',
        const SqlSearchable(
              columns: title,
              weights: <String, double>{'title': -1},
            ):
            'finite',
      };
      cases.forEach((SqlSearchable s, String message) {
        expect(check(s), contains(message));
      });
      expect(
        check(const SqlSearchable(columns: title), const <SqlColumn>[
          SqlColumn(name: 'id', type: SqlType.text, primaryKey: true),
          SqlColumn(name: 'title', type: SqlType.text),
        ]),
        contains('integer primary key'),
      );
    });

    test('generated table describes the annotation', () {
      final SqlSearchable config = const ProductTable().searchable;
      expect(config.columns, <String>['name', 'description']);
      expect(config.prefix, <int>[2, 3]);
      expect(config.weights, <String, double>{'name': 10, 'description': 1});
      expect(const ProductTable().searchSoftDeleteColumn, 'deleted_at');
    });

    test('a non-integer key is rejected at open', () async {
      final SqlEngineDatabase bad = database(<SqlEngineTable>[
        const TextKeyTable(),
      ]);
      await expectLater(bad.open(), throwsA(isA<SqlSearchException>()));
      expect(bad.isOpen, isFalse);
    });
  });

  group('generated code', () {
    const List<SqlColumn> columns = <SqlColumn>[
      SqlColumn(name: 'key', type: SqlType.integer, primaryKey: true),
      SqlColumn(name: 'title', type: SqlType.text),
    ];
    String generate(SqlSearchable? searchable) => generateSqlEngineTableClass(
      originalClassName: 'Foo',
      tableName: 'foo',
      createTableSql: '',
      migrations: const <SqlEngineMigration>[],
      columns: columns,
      schemas: const <SqlSchema>[SqlSchema(version: 1, columns: columns)],
      searchable: searchable,
    );

    test('adds the table members, extension and CRUD helper', () {
      final String src = generate(
        const SqlSearchable(
          columns: <String>['title'],
          tokenizer: r"unicode61 tokenchars '$'",
        ),
      );
      expect(src, contains('searchFoos('));
      expect(
        src,
        contains('static Future<List<SqlSearchResult<Foo>>> search('),
      );
      expect(src, contains("String get searchRowIdColumn => 'key';"));
      // Quotes and dollars survive as a Dart literal.
      expect(src, contains(r"'unicode61 tokenchars \'\$\''"));
      expect(src, isNot(contains('searchSoftDeleteColumn')));
    });

    test('adds nothing without the annotation', () {
      expect(generate(null), isNot(contains('search')));
    });
  });

  group('schema', () {
    test('creates the FTS5 table, triggers and registry', () async {
      final List<Map<String, dynamic>> objects = await db.queryRaw(
        "SELECT name, sql FROM sqlite_master WHERE name LIKE 'products_fts%'",
      );
      expect(
        objects.map((Map<String, dynamic> r) => r['name']),
        containsAll(<String>[
          'products_fts',
          'products_fts_ai',
          'products_fts_ad',
          'products_fts_au',
        ]),
      );
      final String ddl =
          objects.firstWhere(
                (Map<String, dynamic> r) => r['name'] == 'products_fts',
              )['sql']
              as String;
      expect(ddl, contains("content='products'"));
      expect(ddl, contains("content_rowid='id'"));
      expect(ddl, contains("prefix='2 3'"));
      expect(await db.count('_sql_engine_search'), 1);
    });

    test('does not overwrite an index it did not create', () async {
      final Directory dir = await Directory.systemTemp.createTemp('se_fts');
      final String path = '${dir.path}/a.db';
      final SqlEngineDatabase first = database(<SqlEngineTable>[
        const PlainProductTable(),
      ], path: path);
      await first.open();
      first.createFTSTable(tableName: 'products_fts', columns: <String>['x']);
      await first.close();
      final SqlEngineDatabase second = database(<SqlEngineTable>[
        const ProductTable(),
      ], path: path);
      await expectLater(second.open(), throwsA(isA<SqlSearchException>()));
      await dir.delete(recursive: true);
    });
  });

  group('queries', () {
    test('keywords need every word, in any column', () async {
      expect(await ids(db, 'wireless headphones'), <int>[1, 2]);
      expect(await ids(db, 'headphones noise'), <int>[1]);
      expect(await ids(db, 'wireless lamp'), isEmpty);
    });

    test('prefix, phrase and diacritics', () async {
      expect(await ids(db, 'head'), isEmpty);
      expect(
        await ids(db, 'head', mode: SqlSearchMode.prefix),
        unorderedEquals(<int>[1, 2, 3]),
      );
      expect(
        await ids(db, 'wireless headphones', mode: SqlSearchMode.phrase),
        <int>[1, 2],
      );
      expect(
        await ids(db, 'headphones wireless', mode: SqlSearchMode.phrase),
        isEmpty,
      );
      expect(await ids(db, 'cafe'), <int>[3]);
    });

    test('advanced syntax is opt-in and reports syntax errors', () async {
      expect(await ids(db, 'lamp OR cable'), isEmpty);
      expect(
        await ids(db, 'lamp OR cable', mode: SqlSearchMode.advanced),
        unorderedEquals(<int>[2, 4]),
      );
      expect(
        await ids(db, 'name : headphones', mode: SqlSearchMode.advanced),
        <int>[1],
      );
      for (final String bad in <String>['"open', 'AND', 'price : 5', '(']) {
        await expectLater(
          db.searchProducts(bad, mode: SqlSearchMode.advanced),
          throwsA(isA<SqlSearchQueryException>()),
          reason: bad,
        );
      }
    });

    test('ranks by relevance and column weight', () async {
      final List<SqlSearchResult<Product>> hits = await db.searchProducts(
        'headphones',
      );
      expect(hits.models.map((Product p) => p.id), <int>[1, 2]);
      expect(hits.first.score, greaterThan(hits.last.score));

      // The same rows ranked with the weights the other way round.
      final SqlEngineDatabase other = database(<SqlEngineTable>[
        const NoteTable(
          SqlSearchable(
            columns: <String>['title', 'body'],
            weights: <String, double>{'body': 10},
          ),
        ),
      ], version: 2);
      await other.open();
      await other.insertAll('note "book"', <Map<String, Object?>>[
        <String, Object?>{'id': 1, 'title': 'apple', 'body': 'pear'},
        <String, Object?>{'id': 2, 'title': 'pear', 'body': 'apple'},
        <String, Object?>{'id': 3, 'title': 'plum', 'body': 'plum'},
      ]);
      final List<SqlSearchResult<Map<String, Object?>>> r = await other.search(
        'note "book"',
        'apple',
      );
      expect(
        r.map((SqlSearchResult<Map<String, Object?>> e) => e.model['id']),
        <int>[2, 1],
      );
      await other.close();
    });

    test('highlights and snippets', () async {
      final SqlSearchResult<Product> hit =
          (await db.searchProducts(
            'noise',
            highlight: const SqlHighlight(start: '[', end: ']'),
            snippet: const SqlSnippet(start: '*', end: '*', maxTokens: 4),
          )).single;
      expect(hit.highlights['description'], '[Noise] cancelling');
      expect(hit.highlights['name'], 'Wireless Headphones');
      expect(hit.snippets['description'], '*Noise* cancelling');

      final SqlSearchResult<Product> lamp =
          (await db.searchProducts(
            'lamp',
            highlight: const SqlHighlight(),
          )).single;
      expect(lamp.highlights.keys, <String>['name']);
    });

    test('pagination and Where filtering', () async {
      final List<SqlSearchResult<Product>> page2 = await db.searchProducts(
        'headphones',
        limit: 1,
        offset: 1,
      );
      expect(page2.models.single.id, 2);
      expect(await db.searchProducts('headphones', limit: 0), isEmpty);

      final List<SqlSearchResult<Product>> cheap = await db.searchProducts(
        'headphones',
        where: Where.lt('price', 8) | Where.eq('name', 'nothing'),
      );
      expect(cheap.models.single.id, 2);
      // A column that also exists in the FTS table is not ambiguous.
      final List<SqlSearchResult<Product>> named = await db.searchProducts(
        'headphones',
        where: Where.like('name', '%Cable%'),
      );
      expect(named.models.single.id, 2);
      expect(
        () => db.searchProducts('x', limit: -1),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => db.searchProducts('x', snippet: const SqlSnippet(maxTokens: 65)),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('generic search returns rows; CrudHelpers exposes it', () async {
      final List<SqlSearchResult<Map<String, Object?>>> rows = await db.search(
        'products',
        'lamp',
      );
      expect(rows.single.model['name'], 'Desk Lamp');
      expect(rows.single.model.keys, isNot(contains(startsWith('_se_'))));
      final List<SqlSearchResult<Product>> typed =
          await ProductCrudHelpers.search(db, 'lamp');
      expect(typed.models.single.price, 20);
    });

    test('empty, symbolic and hostile input is harmless', () async {
      for (final String q in <String>[
        '',
        '   ',
        '"',
        '*',
        '-',
        '()',
        '^ : + .',
        '\u0000',
      ]) {
        for (final SqlSearchMode mode in <SqlSearchMode>[
          SqlSearchMode.keywords,
          SqlSearchMode.prefix,
          SqlSearchMode.phrase,
        ]) {
          expect(await ids(db, q, mode: mode), isEmpty, reason: q);
        }
      }
      for (final String q in <String>[
        "'; DROP TABLE products; --",
        'headphones" OR "lamp',
        'name:lamp',
        'NEAR(lamp',
        'lamp AND',
        '100% 🎧 O\'Brien',
      ]) {
        for (final SqlSearchMode mode in <SqlSearchMode>[
          SqlSearchMode.keywords,
          SqlSearchMode.prefix,
          SqlSearchMode.phrase,
        ]) {
          await db.searchProducts(q, mode: mode);
        }
      }
      // A lone symbol does not hide the other words.
      expect(await ids(db, 'wireless - headphones'), <int>[1, 2]);
      expect(await db.count('products'), 4);
      await expectLater(
        db.search('products_fts', 'x'),
        throwsA(isA<SqlSearchException>()),
      );
    });
  });

  group('synchronisation', () {
    test('insert returns the row id despite the triggers', () async {
      expect(
        await db.insertProduct(const Product(name: 'Speaker', price: 1)),
        5,
      );
      expect(await ids(db, 'speaker'), <int>[5]);
    });

    test('update, delete and truncate', () async {
      await db.updateProduct(product(4, 'Floor Lamp'));
      expect(await ids(db, 'desk'), isEmpty);
      expect(await ids(db, 'floor'), <int>[4]);
      // Changing the primary key moves the entry.
      await db.updateWhere('products', <String, Object?>{
        'id': 40,
      }, Where.eq('id', 4));
      expect(await ids(db, 'floor'), <int>[40]);
      expect(
        await db.updateWhere('products', <String, Object?>{
          'price': 99,
        }, const Where.all()),
        4,
      );
      await db.deleteProductWhere('id', 1);
      expect(await ids(db, 'noise'), isEmpty);
      await expectIndexConsistent(db);
      await db.truncate('products');
      expect(await ids(db, 'lamp'), isEmpty);
      await expectIndexConsistent(db);
    });

    test('upsert and every replace path', () async {
      await db.upsertProduct(product(4, 'Reading Lamp'));
      await db.upsertProduct(product(9, 'Monitor'));
      expect(await ids(db, 'desk'), isEmpty);
      expect(await ids(db, 'reading'), <int>[4]);
      expect(await ids(db, 'monitor'), <int>[9]);

      await db.upsertAll(
        'products',
        <Map<String, Object?>>[product(9, 'Screen').toRow()],
        conflictColumns: <String>['id'],
      );
      expect(await ids(db, 'screen'), <int>[9]);

      // Replace by primary key, then by a different unique column.
      await db.insertRow(
        'products',
        product(9, 'Projector').toRow(),
        conflict: ConflictAlgorithm.replace,
      );
      await db.insertRow(
        'products',
        product(10, 'Projector').toRow(),
        conflict: ConflictAlgorithm.replace,
      );
      expect(await ids(db, 'screen'), isEmpty);
      expect(await ids(db, 'projector'), <int>[10]);
      await db.insertRow(
        'products',
        product(10, 'Ignored').toRow(),
        conflict: ConflictAlgorithm.ignore,
      );
      expect(await ids(db, 'ignored'), isEmpty);
      await expectIndexConsistent(db);
    });

    test('bulk insert, including a failing batch', () async {
      await db.insertAllProducts(<Product>[
        for (int i = 100; i < 600; i++) product(i, 'Widget $i'),
      ]);
      expect(await db.searchProducts('widget', limit: 1000), hasLength(500));
      await expectLater(
        db.insertAllProducts(<Product>[
          product(700, 'Gizmo'),
          product(1, 'Duplicate id'),
        ]),
        throwsA(isA<SqlConstraintException>()),
      );
      expect(await ids(db, 'gizmo'), isEmpty);
      await expectIndexConsistent(db);
    });

    test('transaction and savepoint rollback', () async {
      await expectLater(
        db.transaction(() async {
          await db.insertProduct(product(5, 'Ghost'));
          await db.deleteProductWhere('id', 4);
          throw StateError('abort');
        }),
        throwsA(isA<SqlEngineException>()),
      );
      expect(await ids(db, 'ghost'), isEmpty);
      expect(await ids(db, 'lamp'), <int>[4]);

      await db.transaction(() async {
        await db.insertProduct(product(6, 'Keeper'));
        await expectLater(
          db.transaction(() async {
            await db.insertProduct(product(7, 'Phantom'));
            throw StateError('abort');
          }),
          throwsA(isA<SqlEngineException>()),
        );
      });
      expect(await ids(db, 'keeper'), <int>[6]);
      expect(await ids(db, 'phantom'), isEmpty);
      await expectIndexConsistent(db);
    });

    test('soft delete, restore and purge', () async {
      await db.deleteProductById(1);
      expect(await ids(db, 'noise'), isEmpty);
      expect(
        (await db.searchProducts('noise', includeDeleted: true)).models,
        hasLength(1),
      );
      await db.restoreProductById(1);
      expect(await ids(db, 'noise'), <int>[1]);
      await db.deleteProductById(1);
      expect(await db.purgeDeleted('products'), 1);
      expect(await db.searchProducts('noise', includeDeleted: true), isEmpty);
      await expectIndexConsistent(db);
    });
  });

  group('further behaviour', () {
    test('every list element keeps its score and highlights on map', () async {
      final List<SqlSearchResult<Product>> hits = await db.searchProducts(
        'headphones',
        highlight: const SqlHighlight(),
        snippet: const SqlSnippet(),
      );
      final List<SqlSearchResult<String>> names = <SqlSearchResult<String>>[
        for (final SqlSearchResult<Product> h in hits)
          h.map((Product p) => p.name),
      ];
      expect(names.models.first, 'Wireless Headphones');
      expect(names.first.score, hits.first.score);
      expect(names.first.highlights, hits.first.highlights);
      expect(names.first.snippets, hits.first.snippets);
    });

    test('search after close throws the closed error', () async {
      await db.close();
      await expectLater(
        db.searchProducts('lamp'),
        throwsA(isA<SqlDatabaseClosedException>()),
      );
      await expectLater(
        db.rebuildSearchIndex('products'),
        throwsA(isA<SqlDatabaseClosedException>()),
      );
    });

    test('Where.inList above the inline limit filters matches', () async {
      final List<SqlSearchResult<Product>> hits = await db.searchProducts(
        'headphones',
        where: Where.inList('id', <int>[for (int i = 2; i < 700; i++) i]),
      );
      expect(hits.models.map((Product p) => p.id), <int>[2]);
    });

    test('search sees uncommitted rows inside its transaction', () async {
      await db.transaction(() async {
        await db.insertProduct(product(8, 'Turntable'));
        expect(await ids(db, 'turntable'), <int>[8]);
      });
    });

    test('a backup keeps a working index', () async {
      final Directory dir = await Directory.systemTemp.createTemp('se_backup');
      final String path = '${dir.path}/copy.db';
      await db.backupTo(path);
      final SqlEngineDatabase copy = database(<SqlEngineTable>[
        const ProductTable(),
      ], path: path);
      await copy.open();
      expect(await ids(copy, 'lamp'), <int>[4]);
      await expectIndexConsistent(copy);
      await copy.close();
      await dir.delete(recursive: true);
    });
  });

  group('unsupported SQLite', () {
    test('a searchable table fails to open with a typed error', () async {
      final SqlEngineDatabase no =
          NoFtsDatabase()
            ..registerTable(<SqlEngineTable>[const ProductTable()]);
      await expectLater(
        no.open(),
        throwsA(isA<SqlSearchUnsupportedException>()),
      );
      expect(no.isOpen, isFalse);
    });

    test('databases without search are unaffected', () async {
      final SqlEngineDatabase no =
          NoFtsDatabase()
            ..registerTable(<SqlEngineTable>[const PlainProductTable()]);
      await no.open();
      expect(
        (await no.queryRaw('PRAGMA recursive_triggers')).single.values.single,
        0,
      );
      await no.close();
    });
  });

  group('lifecycle on disk', () {
    late Directory dir;
    late String path;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('se_search');
      path = '${dir.path}/s.db';
    });
    tearDown(() async => dir.delete(recursive: true));

    Future<SqlEngineDatabase> open(
      SqlEngineTable table, {
      int version = 1,
      List<SqlEngineMigration> migrations = const <SqlEngineMigration>[],
    }) async {
      final SqlEngineDatabase d = database(
        <SqlEngineTable>[table],
        path: path,
        version: version,
        migrations: migrations,
      );
      await d.open();
      return d;
    }

    test('backfills existing rows, then reopens without rebuilding', () async {
      SqlEngineDatabase d = await open(const PlainProductTable());
      await d.insertProduct(product(1, 'Old Radio'));
      await d.close();

      d = await open(const ProductTable());
      expect((await d.searchProducts('radio')).models.single.id, 1);
      await d.close();

      final List<String> statements = <String>[];
      d = SqlEngineDatabase(
        dbPath: path,
        enableLog: false,
        onQuery: (SqlQueryEvent e) => statements.add(e.sql),
      )..registerTable(<SqlEngineTable>[const ProductTable()]);
      await d.open();
      final int version =
          (await d.queryRaw('PRAGMA schema_version')).single.values.single
              as int;
      expect((await d.searchProducts('radio')).models, hasLength(1));
      await d.close();
      await d.open();
      expect(
        (await d.queryRaw('PRAGMA schema_version')).single.values.single,
        version,
      );
      expect(await d.count('products'), 1);
      await d.close();
    });

    test('removing the annotation removes the index', () async {
      SqlEngineDatabase d = await open(const ProductTable());
      await d.insertProduct(product(1, 'Radio'));
      await d.close();
      d = await open(const PlainProductTable());
      expect(
        await d.queryRaw(
          "SELECT name FROM sqlite_master WHERE name LIKE 'products_fts%'",
        ),
        isEmpty,
      );
      await d.close();
      d = await open(const ProductTable());
      expect((await d.searchProducts('radio')).models, hasLength(1));
      await d.close();
    });

    test('migrations and rollback rebuild the index', () async {
      SqlEngineDatabase d = await open(
        const NoteTable(SqlSearchable(columns: <String>['title'])),
      );
      await d.insertRow('note "book"', <String, Object?>{'title': 'first'});
      await d.close();

      d = await open(
        const NoteTable(SqlSearchable(columns: <String>['title', 'body'])),
        version: 2,
        migrations: <SqlEngineMigration>[addBody],
      );
      expect(await d.search('note "book"', 'migrated'), hasLength(1));
      // DROP COLUMN would fail while a trigger still referenced the column.
      await d.rollbackToVersion(1);
      await expectLater(
        d.search('note "book"', 'first'),
        throwsA(isA<SqlEngineException>()),
      );
      await d.close();
    });

    test('changing the tokenizer rebuilds the index', () async {
      const NoteTable words = NoteTable(
        SqlSearchable(columns: <String>['title']),
      );
      SqlEngineDatabase d = await open(words);
      await d.insertRow('note "book"', <String, Object?>{'title': 'keyboard'});
      expect(await d.search('note "book"', 'board'), isEmpty);
      await d.close();
      d = await open(
        const NoteTable(
          SqlSearchable(columns: <String>['title'], tokenizer: 'trigram'),
        ),
      );
      expect(await d.search('note "book"', 'board'), hasLength(1));
      await d.close();
    });

    test('a searchable column without a migration fails clearly', () async {
      final SqlEngineDatabase d = await open(const NoteTable(null));
      await d.close();
      await expectLater(
        open(const NoteTable(SqlSearchable(columns: <String>['body']))),
        throwsA(isA<SqlSearchException>()),
      );
    });

    test('rebuildSearchIndex repairs writes that bypassed triggers', () async {
      final SqlEngineDatabase d = await open(const ProductTable());
      await d.insertProduct(product(1, 'Radio'));
      await d.executeScript(
        'DROP TRIGGER products_fts_au;'
        "UPDATE products SET name = 'Stereo'",
      );
      await d.rebuildSearchIndex('products');
      expect((await d.searchProducts('stereo')).models, hasLength(1));
      await d.close();
    });
  });
}
