// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'product.dart';

// **************************************************************************
// SqlEngineGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class ProductTable extends SqlEngineTable {
  const ProductTable() : super(tableName: 'products');

  /// The SQL table name.
  static const String tableNameConst = 'products';

  /// Every column of the latest schema (used to validate dynamic column names).
  static const List<String> columnNames = ['id', 'name', 'description'];

  @override
  Map<int, String> get createTableHistory => {
    1: r"""CREATE TABLE "products" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "name" text NOT NULL,
  "description" text NOT NULL
);
""",
  };

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  @override
  List<String> get createIndexes => [];

  @override
  String get createTable => r"""CREATE TABLE "products" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "name" text NOT NULL,
  "description" text NOT NULL
);
""";

  @override
  SqlSearchable get searchable => const SqlSearchable(
    columns: <String>['name', 'description'],
    prefix: <int>[2, 3],
    weights: <String, double>{'name': 10.0},
  );

  @override
  String get searchRowIdColumn => 'id';

  static List<SqlEngineMigration> get migrations => [];
}

extension ProductMapper on Product {
  static Product fromRow(Map<String, dynamic> row) {
    return Product(
      id: row['id'] as int,
      name: row['name'] as String,
      description: row['description'] as String,
    );
  }

  Map<String, Object?> toRow() {
    return {'id': id, 'name': name, 'description': description};
  }
}

