// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'task.dart';

// **************************************************************************
// SqlEngineGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class TaskTable extends SqlEngineTable {
  const TaskTable() : super(tableName: 'tasks');

  /// The SQL table name.
  static const String tableNameConst = 'tasks';

  /// Every column of the latest schema (used to validate dynamic column names).
  static const List<String> columnNames = ['id', 'name', 'priority'];

  @override
  Map<int, String> get createTableHistory => {
    1: r"""CREATE TABLE "tasks" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "title" text NOT NULL,
  "body" text NOT NULL,
  "code" text NOT NULL UNIQUE
);
""",
    2: r"""CREATE TABLE "tasks" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "title" text NOT NULL,
  "code" text NOT NULL UNIQUE
);
""",
    3: r"""CREATE TABLE "tasks" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "name" text NOT NULL,
  "priority" integer NOT NULL DEFAULT 0
);
""",
  };

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  @override
  List<String> get createIndexes => [
    r"""CREATE INDEX "idx_tasks_name" ON "tasks" ("name");""",
  ];

  @override
  String get createTable => r"""CREATE TABLE "tasks" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "name" text NOT NULL,
  "priority" integer NOT NULL DEFAULT 0
);
""";

  static List<SqlEngineMigration> get migrations => [
    const SqlEngineMigration(
      version: 2,
      up: r"""ALTER TABLE "tasks" DROP COLUMN "body";""",
      down: r"""-- Down migration for version 2 not implemented.""",
      description: 'Remove columns from tasks in version 2',
      table: 'tasks',
      removedColumns: <String>['body'],
      rebuildsTable: false,
    ),
    const SqlEngineMigration(
      version: 3,
      up: r"""CREATE TABLE "_sql_engine_new_tasks" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "title" text NOT NULL
);
INSERT INTO "_sql_engine_new_tasks" ("id", "title") SELECT "id", "title" FROM "tasks";
DELETE FROM sqlite_sequence WHERE name = '_sql_engine_new_tasks';
INSERT INTO sqlite_sequence (name, seq) SELECT '_sql_engine_new_tasks', seq FROM sqlite_sequence WHERE name = 'tasks';
DROP TABLE "tasks";
ALTER TABLE "_sql_engine_new_tasks" RENAME TO "tasks";""",
      down: r"""-- Down migration for version 3 not implemented.""",
      description: 'Remove columns from tasks in version 3',
      table: 'tasks',
      removedColumns: <String>['code'],
      rebuildsTable: true,
    ),
    const SqlEngineMigration(
      version: 3,
      up: r"""ALTER TABLE "tasks" RENAME COLUMN "title" TO "name";
ALTER TABLE "tasks" ADD COLUMN "priority" integer NOT NULL DEFAULT 0;""",
      down: r"""-- Down migration for version 3 not implemented.""",
      description: 'Upgrade tasks to version 3',
    ),
  ];
}

extension TaskMapper on Task {
  static Task fromRow(Map<String, dynamic> row) {
    return Task(
      id: row['id'] as int,
      name: row['name'] as String,
      priority: row['priority'] as int,
    );
  }

  Map<String, Object?> toRow() {
    return {'id': id, 'name': name, 'priority': priority};
  }
}

