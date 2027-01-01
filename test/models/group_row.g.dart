// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'group_row.dart';

// **************************************************************************
// SqlEngineGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class GroupRowTable extends SqlEngineTable {
  const GroupRowTable() : super(tableName: 'group');

  /// The SQL table name.
  static const String tableNameConst = 'group';

  /// Every column of the latest schema (used to validate dynamic column names).
  static const List<String> columnNames = [
    'id',
    'select',
    'order',
    'active',
    'price',
    'deleted_at',
  ];

  @override
  Map<int, String> get createTableHistory => {
    1: r"""CREATE TABLE "group" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "select" text NOT NULL,
  "order" integer,
  "active" boolean NOT NULL,
  "price" real,
  "deleted_at" DATE
);
""",
  };

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  @override
  List<String> get createIndexes => [];

  @override
  String get createTable => r"""CREATE TABLE "group" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "select" text NOT NULL,
  "order" integer,
  "active" boolean NOT NULL,
  "price" real,
  "deleted_at" DATE
);
""";

  static List<SqlEngineMigration> get migrations => [];
}

extension GroupRowMapper on GroupRow {
  static GroupRow fromRow(Map<String, dynamic> row) {
    return GroupRow(
      id: row['id'] as int,
      select: row['select'] as String,
      order: row['order'] as int?,
      active: SqlCodec.toBool(row['active']) ?? false,
      price: (row['price'] as num?)?.toDouble(),
      deletedAt: SqlCodec.toDate(row['deleted_at']),
    );
  }

  Map<String, Object?> toRow() {
    return {
      'id': id,
      'select': select,
      'order': order,
      'active': SqlCodec.fromBool(active),
      'price': price,
      'deleted_at': SqlCodec.fromDate(deletedAt),
    };
  }
}

