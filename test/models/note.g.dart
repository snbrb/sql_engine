// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'note.dart';

// **************************************************************************
// SqlEngineGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class NoteTable extends SqlEngineTable {
  const NoteTable() : super(tableName: 'notes');

  /// The SQL table name.
  static const String tableNameConst = 'notes';

  /// Every column of the latest schema (used to validate dynamic column names).
  static const List<String> columnNames = ['id', 'title'];

  @override
  Map<int, String> get createTableHistory => {
    1: r"""CREATE TABLE "notes" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "title" text NOT NULL
);
""",
  };

  @override
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  @override
  List<String> get createIndexes => [];

  @override
  String get createTable => r"""CREATE TABLE "notes" (
  "id" integer PRIMARY KEY AUTOINCREMENT NOT NULL,
  "title" text NOT NULL
);
""";

  static List<SqlEngineMigration> get migrations => [];
}

extension NoteMapper on Note {
  static Note fromRow(Map<String, dynamic> row) {
    return Note(id: row['id'] as int, title: row['title'] as String);
  }

  Map<String, Object?> toRow() {
    return {'id': id, 'title': title};
  }
}

extension NoteCrud on SqlEngineDatabase {
  // INSERT ------------------------------------------------------------------
  /// Inserts [entity] and returns the new row id.
  Future<int> insertNote(Note entity) async {
    return runSql<int>(
      'INSERT INTO "notes" ("id", "title") VALUES (?, ?)',
      positionalParams: <dynamic>[entity.id, entity.title],
    );
  }

  /// Inserts [entities] in one transaction; returns the number inserted.
  Future<int> insertAllNotes(List<Note> entities) => insertAll(
    NoteTable.tableNameConst,
    entities.map((e) => e.toRow()).toList(),
  );

