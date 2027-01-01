// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'order.dart';

// **************************************************************************
// SqlEngineGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class OrderTable extends SqlEngineTable {
  const OrderTable() : super(tableName: 'orders');

  /// The SQL table name.
  static const String tableNameConst = 'orders';

  /// Every column of the latest schema (used to validate dynamic column names).
  static const List<String> columnNames = [
    'id',
    'customer_id',
    'order_date',
    'total',
  ];

  @override
  Map<int, String> get createTableHistory => {
    1: r"""CREATE TABLE "orders" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "customer_id" integer NOT NULL REFERENCES "users"("id"),
  "order_date" DATE NOT NULL,
  "total" real NOT NULL
);
""",
  };

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  @override
  List<String> get createIndexes => [];

  @override
  String get createTable => r"""CREATE TABLE "orders" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "customer_id" integer NOT NULL REFERENCES "users"("id"),
  "order_date" DATE NOT NULL,
  "total" real NOT NULL
);
""";

  static List<SqlEngineMigration> get migrations => [];
}

extension OrderMapper on Order {
  static Order fromRow(Map<String, dynamic> row) {
    return Order(
      id: row['id'] as int,
      customerId: row['customer_id'] as int,
      orderDate:
          SqlCodec.toDate(row['order_date']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      total: (row['total'] as num).toDouble(),
    );
  }

  Map<String, Object?> toRow() {
    return {
      'id': id,
      'customer_id': customerId,
      'order_date': SqlCodec.fromDate(orderDate),
      'total': total,
    };
  }
}

extension OrderCrud on SqlEngineDatabase {
  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insertOrder(Order entity) async {
    return runSql<int>(
      'INSERT INTO "orders" ("id", "customer_id", "order_date", "total") VALUES (?, ?, ?, ?)',
      positionalParams: <dynamic>[
        entity.id,
        entity.customerId,
        SqlCodec.fromDate(entity.orderDate),
        entity.total,
      ],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAllOrders(List<Order> entities) => insertAll(
    OrderTable.tableNameConst,
    entities.map((e) => e.toRow()).toList(),
  );

  // DELETE ------------------------------------------------------------------
  /// Deletes the row with primary key [id].
  Future<int> deleteOrderById(dynamic id) async => runSql<int>(
    'DELETE FROM "orders" WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> deleteOrderWhere(String field, dynamic value) async {
    if (!OrderTable.columnNames.contains(field)) {
      throw ArgumentError.value(field, 'field', 'Unknown column of orders');
    }
    return runSql<int>(
      'DELETE FROM "orders" WHERE ${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flushOrders() async => runSql<int>('DELETE FROM "orders"');

  // RESTORE ------------------------------------------------------------------
  Future<int> restoreOrderById(dynamic id) async => runSql<int>(
    'UPDATE "orders" SET "deleted_at" = NULL WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  // UPDATE ------------------------------------------------------------------
  Future<void> updateOrder(Order entity) async {
    await runSql(
      'UPDATE "orders" SET "customer_id" = ?, "order_date" = ?, "total" = ? WHERE "id" = ?',
      positionalParams: <dynamic>[
        entity.customerId,
        SqlCodec.fromDate(entity.orderDate),
        entity.total,
        entity.id,
      ],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsertOrder(Order entity) async {
    await runSql(
      'INSERT INTO "orders" ("id", "customer_id", "order_date", "total") VALUES (?, ?, ?, ?) '
      'ON CONFLICT("id") DO UPDATE SET "customer_id" = ?, "order_date" = ?, "total" = ?',
      positionalParams: <dynamic>[
        entity.id,
        entity.customerId,
        SqlCodec.fromDate(entity.orderDate),
        entity.total,
        entity.customerId,
        SqlCodec.fromDate(entity.orderDate),
        entity.total,
      ],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<Order>> findAllOrders({bool includeDeleted = false}) async {
    final String query = 'SELECT * FROM "orders"';

    return runSql<List<Order>>(
      query,
      mapper: (rows) => rows.map(OrderMapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [findOrdersBy] for a typed, always-bound alternative.
  Future<List<Order>> findOrdersWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query = 'SELECT * FROM "orders" WHERE $condition';

    return runSql<List<Order>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(OrderMapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<Order>> findOrdersBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    final Where? scoped = where;
    final rows = await query(
      OrderTable.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(OrderMapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> countOrders({Where? where, bool includeDeleted = false}) {
    final Where? scoped = where;
    return count(OrderTable.tableNameConst, where: scoped);
  }
}

class OrderCrudHelpers {
  /// Inserts a row and returns its id. Leave out the id to have SQLite assign it.
  static Future<int> insert(
    SqlEngineDatabase db, {
    required int customerId,
    required DateTime orderDate,
    required double total,
    int? id,
  }) async {
    return db.insertOrder(
      Order(id: id, customerId: customerId, orderDate: orderDate, total: total),
    );
  }

  static Future<void> update(
    SqlEngineDatabase db, {
    required int id,
    required int customerId,
    required DateTime orderDate,
    required double total,
  }) async {
    await db.updateOrder(
      Order(id: id, customerId: customerId, orderDate: orderDate, total: total),
    );
  }

  static Future<void> upsert(
    SqlEngineDatabase db, {
    required int id,
    required int customerId,
    required DateTime orderDate,
    required double total,
  }) async {
    await db.upsertOrder(
      Order(id: id, customerId: customerId, orderDate: orderDate, total: total),
    );
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.deleteOrderById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.deleteOrderById(id);
  }

  static Future<void> deleteWhere(
    SqlEngineDatabase db,
    String field,
    Object? value,
  ) async {
    await db.deleteOrderWhere(field, value);
  }

  static Future<List<Order>> findAll(
    SqlEngineDatabase db, {
    bool includeDeleted = false,
  }) async {
    return await db.findAllOrders(includeDeleted: includeDeleted);
  }

  static Future<List<Order>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.findOrdersWhere(
      condition,
      positionalParams,
      includeDeleted: includeDeleted,
    );
  }

  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restoreOrderById(id);
  }

  static Future<List<Order>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.findOrdersBy(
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
  }) => db.countOrders(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(SqlEngineDatabase db, List<Order> entities) =>
      db.insertAllOrders(entities);

  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flushOrders();
  }
}

extension OrderBinary on Order {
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
    // int customer_id
    buf.add(_i64(this.customerId as int));
    // DateTime order_date  → int64
    buf.add(_i64((this.orderDate as DateTime).millisecondsSinceEpoch));
    // double total
    buf.add(_f64(this.total as double));

    return buf.takeBytes();
  }

  // ---- decode ------------------------------------------------------------
  static Order fromBytes(Uint8List input) {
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
    late int customerId;
    late DateTime orderDate;
    late double total;

    id = _readI64();
    customerId = _readI64();
    orderDate = DateTime.fromMillisecondsSinceEpoch(_readI64());
    total = _readF64();

    return Order(
      id: id,
      customerId: customerId,
      orderDate: orderDate,
      total: total,
    );
  }
}
