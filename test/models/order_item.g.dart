// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'order_item.dart';

// **************************************************************************
// SqlEngineGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class OrderItemTable extends SqlEngineTable {
  const OrderItemTable() : super(tableName: 'order_items');

  /// The SQL table name.
  static const String tableNameConst = 'order_items';

  /// Every column of the latest schema (used to validate dynamic column names).
  static const List<String> columnNames = [
    'id',
    'order_id',
    'product_name',
    'quantity',
    'price',
  ];

  @override
  Map<int, String> get createTableHistory => {
    1: r"""CREATE TABLE "order_items" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "order_id" integer NOT NULL REFERENCES "orders"("id"),
  "product_name" text NOT NULL,
  "quantity" integer NOT NULL,
  "price" real NOT NULL
);
""",
  };

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  @override
  List<String> get createIndexes => [];

  @override
  String get createTable => r"""CREATE TABLE "order_items" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "order_id" integer NOT NULL REFERENCES "orders"("id"),
  "product_name" text NOT NULL,
  "quantity" integer NOT NULL,
  "price" real NOT NULL
);
""";

  static List<SqlEngineMigration> get migrations => [];
}

extension OrderItemMapper on OrderItem {
  static OrderItem fromRow(Map<String, dynamic> row) {
    return OrderItem(
      id: row['id'] as int,
      orderId: row['order_id'] as int,
      productName: row['product_name'] as String,
      quantity: row['quantity'] as int,
      price: (row['price'] as num).toDouble(),
    );
  }

  Map<String, Object?> toRow() {
    return {
      'id': id,
      'order_id': orderId,
      'product_name': productName,
      'quantity': quantity,
      'price': price,
    };
  }
}