  // DELETE ------------------------------------------------------------------
  /// Deletes the row with primary key [id].
  Future<int> deleteNoteById(dynamic id) async => runSql<int>(
    'DELETE FROM "notes" WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  /// Hard-deletes rows where [field] equals [value]. [field] must be a column
  /// of this table (checked against an allow-list, then quoted).
  Future<int> deleteNoteWhere(String field, dynamic value) async {
    if (!NoteTable.columnNames.contains(field)) {
      throw ArgumentError.value(field, 'field', 'Unknown column of notes');
    }
    return runSql<int>(
      'DELETE FROM "notes" WHERE ${quoteIdentifier(field)} = ?',
      positionalParams: <dynamic>[value],
    );
  }

  Future<int> flushNotes() async => runSql<int>('DELETE FROM "notes"');

  // RESTORE ------------------------------------------------------------------
  Future<int> restoreNoteById(dynamic id) async => runSql<int>(
    'UPDATE "notes" SET "deleted_at" = NULL WHERE "id" = ?',
    positionalParams: <dynamic>[id],
  );

  // UPDATE ------------------------------------------------------------------
  Future<void> updateNote(Note entity) async {
    await runSql(
      'UPDATE "notes" SET "title" = ? WHERE "id" = ?',
      positionalParams: <dynamic>[entity.title, entity.id],
    );
  }

  // UPSERT ------------------------------------------------------------------
  Future<void> upsertNote(Note entity) async {
    await runSql(
      'INSERT INTO "notes" ("id", "title") VALUES (?, ?) '
      'ON CONFLICT("id") DO UPDATE SET "title" = ?',
      positionalParams: <dynamic>[entity.id, entity.title, entity.title],
    );
  }

  // SELECT ------------------------------------------------------------------
  Future<List<Note>> findAllNotes({bool includeDeleted = false}) async {
    final String query = 'SELECT * FROM "notes"';

    return runSql<List<Note>>(
      query,
      mapper: (rows) => rows.map(NoteMapper.fromRow).toList(),
    );
  }

  /// Runs `SELECT * … WHERE [condition]`. [condition] is raw SQL that must
  /// only contain trusted text; pass values through [positionalParams].
  /// Prefer [findNotesBy] for a typed, always-bound alternative.
  Future<List<Note>> findNotesWhere(
    String condition,
    List<dynamic> positionalParams, {
    bool includeDeleted = false,
  }) async {
    final String query = 'SELECT * FROM "notes" WHERE $condition';

    return runSql<List<Note>>(
      query,
      positionalParams: positionalParams,
      mapper: (rows) => rows.map(NoteMapper.fromRow).toList(),
    );
  }

  /// Typed query: filter with [Where], sort with [OrderBy], page with
  /// [limit]/[offset].
  Future<List<Note>> findNotesBy({
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) async {
    final Where? scoped = where;
    final rows = await query(
      NoteTable.tableNameConst,
      where: scoped,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return rows.map(NoteMapper.fromRow).toList();
  }

  /// Counts rows (excluding soft-deleted ones unless [includeDeleted]).
  Future<int> countNotes({Where? where, bool includeDeleted = false}) {
    final Where? scoped = where;
    return count(NoteTable.tableNameConst, where: scoped);
  }
}

class NoteCrudHelpers {
  /// Inserts a row and returns its id. Leave out the id to have SQLite assign it.
  static Future<int> insert(
    SqlEngineDatabase db, {
    required String title,
    int? id,
  }) async {
    return db.insertNote(Note(id: id, title: title));
  }

  static Future<void> update(
    SqlEngineDatabase db, {
    required int id,
    required String title,
  }) async {
    await db.updateNote(Note(id: id, title: title));
  }

  static Future<void> upsert(
    SqlEngineDatabase db, {
    required int id,
    required String title,
  }) async {
    await db.upsertNote(Note(id: id, title: title));
  }

  static Future<void> deleteById(SqlEngineDatabase db, Object? id) async {
    await db.deleteNoteById(id);
  }

  static Future<void> deleteIdWhere(SqlEngineDatabase db, Object? id) async {
    await db.deleteNoteById(id);
  }

  static Future<void> deleteWhere(
    SqlEngineDatabase db,
    String field,
    Object? value,
  ) async {
    await db.deleteNoteWhere(field, value);
  }

  static Future<List<Note>> findAll(
    SqlEngineDatabase db, {
    bool includeDeleted = false,
  }) async {
    return await db.findAllNotes(includeDeleted: includeDeleted);
  }

  static Future<List<Note>> findWhere(
    SqlEngineDatabase db,
    String condition,
    List<Object?> positionalParams, {
    bool includeDeleted = false,
  }) async {
    return await db.findNotesWhere(
      condition,
      positionalParams,
      includeDeleted: includeDeleted,
    );
  }

  static Future<void> restoreById(SqlEngineDatabase db, dynamic id) async {
    await db.restoreNoteById(id);
  }

  static Future<List<Note>> findBy(
    SqlEngineDatabase db, {
    Where? where,
    List<OrderBy>? orderBy,
    int? limit,
    int? offset,
    bool includeDeleted = false,
  }) => db.findNotesBy(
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
  }) => db.countNotes(where: where, includeDeleted: includeDeleted);

  static Future<int> insertAll(SqlEngineDatabase db, List<Note> entities) =>
      db.insertAllNotes(entities);

  static Future<void> flush(SqlEngineDatabase db) async {
    await db.flushNotes();
  }
}

extension NoteBinary on Note {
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
    // string title
    final List<int> _b1 = utf8.encode(this.title as String);
    buf.add(_i32(_b1.length));
    buf.add(_b1);

    return buf.takeBytes();
  }

  // ---- decode ------------------------------------------------------------
  static Note fromBytes(Uint8List input) {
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
    late String title;

    id = _readI64();
    final int _len1 = _readI32();
    title = utf8.decode(input.sublist(_ofs, _ofs + _len1));
    _ofs += _len1;

    return Note(id: id, title: title);
  }
}