extension TaskCrud on SqlEngineDatabase {
  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insertTask(Task entity) async {
    return runSql<int>(
      'INSERT INTO "tasks" ("id", "name", "priority") VALUES (?, ?, ?)',
      positionalParams: <dynamic>[entity.id, entity.name, entity.priority],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAllTasks(List<Task> entities) => insertAll(
    TaskTable.tableNameConst,
    entities.map((e) => e.toRow()).toList(),
  );

  // DELETE ------------------------------------------------------------------
  /// Deletes the row with primary key [id].
  Future<int> deleteTaskById(dynamic id) async => runSql<int>(
    'DELETE FROM "tasks" WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> deleteTaskWhere(String field, dynamic value) async {
    if (!TaskTable.columnNames.contains(field)) {
      throw ArgumentError.value(field, 'field', 'Unknown column of tasks');
    }
    return runSql<int>(
      'DELETE FROM "tasks" WHERE ${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flushTasks() async => runSql<int>('DELETE FROM "tasks"');

  // RESTORE ------------------------------------------------------------------
  Future<int> restoreTaskById(dynamic id) async => runSql<int>(
    'UPDATE "tasks" SET "deleted_at" = NULL WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  // UPDATE ------------------------------------------------------------------
  Future<void> updateTask(Task entity) async {
    await runSql(
      'UPDATE "tasks" SET "name" = ?, "priority" = ? WHERE "id" = ?',
      positionalParams: <dynamic>[entity.name, entity.priority, entity.id],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsertTask(Task entity) async {
    await runSql(
      'INSERT INTO "tasks" ("id", "name", "priority") VALUES (?, ?, ?) '
      'ON CONFLICT("id") DO UPDATE SET "name" = ?, "priority" = ?',
      positionalParams: <dynamic>[
        entity.id,
        entity.name,
        entity.priority,
        entity.name,
        entity.priority,
      ],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<Task>> findAllTasks({bool includeDeleted = false}) async {
    final String query = 'SELECT * FROM "tasks"';

    return runSql<List<Task>>(
      query,
      mapper: (rows) => rows.map(TaskMapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [findTasksBy] for a typed, always-bound alternative.
  Future<List<Task>> findTasksWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query = 'SELECT * FROM "tasks" WHERE $condition';

    return runSql<List<Task>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(TaskMapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<Task>> findTasksBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    final Where? scoped = where;
    final rows = await query(
      TaskTable.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(TaskMapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> countTasks({Where? where, bool includeDeleted = false}) {
    final Where? scoped = where;
    return count(TaskTable.tableNameConst, where: scoped);
  }
}

class TaskCrudHelpers {
  /// Inserts a row and returns its id. Leave out the id to have SQLite assign it.
  static Future<int> insert(
    SqlEngineDatabase db, {
    required String name,
    required int priority,
    int? id,
  }) async {
    return db.insertTask(Task(id: id, name: name, priority: priority));
  }

  static Future<void> update(
    SqlEngineDatabase db, {
    required int id,
    required String name,
    required int priority,
  }) async {
    await db.updateTask(Task(id: id, name: name, priority: priority));
  }

  static Future<void> upsert(
    SqlEngineDatabase db, {
    required int id,
    required String name,
    required int priority,
  }) async {
    await db.upsertTask(Task(id: id, name: name, priority: priority));
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.deleteTaskById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.deleteTaskById(id);
  }

  static Future<void> deleteWhere(
    SqlEngineDatabase db,
    String field,
    Object? value,
  ) async {
    await db.deleteTaskWhere(field, value);
  }

  static Future<List<Task>> findAll(
    SqlEngineDatabase db, {
    bool includeDeleted = false,
  }) async {
    return await db.findAllTasks(includeDeleted: includeDeleted);
  }

  static Future<List<Task>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.findTasksWhere(
      condition,
      positionalParams,
      includeDeleted: includeDeleted,
    );
  }

  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restoreTaskById(id);
  }

  static Future<List<Task>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.findTasksBy(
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
  }) => db.countTasks(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(SqlEngineDatabase db, List<Task> entities) =>
      db.insertAllTasks(entities);

  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flushTasks();
  }
}

extension TaskBinary on Task {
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
    // int priority
    buf.add(_i64(this.priority as int));

    return buf.takeBytes();
  }

  // ---- decode ------------------------------------------------------------
  static Task fromBytes(Uint8List input) {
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
    late int priority;

    id = _readI64();
    final int _len1 = _readI32();
    name = utf8.decode(input.sublist(_ofs, _ofs + _len1));
    _ofs += _len1;
    priority = _readI64();

    return Task(id: id, name: name, priority: priority);
  }
}