extension OrderItemCrud on SqlEngineDatabase {
  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insertOrderItem(OrderItem entity) async {
    return runSql<int>(
      'INSERT INTO "order_items" ("id", "order_id", "product_name", "quantity", "price") VALUES (?, ?, ?, ?, ?)',
      positionalParams: <dynamic>[
        entity.id,
        entity.orderId,
        entity.productName,
        entity.quantity,
        entity.price,
      ],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAllOrderItems(List<OrderItem> entities) => insertAll(
    OrderItemTable.tableNameConst,
    entities.map((e) => e.toRow()).toList(),
  );

  // DELETE ------------------------------------------------------------------
  /// Deletes the row with primary key [id].
  Future<int> deleteOrderItemById(dynamic id) async => runSql<int>(
    'DELETE FROM "order_items" WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> deleteOrderItemWhere(String field, dynamic value) async {
    if (!OrderItemTable.columnNames.contains(field)) {
      throw ArgumentError.value(
        field,
        'field',
        'Unknown column of order_items',
      );
    }
    return runSql<int>(
      'DELETE FROM "order_items" WHERE ${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flushOrderItems() async =>
      runSql<int>('DELETE FROM "order_items"');

  // RESTORE ------------------------------------------------------------------
  Future<int> restoreOrderItemById(dynamic id) async => runSql<int>(
    'UPDATE "order_items" SET "deleted_at" = NULL WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  // UPDATE ------------------------------------------------------------------
  Future<void> updateOrderItem(OrderItem entity) async {
    await runSql(
      'UPDATE "order_items" SET "order_id" = ?, "product_name" = ?, "quantity" = ?, "price" = ? WHERE "id" = ?',
      positionalParams: <dynamic>[
        entity.orderId,
        entity.productName,
        entity.quantity,
        entity.price,
        entity.id,
      ],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsertOrderItem(OrderItem entity) async {
    await runSql(
      'INSERT INTO "order_items" ("id", "order_id", "product_name", "quantity", "price") VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT("id") DO UPDATE SET "order_id" = ?, "product_name" = ?, "quantity" = ?, "price" = ?',
      positionalParams: <dynamic>[
        entity.id,
        entity.orderId,
        entity.productName,
        entity.quantity,
        entity.price,
        entity.orderId,
        entity.productName,
        entity.quantity,
        entity.price,
      ],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<OrderItem>> findAllOrderItems({
    bool includeDeleted = false,
  }) async {
    final String query = 'SELECT * FROM "order_items"';

    return runSql<List<OrderItem>>(
      query,
      mapper: (rows) => rows.map(OrderItemMapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [findOrderItemsBy] for a typed, always-bound alternative.
  Future<List<OrderItem>> findOrderItemsWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query = 'SELECT * FROM "order_items" WHERE $condition';

    return runSql<List<OrderItem>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(OrderItemMapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<OrderItem>> findOrderItemsBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    final Where? scoped = where;
    final rows = await query(
      OrderItemTable.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(OrderItemMapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> countOrderItems({Where? where, bool includeDeleted = false}) {
    final Where? scoped = where;
    return count(OrderItemTable.tableNameConst, where: scoped);
  }
}

class OrderItemCrudHelpers {
  /// Inserts a row and returns its id. Leave out the id to have SQLite assign it.
  static Future<int> insert(
    SqlEngineDatabase db, {
    required int orderId,
    required String productName,
    required int quantity,
    required double price,
    int? id,
  }) async {
    return db.insertOrderItem(
      OrderItem(
        id: id,
        orderId: orderId,
        productName: productName,
        quantity: quantity,
        price: price,
      ),
    );
  }

  static Future<void> update(
    SqlEngineDatabase db, {
    required int id,
    required int orderId,
    required String productName,
    required int quantity,
    required double price,
  }) async {
    await db.updateOrderItem(
      OrderItem(
        id: id,
        orderId: orderId,
        productName: productName,
        quantity: quantity,
        price: price,
      ),
    );
  }

  static Future<void> upsert(
    SqlEngineDatabase db, {
    required int id,
    required int orderId,
    required String productName,
    required int quantity,
    required double price,
  }) async {
    await db.upsertOrderItem(
      OrderItem(
        id: id,
        orderId: orderId,
        productName: productName,
        quantity: quantity,
        price: price,
      ),
    );
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.deleteOrderItemById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.deleteOrderItemById(id);
  }

  static Future<void> deleteWhere(
    SqlEngineDatabase db,
    String field,
    Object? value,
  ) async {
    await db.deleteOrderItemWhere(field, value);
  }

  static Future<List<OrderItem>> findAll(
    SqlEngineDatabase db, {
    bool includeDeleted = false,
  }) async {
    return await db.findAllOrderItems(includeDeleted: includeDeleted);
  }

  static Future<List<OrderItem>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.findOrderItemsWhere(
      condition,
      positionalParams,
      includeDeleted: includeDeleted,
    );
  }

  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restoreOrderItemById(id);
  }

  static Future<List<OrderItem>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.findOrderItemsBy(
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
  }) => db.countOrderItems(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(
    SqlEngineDatabase db,
    List<OrderItem> entities,
  ) => db.insertAllOrderItems(entities);

  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flushOrderItems();
  }
}

extension OrderItemBinary on OrderItem {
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
    // int order_id
    buf.add(_i64(this.orderId as int));
    // string product_name
    final List<int> _b2 = utf8.encode(this.productName as String);
    buf.add(_i32(_b2.length));
    buf.add(_b2);
    // int quantity
    buf.add(_i64(this.quantity as int));
    // double price
    buf.add(_f64(this.price as double));

    return buf.takeBytes();
  }

  // ---- decode ------------------------------------------------------------
  static OrderItem fromBytes(Uint8List input) {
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
    late int orderId;
    late String productName;
    late int quantity;
    late double price;

    id = _readI64();
    orderId = _readI64();
    final int _len2 = _readI32();
    productName = utf8.decode(input.sublist(_ofs, _ofs + _len2));
    _ofs += _len2;
    quantity = _readI64();
    price = _readF64();

    return OrderItem(
      id: id,
      orderId: orderId,
      productName: productName,
      quantity: quantity,
      price: price,
    );
  }
}