extension ProductCrud on SqlEngineDatabase {
  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insertProduct(Product entity) async {
    return runSql<int>(
      'INSERT INTO "products" ("id", "name", "description") VALUES (?, ?, ?)',
      positionalParams: <dynamic>[entity.id, entity.name, entity.description],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAllProducts(List<Product> entities) => insertAll(
    ProductTable.tableNameConst,
    entities.map((e) => e.toRow()).toList(),
  );

  // DELETE ------------------------------------------------------------------
  /// Deletes the row with primary key [id].
  Future<int> deleteProductById(dynamic id) async => runSql<int>(
    'DELETE FROM "products" WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> deleteProductWhere(String field, dynamic value) async {
    if (!ProductTable.columnNames.contains(field)) {
      throw ArgumentError.value(field, 'field', 'Unknown column of products');
    }
    return runSql<int>(
      'DELETE FROM "products" WHERE ${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flushProducts() async => runSql<int>('DELETE FROM "products"');

  // RESTORE ------------------------------------------------------------------
  Future<int> restoreProductById(dynamic id) async => runSql<int>(
    'UPDATE "products" SET "deleted_at" = NULL WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  // UPDATE ------------------------------------------------------------------
  Future<void> updateProduct(Product entity) async {
    await runSql(
      'UPDATE "products" SET "name" = ?, "description" = ? WHERE "id" = ?',
      positionalParams: <dynamic>[entity.name, entity.description, entity.id],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsertProduct(Product entity) async {
    await runSql(
      'INSERT INTO "products" ("id", "name", "description") VALUES (?, ?, ?) '
      'ON CONFLICT("id") DO UPDATE SET "name" = ?, "description" = ?',
      positionalParams: <dynamic>[
        entity.id,
        entity.name,
        entity.description,
        entity.name,
        entity.description,
      ],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<Product>> findAllProducts({bool includeDeleted = false}) async {
    final String query = 'SELECT * FROM "products"';

    return runSql<List<Product>>(
      query,
      mapper: (rows) => rows.map(ProductMapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [findProductsBy] for a typed, always-bound alternative.
  Future<List<Product>> findProductsWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query = 'SELECT * FROM "products" WHERE $condition';

    return runSql<List<Product>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(ProductMapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<Product>> findProductsBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    final Where? scoped = where;
    final rows = await query(
      ProductTable.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(ProductMapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> countProducts({Where? where, bool includeDeleted = false}) {
    final Where? scoped = where;
    return count(ProductTable.tableNameConst, where: scoped);
  }
}

extension ProductSearch on SqlEngineDatabase {
  /// Full-text searches Products, most relevant first. See
  /// [SqlEngineDatabase.search].
  Future<List<SqlSearchResult<Product>>> searchProducts(
    String query, {
    int limit = 20,
    int offset = 0,
    Where? where,
    SqlSearchMode mode = SqlSearchMode.keywords,
    bool includeDeleted = false,
    SqlHighlight? highlight,
    SqlSnippet? snippet,
  }) async {
    final hits = await search(
      ProductTable.tableNameConst,
      query,
      limit: limit,
      offset: offset,
      where: where,
      mode: mode,
      includeDeleted: includeDeleted,
      highlight: highlight,
      snippet: snippet,
    );
    return hits.map((hit) => hit.map(ProductMapper.fromRow)).toList();
  }
}

class ProductCrudHelpers {
  static Future<int> insert(
    SqlEngineDatabase db, {
    required int id,
    required String name,
    required String description,
  }) async {
    return db.insertProduct(
      Product(id: id, name: name, description: description),
    );
  }

  static Future<void> update(
    SqlEngineDatabase db, {
    required int id,
    required String name,
    required String description,
  }) async {
    await db.updateProduct(
      Product(id: id, name: name, description: description),
    );
  }

  static Future<void> upsert(
    SqlEngineDatabase db, {
    required int id,
    required String name,
    required String description,
  }) async {
    await db.upsertProduct(
      Product(id: id, name: name, description: description),
    );
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.deleteProductById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.deleteProductById(id);
  }

  static Future<void> deleteWhere(
    SqlEngineDatabase db,
    String field,
    Object? value,
  ) async {
    await db.deleteProductWhere(field, value);
  }

  static Future<List<Product>> findAll(
    SqlEngineDatabase db, {
    bool includeDeleted = false,
  }) async {
    return await db.findAllProducts(includeDeleted: includeDeleted);
  }

  static Future<List<Product>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.findProductsWhere(
      condition,
      positionalParams,
      includeDeleted: includeDeleted,
    );
  }

  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restoreProductById(id);
  }

  static Future<List<Product>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.findProductsBy(
    where: where,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
    includeDeleted: includeDeleted,
  );

  static Future<int> count(
    SqlEngineDatabase db, {
    Where? where,
    bool includeDeleted = false,
  }) => db.countProducts(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(SqlEngineDatabase db, List<Product> entities) =>
      db.insertAllProducts(entities);

  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flushProducts();
  }

  static Future<List<SqlSearchResult<Product>>> search(
    SqlEngineDatabase db,
    String query, {
    int limit = 20,
    int offset = 0,
    Where? where,
    SqlSearchMode mode = SqlSearchMode.keywords,
    bool includeDeleted = false,
    SqlHighlight? highlight,
    SqlSnippet? snippet,
  }) => db.searchProducts(
    query,
    limit: limit,
    offset: offset,
    where: where,
    mode: mode,
    includeDeleted: includeDeleted,
    highlight: highlight,
    snippet: snippet,
  );
}

extension ProductBinary on Product {
  // ---- helpers -----------------------------------------------------------
  static Uint8List _i32(int v) {
    final b = ByteData(4)..setInt32(0, v, Endian.little);
    return b.buffer.asUint8List();
  }

  static Uint8List _i64(int v) {
    final b = ByteData(8)..setInt64(0, v, Endian.little);
    return b.buffer.asUint8List();
  }

  static Uint8List _f64(double v) {
    final b = ByteData(8)..setFloat64(0, v, Endian.little);
    return b.buffer.asUint8List();
  }

  // ---- encode ------------------------------------------------------------
  Uint8List toBytes() {
    final buf = BytesBuilder();
    // int id
    buf.add(_i64(this.id as int));
    // string name
    final List<int> _b1 = utf8.encode(this.name as String);
    buf.add(_i32(_b1.length));
    buf.add(_b1);
    // string description
    final List<int> _b2 = utf8.encode(this.description as String);
    buf.add(_i32(_b2.length));
    buf.add(_b2);

    return buf.takeBytes();
  }

  // ---- decode ------------------------------------------------------------
  static Product fromBytes(Uint8List input) {
    final bv = input.buffer.asByteData(
      input.offsetInBytes,
      input.lengthInBytes,
    );
    int _ofs = 0;
    int _next() => input[_ofs++]; // 1 byte shortcut
    int _readI32() {
      final v = bv.getInt32(_ofs, Endian.little);
      _ofs += 4;
      return v;
    }

    int _readI64() {
      final v = bv.getInt64(_ofs, Endian.little);
      _ofs += 8;
      return v;
    }

    double _readF64() {
      final v = bv.getFloat64(_ofs, Endian.little);
      _ofs += 8;
      return v;
    }

    late int id;
    late String name;
    late String description;

    id = _readI64();
    final int _len1 = _readI32();
    name = utf8.decode(input.sublist(_ofs, _ofs + _len1));
    _ofs += _len1;
    final int _len2 = _readI32();
    description = utf8.decode(input.sublist(_ofs, _ofs + _len2));
    _ofs += _len2;

    return Product(id: id, name: name, description: description);
  }
}