extension GroupRowCrud on SqlEngineDatabase {
  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insertGroupRow(GroupRow entity) async {
    return runSql<int>(
      'INSERT INTO "group" ("id", "select", "order", "active", "price", "deleted_at") VALUES (?, ?, ?, ?, ?, ?)',
      positionalParams: <dynamic>[
        entity.id,
        entity.select,
        entity.order,
        SqlCodec.fromBool(entity.active),
        entity.price,
        SqlCodec.fromDate(entity.deletedAt),
      ],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAllGroupRows(List<GroupRow> entities) => insertAll(
    GroupRowTable.tableNameConst,
    entities.map((e) => e.toRow()).toList(),
  );

  // DELETE ------------------------------------------------------------------
  /// Soft-deletes the row with primary key [id].
  Future<int> deleteGroupRowById(dynamic id) async => runSql<int>(
    'UPDATE "group" SET "deleted_at" = ? WHERE "id" = ?',
    positionalParams: <dynamic>[DateTime.now().millisecondsSinceEpoch, id],
  );

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> deleteGroupRowWhere(String field, dynamic value) async {
    if (!GroupRowTable.columnNames.contains(field)) {
      throw ArgumentError.value(field, 'field', 'Unknown column of group');
    }
    return runSql<int>(
      'DELETE FROM "group" WHERE ${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flushGroupRows() async => runSql<int>('DELETE FROM "group"');

  // RESTORE ------------------------------------------------------------------
  Future<int> restoreGroupRowById(dynamic id) async => runSql<int>(
    'UPDATE "group" SET "deleted_at" = NULL WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  // UPDATE ------------------------------------------------------------------
  Future<void> updateGroupRow(GroupRow entity) async {
    await runSql(
      'UPDATE "group" SET "select" = ?, "order" = ?, "active" = ?, "price" = ?, "deleted_at" = ? WHERE "id" = ?',
      positionalParams: <dynamic>[
        entity.select,
        entity.order,
        SqlCodec.fromBool(entity.active),
        entity.price,
        SqlCodec.fromDate(entity.deletedAt),
        entity.id,
      ],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsertGroupRow(GroupRow entity) async {
    await runSql(
      'INSERT INTO "group" ("id", "select", "order", "active", "price", "deleted_at") VALUES (?, ?, ?, ?, ?, ?) '
      'ON CONFLICT("id") DO UPDATE SET "select" = ?, "order" = ?, "active" = ?, "price" = ?, "deleted_at" = ?',
      positionalParams: <dynamic>[
        entity.id,
        entity.select,
        entity.order,
        SqlCodec.fromBool(entity.active),
        entity.price,
        SqlCodec.fromDate(entity.deletedAt),
        entity.select,
        entity.order,
        SqlCodec.fromBool(entity.active),
        entity.price,
        SqlCodec.fromDate(entity.deletedAt),
      ],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<GroupRow>> findAllGroupRows({bool includeDeleted = false}) async {
    final String query =
        includeDeleted
            ? 'SELECT * FROM "group"'
            : 'SELECT * FROM "group" WHERE "deleted_at" IS NULL';

    return runSql<List<GroupRow>>(
      query,
      mapper: (rows) => rows.map(GroupRowMapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [findGroupRowsBy] for a typed, always-bound alternative.
  Future<List<GroupRow>> findGroupRowsWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query =
        includeDeleted
            ? 'SELECT * FROM "group" WHERE $condition'
            : 'SELECT * FROM "group" WHERE ($condition) AND "deleted_at" IS NULL';

    return runSql<List<GroupRow>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(GroupRowMapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<GroupRow>> findGroupRowsBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    final Where? scoped =
        includeDeleted
            ? where
            : (where == null
                ? Where.isNull('deleted_at')
                : where & Where.isNull('deleted_at'));
    final rows = await query(
      GroupRowTable.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(GroupRowMapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> countGroupRows({Where? where, bool includeDeleted = false}) {
    final Where? scoped =
        includeDeleted
            ? where
            : (where == null
                ? Where.isNull('deleted_at')
                : where & Where.isNull('deleted_at'));
    return count(GroupRowTable.tableNameConst, where: scoped);
  }
}

class GroupRowCrudHelpers {
  /// Inserts a row and returns its id. Leave out the id to have SQLite assign it.
  static Future<int> insert(
    SqlEngineDatabase db, {
    required String select,
    required bool active,
    int? id,
    int? order,
    double? price,
    DateTime? deletedAt,
  }) async {
    return db.insertGroupRow(
      GroupRow(
        id: id,
        select: select,
        active: active,
        order: order,
        price: price,
        deletedAt: deletedAt,
      ),
    );
  }

  static Future<void> update(
    SqlEngineDatabase db, {
    required int id,
    required String select,
    required bool active,
    int? order,
    double? price,
    DateTime? deletedAt,
  }) async {
    await db.updateGroupRow(
      GroupRow(
        id: id,
        select: select,
        active: active,
        order: order,
        price: price,
        deletedAt: deletedAt,
      ),
    );
  }

  static Future<void> upsert(
    SqlEngineDatabase db, {
    required int id,
    required String select,
    required bool active,
    int? order,
    double? price,
    DateTime? deletedAt,
  }) async {
    await db.upsertGroupRow(
      GroupRow(
        id: id,
        select: select,
        active: active,
        order: order,
        price: price,
        deletedAt: deletedAt,
      ),
    );
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.deleteGroupRowById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.deleteGroupRowById(id);
  }

  static Future<void> deleteWhere(
    SqlEngineDatabase db,
    String field,
    Object? value,
  ) async {
    await db.deleteGroupRowWhere(field, value);
  }

  static Future<List<GroupRow>> findAll(
    SqlEngineDatabase db, {
    bool includeDeleted = false,
  }) async {
    return await db.findAllGroupRows(includeDeleted: includeDeleted);
  }

  static Future<List<GroupRow>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.findGroupRowsWhere(
      condition,
      positionalParams,
      includeDeleted: includeDeleted,
    );
  }

  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restoreGroupRowById(id);
  }

  static Future<List<GroupRow>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.findGroupRowsBy(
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
  }) => db.countGroupRows(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(SqlEngineDatabase db, List<GroupRow> entities) =>
      db.insertAllGroupRows(entities);

  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flushGroupRows();
  }
}

extension GroupRowBinary on GroupRow {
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
    // string select
    final List<int> _b1 = utf8.encode(this.select as String);
    buf.add(_i32(_b1.length));
    buf.add(_b1);
    // nullable order
    if (this.order != null) {
      buf.addByte(1); // int order
      buf.add(_i64(this.order as int));
    } else {
      buf.addByte(0);
    }
    // bool active
    buf.addByte(this.active == true ? 1 : 0);
    // nullable price
    if (this.price != null) {
      buf.addByte(1); // double price
      buf.add(_f64(this.price as double));
    } else {
      buf.addByte(0);
    }
    // nullable deleted_at
    if (this.deletedAt != null) {
      buf.addByte(1); // DateTime deleted_at  → int64
      buf.add(_i64((this.deletedAt as DateTime).millisecondsSinceEpoch));
    } else {
      buf.addByte(0);
    }

    return buf.takeBytes();
  }

  // ---- decode ------------------------------------------------------------
  static GroupRow fromBytes(Uint8List input) {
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
    late String select;
    int? order;
    late bool active;
    double? price;
    DateTime? deletedAt;

    id = _readI64();
    final int _len1 = _readI32();
    select = utf8.decode(input.sublist(_ofs, _ofs + _len1));
    _ofs += _len1;
    if (_next() == 1) {
      order = _readI64();
    }
    active = _next() == 1;
    if (_next() == 1) {
      price = _readF64();
    }
    if (_next() == 1) {
      deletedAt = DateTime.fromMillisecondsSinceEpoch(_readI64());
    }

    return GroupRow(
      id: id,
      select: select,
      order: order,
      active: active,
      price: price,
      deletedAt: deletedAt,
    );
  }
}
