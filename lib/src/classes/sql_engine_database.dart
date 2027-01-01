// ignore_for_file: avoid_print

import 'dart:async';

import 'package:sqlite3/common.dart';

import '../annotations/sql_searchable.dart';
import '../drivers/sqlite_driver_factory.dart';
import '../enums/journal_mode.dart';
import '../exceptions.dart';
import '../query/sql_identifier.dart';
import '../query/where.dart';
import '../search/search_sql.dart';
import '../search/sql_search.dart';
import '../utils/db_utils.dart';
import '../vector/vector_engine.dart';
import './sql_engine_migration.dart';
import './sql_query_event.dart';
import 'sql_engine_table.dart';

final SqliteDriverFactory _driverFactory = getDriverFactory();

/// Rows emitted per event-loop turn by [SqlEngineDatabase.queryStream].
const int _streamSlice = 256;

/// The outcome of one statement execution (internal).
typedef _ExecResult =
    ({List<Map<String, Object?>>? rows, int changes, int lastId});

final RegExp _pragmaName = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _pragmaValue = RegExp(r'^[A-Za-z0-9_\-.]+$');

/// A thin yet powerful SQLite layer.
///
/// ```dart
/// final db = SqlEngineDatabase(dbPath: 'app.db', version: 1)
///   ..registerTable(<SqlEngineTable>[const UserTable()]);
/// await db.open();
///
/// await db.transaction(() async {
///   await db.insertRow('users', <String, Object?>{'name': 'Ada'});
/// });
/// final adults = await db.query('users', where: Where.gte('age', 18));
/// await db.close();
/// ```
///
/// {@category Database}
class SqlEngineDatabase {
  /// Database file path (`':memory:'` for an in-memory database).
  final String dbPath;

  /// Current (target) schema version, stored in `PRAGMA user_version`.
  final int version;

  /// Versioned migrations, applied in order when upgrading.
  final List<SqlEngineMigration> migrations;

  /// Journal mode applied on every open.
  final JournalMode mode;

  /// Print every statement (with timing) to stdout.
  final bool enableLog;

  /// Enforce foreign keys (`PRAGMA foreign_keys = ON`). Defaults to `true`.
  final bool foreignKeys;

  /// How long SQLite retries when the database is locked by another
  /// connection (`PRAGMA busy_timeout`). Defaults to 5 seconds.
  final Duration busyTimeout;

  /// Extra pragmas applied on every open, e.g.
  /// `{'synchronous': 'NORMAL', 'cache_size': -20000, 'temp_store': 'MEMORY'}`.
  final Map<String, Object> pragmas;

  /// Called after every statement with its timing.
  final void Function(SqlQueryEvent event)? onQuery;

  /// Called for statements slower than [slowQueryThreshold].
  final void Function(SqlQueryEvent event)? onSlowQuery;

  /// Threshold for [onSlowQuery]. Defaults to 200 ms.
  final Duration slowQueryThreshold;

  /// Optional persistent vector storage; internal schema is created on first use.
  late final VectorEngine vector = VectorEngine(this);

  CommonDatabase? _db;
  Future<void>? _opening;
  final List<SqlEngineTable> _tableObjects = <SqlEngineTable>[];

  final Object _zoneKey = Object();
  int _txDepth = 0;
  Future<void> _txLock = Future<void>.value();

  StreamController<String>? _changes;
  StreamSubscription<SqliteUpdate>? _updatesSub;

  /// Creates a database handle. Nothing is opened until [open] is called.
  SqlEngineDatabase({
    this.dbPath = ':memory:',
    this.version = 1,
    this.enableLog = true,
    this.migrations = const <SqlEngineMigration>[],
    this.mode = JournalMode.delete,
    this.foreignKeys = true,
    this.busyTimeout = const Duration(seconds: 5),
    this.pragmas = const <String, Object>{},
    this.onQuery,
    this.onSlowQuery,
    this.slowQueryThreshold = const Duration(milliseconds: 200),
  });

  /// Register tables with the database. Must be called before [open].
  void registerTable(List<dynamic> tables) {
    for (final dynamic table in tables) {
      if (table is SqlEngineTable) {
        _tableObjects.add(table);
        continue;
      }
      throw SqlEngineException(
        'Invalid table registration. Expected SqlEngineTable or Type, got ${table.runtimeType}.',
      );
    }
  }

  /// Whether the database is currently open.
  bool get isOpen => _db != null;

  /// Whether a [transaction] is currently active.
  bool get isInTransaction => _txDepth > 0;

  /// The underlying sqlite3 handle.
  ///
  /// Throws [SqlDatabaseClosedException] if the database is not open.
  CommonDatabase get database => _requireOpen();

  CommonDatabase _requireOpen() {
    final CommonDatabase? db = _db;
    if (db == null) {
      throw SqlDatabaseClosedException();
    }
    return db;
  }

  // ───────────────────────────── lifecycle ─────────────────────────────

  /// Opens the database, creating the schema on first run and applying
  /// pending migrations on upgrade. Calling it again while open is a no-op.
  ///
  /// Throws [SqlMigrationException] when the file was written by a newer
  /// schema version (downgrade protection) or a migration fails.
  Future<void> open() {
    if (_db != null) {
      return Future<void>.value();
    }
    return _opening ??= _doOpen().whenComplete(() => _opening = null);
  }

  Future<void> _doOpen() async {
    final CommonDatabase db = await _driverFactory.open(dbPath);
    _db = db;
    try {
      _applyOpenPragmas(db);
      if (_usesSearch && !fts5Supported) {
        throw SqlSearchUnsupportedException();
      }

      final int current = db.userVersion;
      final bool isFresh = current == 0 && !_hasUserTables(db);

      if (isFresh) {
        _onCreate(db);
      } else {
        _ensureMigrationsTable(db);
        if (enableLog) {
          print(' Current DB Version: $current (Target: $version)');
        }
        if (current > version) {
          throw SqlMigrationException(
            'Database version $current is newer than the app schema '
            'version $version (downgrade is not supported).',
          );
        }
        if (current < version) {
          _applyMigrations(db, current, version);
        } else {
          _refreshSearchIndexes(db);
        }
      }
    } on Object catch (e) {
      _db = null;
      try {
        db.close();
      } on Object {
        // ignore secondary failure while cleaning up
      }
      if (e is SqlEngineException) {
        rethrow;
      }
      throw SqlEngineException.wrap('Failed to open database', e);
    }
  }

  void _applyOpenPragmas(CommonDatabase db) {
    db.execute('PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}');
    db.execute('PRAGMA journal_mode = ${mode.sqlValue}');
    db.execute('PRAGMA foreign_keys = ${foreignKeys ? 'ON' : 'OFF'}');
    pragmas.forEach((String name, Object value) {
      if (!_pragmaName.hasMatch(name) || !_pragmaValue.hasMatch('$value')) {
        throw ArgumentError('Invalid pragma "$name = $value"');
      }
      db.execute('PRAGMA $name = $value');
    });
    if (_usesSearch) {
      // Without this, rows removed by `INSERT OR REPLACE` fire no delete
      // trigger and leave stale entries in the search index.
      db.execute('PRAGMA recursive_triggers = ON');
    }
  }

  bool _hasUserTables(CommonDatabase db) =>
      db
          .select(
            "SELECT 1 FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%' LIMIT 1",
          )
          .isNotEmpty;

  void _ensureMigrationsTable(CommonDatabase db) {
    db.execute('''
    CREATE TABLE IF NOT EXISTS _migrations (
      version INTEGER NOT NULL PRIMARY KEY,
      description TEXT NOT NULL,
      applied_at INTEGER NOT NULL,
      rolled_back_at INTEGER
    );
  ''');
  }

  void _onCreate(CommonDatabase db) {
    if (enableLog) {
      print(' Running _onCreate() - Creating migrations table');
    }
    db.execute('BEGIN IMMEDIATE');
    try {
      _ensureMigrationsTable(db);

      for (final SqlEngineTable tbl in _tableObjects) {
        db.execute(tbl.createSqlFor(version));
        for (final Map<String, Object?> row in tbl.initialSeedData) {
          final String keys = row.keys.map(quoteIdentifier).join(', ');
          final String placeholders = row.keys.map((_) => '?').join(', ');
          db.execute(
            'INSERT INTO ${quoteIdentifier(tbl.tableName)} ($keys) VALUES ($placeholders)',
            row.values.toList(),
          );
        }
      }

      for (final SqlEngineTable tbl in _tableObjects) {
        for (final String createIndex in tbl.createIndexes) {
          if (enableLog) {
            print('Creating index for ${tbl.tableName}: $createIndex');
          }
          db.execute(createIndex);
        }
      }

      _syncSearchIndexes(db);

      db.execute('PRAGMA user_version = $version;');
      db.execute(
        "INSERT INTO _migrations (version, description, applied_at) VALUES (0, 'Initial version', ?)",
        <Object?>[DateTime.now().millisecondsSinceEpoch],
      );
      db.execute('COMMIT');
    } on Object {
      if (!db.autocommit) {
        db.execute('ROLLBACK');
      }
      rethrow;
    }
    if (enableLog) {
      print(' Tables and migrations initialized.');
    }
  }

  /// All migrations declared for [v] (one per table that changed at that
  /// version), in registration order.
  List<SqlEngineMigration> _migrationsFor(int v, String missingMessage) {
    final List<SqlEngineMigration> step =
        migrations.where((SqlEngineMigration m) => m.version == v).toList();
    if (step.isEmpty) {
      throw SqlMigrationException(missingMessage);
    }
    return step;
  }

  void _applyMigrations(CommonDatabase db, int fromVersion, int toVersion) {
    final bool rebuilds = migrations.any(
      (SqlEngineMigration m) =>
          m.rebuildsTable && m.version > fromVersion && m.version <= toVersion,
    );
    if (!rebuilds) {
      _runMigrations(db, fromVersion, toVersion);
      return;
    }
    // Dropping the old copy of a table must not cascade into the tables that
    // reference it. Both pragmas only take effect outside a transaction.
    final Object? foreignKeys =
        db.select('PRAGMA foreign_keys').first.values.first;
    final Object? legacyAlter =
        db.select('PRAGMA legacy_alter_table').first.values.first;
    db.execute('PRAGMA foreign_keys = OFF');
    db.execute('PRAGMA legacy_alter_table = ON');
    try {
      _runMigrations(db, fromVersion, toVersion, checkForeignKeys: true);
    } finally {
      db.execute('PRAGMA legacy_alter_table = $legacyAlter');
      db.execute('PRAGMA foreign_keys = $foreignKeys');
    }
  }

  void _runMigration(CommonDatabase db, SqlEngineMigration migration) {
    final String? table = migration.table;
    if (table == null || migration.removedColumns.isEmpty) {
      db.execute(migration.up);
      return;
    }

    final Set<String> removed = <String>{
      for (final String c in migration.removedColumns) c.toLowerCase(),
    };
    final Set<String> present = <String>{
      for (final Row r in db.select(
        'PRAGMA table_info(${quoteIdentifier(table)})',
      ))
        '${r['name']}'.toLowerCase(),
    };
    if (present.isNotEmpty && present.intersection(removed).isEmpty) {
      return; // Already removed, e.g. by hand or before a rollback.
    }

    for (final Row index in db.select(
      'PRAGMA index_list(${quoteIdentifier(table)})',
    )) {
      final String name = index['name'] as String;
      if (index['origin'] == 'c' &&
          db
              .select('PRAGMA index_info(${quoteIdentifier(name)})')
              .any((Row r) => removed.contains('${r['name']}'.toLowerCase()))) {
        db.execute('DROP INDEX ${quoteIdentifier(name)}');
      }
    }

    // Replacing a table also discards its indexes and triggers.
    final List<String> attached =
        migration.rebuildsTable
            ? <String>[
              for (final Row r in db.select(
                "SELECT sql FROM sqlite_master WHERE type IN ('index', 'trigger') "
                'AND lower(tbl_name) = lower(?) AND sql IS NOT NULL',
                <Object?>[table],
              ))
                r['sql'] as String,
            ]
            : const <String>[];
    db.execute(migration.up);
    attached.forEach(db.execute);
  }

  void _runMigrations(
    CommonDatabase db,
    int fromVersion,
    int toVersion, {
    bool checkForeignKeys = false,
  }) {
    db.execute('BEGIN IMMEDIATE');
    try {
      final int violations =
          checkForeignKeys ? db.select('PRAGMA foreign_key_check').length : 0;
      // Triggers would block or distort schema changes; rebuilt below.
      _dropSearchIndexes(db);
      for (int v = fromVersion + 1; v <= toVersion; v++) {
        final List<SqlEngineMigration> step = _migrationsFor(
          v,
          'Missing migration for version $v',
        );
        for (final SqlEngineMigration migration in step) {
          _runMigration(db, migration);
        }
        db.execute(
          'INSERT OR REPLACE INTO _migrations (version, description, applied_at, rolled_back_at) VALUES (?, ?, ?, NULL);',
          <Object?>[
            v,
            step.map((SqlEngineMigration m) => m.description).join('; '),
            DateTime.now().millisecondsSinceEpoch,
          ],
        );
        db.execute('PRAGMA user_version = $v;');
      }
      if (checkForeignKeys &&
          db.select('PRAGMA foreign_key_check').length > violations) {
        throw SqlMigrationException(
          'Migration from version $fromVersion to $toVersion would break '
          'foreign keys',
        );
      }
      _syncSearchIndexes(db);
      db.execute('COMMIT');
    } on Object catch (e) {
      if (!db.autocommit) {
        db.execute('ROLLBACK');
      }
      if (e is SqlMigrationException || e is SqlSearchException) {
        rethrow;
      }
      throw SqlMigrationException(
        'Migration failed from version $fromVersion to $toVersion',
        e,
      );
    }
  }

  /// Runs the `down` scripts of the constructor-provided [migrations] from the
  /// current `user_version` back to [targetVersion], atomically.
  ///
  /// Rolled-back versions are marked with `rolled_back_at` in `_migrations`.
  Future<void> rollbackToVersion(int targetVersion) async {
    final CommonDatabase db = _requireOpen();
    final int currentVersion = db.userVersion;

    if (targetVersion >= currentVersion || targetVersion < 0) {
      throw ArgumentError(
        'Target version must be less than the current version',
      );
    }

    db.execute('BEGIN IMMEDIATE');
    try {
      _dropSearchIndexes(db);
      for (int v = currentVersion; v > targetVersion; v--) {
        final List<SqlEngineMigration> step = _migrationsFor(
          v,
          'No rollback migration found for version $v',
        );
        for (final SqlEngineMigration migration in step.reversed) {
          db.execute(migration.down);
        }
        db.execute(
          'UPDATE _migrations SET rolled_back_at = ? WHERE version = ?',
          <Object?>[DateTime.now().millisecondsSinceEpoch, v],
        );
      }
      // An older schema may lack indexed columns; such indexes stay dropped.
      _syncSearchIndexes(db, skipMissingColumns: true);
      db.execute('PRAGMA user_version = $targetVersion;');
      db.execute('COMMIT');
    } on Object catch (e) {
      if (!db.autocommit) {
        db.execute('ROLLBACK');
      }
      if (e is SqlMigrationException) {
        rethrow;
      }
      throw SqlMigrationException(
        'Rollback to version $targetVersion failed',
        e,
      );
    }
  }

  /// Closes the connection. Safe to call more than once or before [open].
  Future<void> close() async {
    final CommonDatabase? db = _db;
    if (db == null) {
      return;
    }
    // Wait for an in-flight transaction to finish.
    if (Zone.current[_zoneKey] != true) {
      await _txLock;
    }
    _db = null;
    _txDepth = 0;
    await _updatesSub?.cancel();
    _updatesSub = null;
    try {
      db.close();
    } on Object catch (e) {
      throw SqlEngineException('Error closing database', e);
    }
  }

  /// Deletes the database file and its `-wal`/`-shm`/`-journal` siblings.
  /// The database must not be open. Not supported on web.
  static Future<void> deleteDatabase(String dbPath) =>
      deleteDatabaseFiles(dbPath);

  // ───────────────────────────── execution ─────────────────────────────

  void _emit(
    String sql,
    List<Object?> params,
    Stopwatch sw, {
    int? rowCount,
    Object? error,
  }) {
    sw.stop();
    final SqlQueryEvent event = SqlQueryEvent(
      sql: sql,
      parameters: params,
      duration: sw.elapsed,
      rowCount: rowCount,
      error: error,
    );
    if (enableLog) {
      print('[SQL] $sql');
      if (params.isNotEmpty) {
        print('Parameters: $params');
      }
      if (error != null) {
        print('Error executing SQL: $sql\nParameters: $params');
      }
    }
    try {
      onQuery?.call(event);
      if (onSlowQuery != null && sw.elapsed >= slowQueryThreshold) {
        onSlowQuery!(event);
      }
    } on Object {
      // Observer errors must never break queries.
    }
  }

  _ExecResult _execute(String sql, List<Object?> params) {
    final CommonDatabase db = _requireOpen();
    final Stopwatch sw = Stopwatch()..start();
    CommonPreparedStatement? stmt;
    try {
      stmt = db.prepare(sql);
      final ResultSet rs = stmt.select(params);
      if (rs.columnNames.isNotEmpty) {
        final List<Map<String, Object?>> rows = <Map<String, Object?>>[
          for (final Row r in rs) Map<String, Object?>.of(r),
        ];
        _emit(sql, params, sw, rowCount: rows.length);
        return (rows: rows, changes: 0, lastId: 0);
      }
      final int changes = db.updatedRows;
      final int lastId = changes > 0 ? db.lastInsertRowId : 0;
      _emit(sql, params, sw, rowCount: changes);
      return (rows: null, changes: changes, lastId: lastId);
    } on Object catch (e) {
      _emit(sql, params, sw, error: e);
      throw SqlEngineException.wrap('Error executing query: $sql', e);
    } finally {
      stmt?.close();
    }
  }

  /// Executes a raw SQL statement with bound parameters.
  ///
  /// Statements that produce rows (`SELECT`, `WITH`, `PRAGMA`, anything with
  /// `RETURNING`) return a list of row maps (passed through [mapper] if given).
  /// Other statements return the last inserted row id for `INSERT`, or the
  /// number of affected rows, when `T` is `int`.
  ///
  /// Only the first statement of [sql] is run; use [executeScript] for scripts.
  Future<T> runSql<T>(
    String sql, {
    List<Object?> positionalParams = const <Object?>[],
    T Function(List<Map<String, dynamic>>)? mapper,
  }) async {
    final _ExecResult r = _execute(sql, positionalParams);
    final List<Map<String, Object?>>? rows = r.rows;
    if (rows != null) {
      return mapper != null ? mapper(rows) : rows as T;
    }
    final String head = sql.trimLeft().toUpperCase();
    final int result =
        (head.startsWith('INSERT') || head.startsWith('REPLACE'))
            ? r.lastId
            : r.changes;
    if (T == int) {
      return result as T;
    }
    return <Map<String, int>>[
          <String, int>{'result': result},
        ]
        as T;
  }

  /// Runs one or more statements separated by `;` without parameters
  /// (DDL scripts, bulk setup).
  Future<void> executeScript(String sql) async {
    final CommonDatabase db = _requireOpen();
    final Stopwatch sw = Stopwatch()..start();
    try {
      db.execute(sql);
      _emit(sql, const <Object?>[], sw);
    } on Object catch (e) {
      _emit(sql, const <Object?>[], sw, error: e);
      throw SqlEngineException.wrap('Error executing script', e);
    }
  }

  /// Runs a query and returns all rows. Prefer [query] for typed building.
  Future<List<Map<String, dynamic>>> queryRaw(
    String sql, [
    List<dynamic> parameters = const <dynamic>[],
  ]) async => _execute(sql, parameters).rows ?? <Map<String, dynamic>>[];

  // ───────────────────────────── transactions ─────────────────────────────

  /// Runs [action] atomically. Commits when it completes, rolls back when it
  /// throws (the error is rethrown as a [SqlEngineException], typed when the
  /// cause is a constraint/busy error).
  ///
  /// Calls made *inside* [action] to `transaction` become savepoints, so they
  /// can fail and roll back independently. Concurrent top-level transactions on
  /// the same instance are queued.
  ///
  /// ```dart
  /// await db.transaction(() async {
  ///   await db.insertRow('a', {'x': 1});
  ///   try {
  ///     await db.transaction(() async => db.insertRow('a', {'x': 1})); // fails
  ///   } on SqlConstraintException { /* inner work undone, outer continues */ }
  /// }, mode: TransactionMode.immediate);
  /// ```
  Future<T> transaction<T>(
    Future<T> Function() action, {
    TransactionMode mode = TransactionMode.deferred,
  }) async {
    _requireOpen();
    if (Zone.current[_zoneKey] == true) {
      return _savepoint(action);
    }
    final Future<void> previous = _txLock;
    final Completer<void> done = Completer<void>();
    _txLock = done.future;
    await previous;
    try {
      return await Zone.current
          .fork(zoneValues: <Object?, Object?>{_zoneKey: true})
          .run(() => _topLevel(action, mode));
    } finally {
      done.complete();
    }
  }

  Future<T> _topLevel<T>(
    Future<T> Function() action,
    TransactionMode mode,
  ) async {
    final CommonDatabase db = _requireOpen();
    _execute('BEGIN ${mode.sql}', const <Object?>[]);
    _txDepth = 1;
    try {
      final T result = await action();
      _execute('COMMIT', const <Object?>[]);
      return result;
    } on Object catch (e) {
      if (!db.autocommit) {
        db.execute('ROLLBACK');
      }
      throw SqlEngineException.wrap('Transaction failed, rolled back', e);
    } finally {
      _txDepth = 0;
    }
  }

  Future<T> _savepoint<T>(Future<T> Function() action) async {
    final CommonDatabase db = _requireOpen();
    final String name = 'sp_${_txDepth + 1}';
    _execute('SAVEPOINT $name', const <Object?>[]);
    _txDepth++;
    try {
      final T result = await action();
      _execute('RELEASE $name', const <Object?>[]);
      return result;
    } on Object catch (e) {
      if (!db.autocommit) {
        db.execute('ROLLBACK TO $name');
        db.execute('RELEASE $name');
      }
      throw SqlEngineException.wrap('Transaction failed, rolled back', e);
    } finally {
      _txDepth--;
    }
  }

  // ───────────────────────────── query building ─────────────────────────────

  ({String sql, List<Object?> params}) _buildSelect(
    String table, {
    List<String>? columns,
    String? select,
    Where? where,
    List<OrderBy>? orderBy,
    List<String>? groupBy,
    int? limit,
    int? offset,
    bool distinct = false,
  }) {
    final StringBuffer sb = StringBuffer('SELECT ');
    if (distinct) {
      sb.write('DISTINCT ');
    }
    sb.write(
      select ??
          (columns == null || columns.isEmpty
              ? '*'
              : columns.map(quoteIdentifier).join(', ')),
    );
    sb.write(' FROM ${quoteIdentifier(table)}');
    final List<Object?> params = <Object?>[];
    if (where != null) {
      sb.write(' WHERE ${where.sql}');
      params.addAll(where.params);
    }
    if (groupBy != null && groupBy.isNotEmpty) {
      sb.write(' GROUP BY ${groupBy.map(quoteIdentifier).join(', ')}');
    }
    if (orderBy != null && orderBy.isNotEmpty) {
      sb.write(' ORDER BY ${orderBy.map((OrderBy o) => o.toSql()).join(', ')}');
    }
    if (limit != null || offset != null) {
      if (limit != null && limit < 0 || offset != null && offset < 0) {
        throw ArgumentError('limit and offset must not be negative');
      }
      sb.write(' LIMIT ?');
      params.add(limit ?? -1);
      if (offset != null) {
        sb.write(' OFFSET ?');
        params.add(offset);
      }
    }
    return (sql: sb.toString(), params: params);
  }

  /// Selects rows from [table] with a bound-parameter query builder.
  ///
  /// ```dart
  /// // offset pagination
  /// await db.query('posts', orderBy: [OrderBy.desc('id')], limit: 20, offset: 40);
  /// // keyset pagination (stable and O(log n) for deep pages)
  /// await db.query('posts',
  ///     where: Where.lt('id', lastSeenId), orderBy: [OrderBy.desc('id')], limit: 20);
  /// ```
  Future<List<Map<String, Object?>>> query(
    String table, {
    List<String>? columns,
    Where? where,
    List<OrderBy>? orderBy,
    List<String>? groupBy,
    int? limit,
    int? offset,
    bool distinct = false,
  }) async {
    final ({String sql, List<Object?> params}) q = _buildSelect(
      table,
      columns: columns,
      where: where,
      orderBy: orderBy,
      groupBy: groupBy,
      limit: limit,
      offset: offset,
      distinct: distinct,
    );
    return _execute(q.sql, q.params).rows!;
  }

  /// `SELECT COUNT(*)` for [table], optionally filtered.
  Future<int> count(String table, {Where? where}) async {
    final ({String sql, List<Object?> params}) q = _buildSelect(
      table,
      select: 'COUNT(*) AS c',
      where: where,
    );
    return _execute(q.sql, q.params).rows!.first['c']! as int;
  }

  /// Whether at least one row matches.
  Future<bool> exists(String table, {Where? where}) async {
    final ({String sql, List<Object?> params}) q = _buildSelect(
      table,
      select: '1',
      where: where,
      limit: 1,
    );
    return _execute(q.sql, q.params).rows!.isNotEmpty;
  }

  /// Computes `SUM`/`AVG`/`MIN`/`MAX`/`TOTAL` of [column]. Returns `null` when
  /// there are no non-null values (except [AggregateFn.total]).
  Future<num?> aggregate(
    String table,
    AggregateFn fn,
    String column, {
    Where? where,
  }) async {
    final ({String sql, List<Object?> params}) q = _buildSelect(
      table,
      select: '${fn.name.toUpperCase()}(${quoteIdentifier(column)}) AS v',
      where: where,
    );
    return _execute(q.sql, q.params).rows!.first['v'] as num?;
  }

  /// Lazily streams the rows of [sql] using a cursor, so memory stays flat for
  /// very large result sets. The statement is closed when the stream is done
  /// or cancelled.
  ///
  /// ```dart
  /// await for (final row in db.queryStream('SELECT * FROM events')) { … }
  /// ```
  Stream<Map<String, Object?>> queryStream(
    String sql, [
    List<Object?> parameters = const <Object?>[],
  ]) {
    late StreamController<Map<String, Object?>> controller;
    CommonPreparedStatement? stmt;
    IteratingCursor? cursor;
    final Stopwatch sw = Stopwatch();
    int n = 0;
    Object? failure;
    bool finished = false;
    bool pumping = false;

    void finish() {
      if (finished) {
        return;
      }
      finished = true;
      stmt?.close();
      stmt = null;
      _emit(sql, parameters, sw, rowCount: n, error: failure);
    }

    // Emits bounded slices and yields to the event loop between them, so the
    // consumer's backpressure (pause) is honoured and memory stays flat.
    Future<void> pump() async {
      if (pumping) {
        return;
      }
      pumping = true;
      try {
        while (!finished && controller.hasListener && !controller.isPaused) {
          for (int i = 0; i < _streamSlice; i++) {
            if (!cursor!.moveNext()) {
              finish();
              await controller.close();
              return;
            }
            n++;
            controller.add(Map<String, Object?>.of(cursor!.current));
          }
          await Future<void>.delayed(Duration.zero);
        }
      } on Object catch (e, st) {
        failure = e;
        finish();
        controller.addError(
          SqlEngineException.wrap('Error executing query: $sql', e),
          st,
        );
        await controller.close();
      } finally {
        pumping = false;
      }
    }

    controller = StreamController<Map<String, Object?>>(
      onListen: () {
        sw.start();
        try {
          stmt = _requireOpen().prepare(sql);
          cursor = stmt!.selectCursor(parameters);
        } on Object catch (e, st) {
          failure = e;
          finish();
          controller
            ..addError(
              e is SqlEngineException
                  ? e
                  : SqlEngineException.wrap('Error executing query: $sql', e),
              st,
            )
            ..close();
          return;
        }
        unawaited(pump());
      },
      onResume: () => unawaited(pump()),
      onCancel: finish,
    );
    return controller.stream;
  }

  // ───────────────────────────── writes ─────────────────────────────

  String _insertSql(
    String table,
    List<String> cols,
    ConflictAlgorithm conflict,
  ) {
    if (cols.isEmpty) {
      return '${conflict.verb} INTO ${quoteIdentifier(table)} DEFAULT VALUES';
    }
    return '${conflict.verb} INTO ${quoteIdentifier(table)} '
        '(${cols.map(quoteIdentifier).join(', ')}) '
        'VALUES (${List<String>.filled(cols.length, '?').join(', ')})';
  }

  /// Inserts one row and returns its rowid (0 when ignored by
  /// [ConflictAlgorithm.ignore]).
  Future<int> insertRow(
    String table,
    Map<String, Object?> values, {
    ConflictAlgorithm conflict = ConflictAlgorithm.abort,
  }) async {
    final List<String> cols = values.keys.toList();
    final _ExecResult r = _execute(
      _insertSql(table, cols, conflict),
      cols.map((String c) => values[c]).toList(),
    );
    return r.lastId;
  }

  /// Inserts many rows in a single transaction re-using one prepared
  /// statement (fast for bulk loads). All rows must have the same keys.
  /// Returns the number of rows inserted.
  Future<int> insertAll(
    String table,
    List<Map<String, Object?>> rows, {
    ConflictAlgorithm conflict = ConflictAlgorithm.abort,
  }) async {
    if (rows.isEmpty) {
      return 0;
    }
    final List<String> cols = rows.first.keys.toList();
    return _batch(_insertSql(table, cols, conflict), rows, cols);
  }

  /// Inserts [rows], updating them on conflict of [conflictColumns].
  /// [updateColumns] defaults to every non-conflict column; when that set is
  /// empty the conflicting row is left untouched.
  Future<int> upsertAll(
    String table,
    List<Map<String, Object?>> rows, {
    required List<String> conflictColumns,
    List<String>? updateColumns,
  }) async {
    if (rows.isEmpty) {
      return 0;
    }
    if (conflictColumns.isEmpty) {
      throw ArgumentError('conflictColumns must not be empty');
    }
    final List<String> cols = rows.first.keys.toList();
    final List<String> update =
        updateColumns ??
        cols.where((String c) => !conflictColumns.contains(c)).toList();
    final String action =
        update.isEmpty
            ? 'DO NOTHING'
            : 'DO UPDATE SET ${update.map((String c) => '${quoteIdentifier(c)} = excluded.${quoteIdentifier(c)}').join(', ')}';
    final String sql =
        '${_insertSql(table, cols, ConflictAlgorithm.abort)} '
        'ON CONFLICT(${conflictColumns.map(quoteIdentifier).join(', ')}) $action';
    return _batch(sql, rows, cols);
  }

  Future<int> _batch(
    String sql,
    List<Map<String, Object?>> rows,
    List<String> cols,
  ) async {
    final CommonDatabase db = _requireOpen();
    final Set<String> keySet = cols.toSet();
    return transaction<int>(() async {
      final Stopwatch sw = Stopwatch()..start();
      int total = 0;
      CommonPreparedStatement? stmt;
      try {
        stmt = db.prepare(sql);
        for (final Map<String, Object?> row in rows) {
          if (row.length != keySet.length || !keySet.containsAll(row.keys)) {
            throw ArgumentError(
              'All rows must have the same keys: expected $cols, got ${row.keys.toList()}',
            );
          }
          stmt.execute(cols.map((String c) => row[c]).toList());
          total += db.updatedRows;
        }
        _emit(sql, <Object?>['<${rows.length} rows>'], sw, rowCount: total);
        return total;
      } on Object catch (e) {
        // Batch parameters can contain sensitive BLOBs and JSON. sqlite3 errors
        // retain the last row's bound values, even though batch events do not.
        final Object safeError =
            e is SqliteException
                ? SqliteException(
                  extendedResultCode: e.extendedResultCode,
                  message: e.message,
                  causingStatement: e.causingStatement,
                  operation: e.operation,
                  offset: e.offset,
                )
                : e;
        _emit(sql, const <Object?>[], sw, error: safeError);
        if (e is ArgumentError) {
          rethrow;
        }
        throw SqlEngineException.wrap('Error executing query: $sql', safeError);
      } finally {
        stmt?.close();
      }
    });
  }

  /// `UPDATE table SET values WHERE …`; returns affected rows.
  /// Pass `Where.all()` to update every row explicitly.
  Future<int> updateWhere(
    String table,
    Map<String, Object?> values,
    Where where,
  ) async {
    if (values.isEmpty) {
      throw ArgumentError('values must not be empty');
    }
    final String sets = values.keys
        .map((String c) => '${quoteIdentifier(c)} = ?')
        .join(', ');
    return _execute(
      'UPDATE ${quoteIdentifier(table)} SET $sets WHERE ${where.sql}',
      <Object?>[...values.values, ...where.params],
    ).changes;
  }

  /// `DELETE FROM table WHERE …`; returns affected rows.
  /// Pass `Where.all()` to delete every row explicitly.
  Future<int> deleteWhere(String table, Where where) async =>
      _execute(
        'DELETE FROM ${quoteIdentifier(table)} WHERE ${where.sql}',
        where.params,
      ).changes;

  /// Removes all rows of [table] and resets its `AUTOINCREMENT` counter.
  Future<void> truncate(String table) async {
    await transaction<void>(() async {
      _execute('DELETE FROM ${quoteIdentifier(table)}', const <Object?>[]);
      final bool hasSeq =
          _execute(
            "SELECT 1 FROM sqlite_master WHERE name = 'sqlite_sequence'",
            const <Object?>[],
          ).rows!.isNotEmpty;
      if (hasSeq) {
        _execute('DELETE FROM sqlite_sequence WHERE name = ?', <Object?>[
          table,
        ]);
      }
    });
  }

  /// Permanently removes soft-deleted rows (`deleted_at` set), optionally only
  /// those deleted before [olderThan]. Returns the number of purged rows.
  Future<int> purgeDeleted(
    String table, {
    DateTime? olderThan,
    String column = 'deleted_at',
  }) => deleteWhere(
    table,
    olderThan == null
        ? Where.isNotNull(column)
        : Where.isNotNull(column) &
            Where.lt(column, olderThan.millisecondsSinceEpoch),
  );

  /// Deletes every row of [table].
  Future<void> flush(String table) async {
    try {
      await deleteWhere(table, const Where.all());
    } on Object catch (e) {
      throw SqlEngineException.wrap('Error flushing $table', e);
    }
  }

  // ───────────────────────────── reactive ─────────────────────────────

  StreamController<String> _ensureChanges() =>
      _changes ??= StreamController<String>.broadcast(
        onListen: () {
          _updatesSub = _requireOpen().updates.listen(
            (SqliteUpdate u) => _changes?.add(u.tableName.toLowerCase()),
          );
        },
        onCancel: () async {
          await _updatesSub?.cancel();
          _updatesSub = null;
        },
      );

  /// Emits the (lower-case) name of every table that is written to, optionally
  /// restricted to [tables]. Uses SQLite's update hook, so it only sees
  /// changes made through *this* connection.
  Stream<String> tableChanges({Iterable<String>? tables}) {
    final Set<String>? filter =
        tables?.map((String t) => t.toLowerCase()).toSet();
    final Stream<String> s = _ensureChanges().stream;
    return filter == null ? s : s.where(filter.contains);
  }

  /// A live query: emits the result of [sql] immediately and again (debounced
  /// by [debounce], and only once any open transaction ended) whenever one of
  /// [tables] changes.
  ///
  /// ```dart
  /// db.watch('SELECT * FROM todos ORDER BY id', tables: ['todos'])
  ///   .listen((rows) => setState(() => _rows = rows));
  /// ```
  Stream<T> watch<T>(
    String sql, {
    required Iterable<String> tables,
    List<Object?> parameters = const <Object?>[],
    T Function(List<Map<String, Object?>> rows)? mapper,
    Duration debounce = const Duration(milliseconds: 10),
  }) {
    late StreamController<T> controller;
    StreamSubscription<String>? sub;
    Timer? timer;
    bool disposed = false;

    void emit() {
      if (disposed || !isOpen) {
        return;
      }
      try {
        final List<Map<String, Object?>> rows =
            _execute(sql, parameters).rows ?? <Map<String, Object?>>[];
        controller.add(mapper != null ? mapper(rows) : rows as T);
      } on Object catch (e, st) {
        controller.addError(e, st);
      }
    }

    void schedule() {
      timer?.cancel();
      timer = Timer(debounce, () {
        if (disposed || !isOpen) {
          return;
        }
        if (!_requireOpen().autocommit) {
          schedule(); // wait until the writer's transaction finished
          return;
        }
        emit();
      });
    }

    controller = StreamController<T>(
      onListen: () {
        sub = tableChanges(tables: tables).listen((_) => schedule());
        emit();
      },
      onCancel: () async {
        disposed = true;
        timer?.cancel();
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  // ───────────────────────────── operations ─────────────────────────────

  /// Runs `PRAGMA integrity_check`; returns the list of problems (empty = ok).
  Future<List<String>> integrityCheck() async {
    final List<Map<String, Object?>> rows =
        _execute('PRAGMA integrity_check', const <Object?>[]).rows!;
    final List<String> msgs =
        rows.map((Map<String, Object?> r) => '${r.values.first}').toList();
    return msgs.length == 1 && msgs.first == 'ok' ? <String>[] : msgs;
  }

  /// Runs `PRAGMA foreign_key_check`; returns violating rows (empty = ok).
  Future<List<Map<String, Object?>>> foreignKeyCheck() async =>
      _execute('PRAGMA foreign_key_check', const <Object?>[]).rows!;

  /// Rebuilds the database file, reclaiming free pages. Must not be called in
  /// a transaction.
  Future<void> vacuum() async => _execute('VACUUM', const <Object?>[]);

  /// Gathers planner statistics (`ANALYZE`).
  Future<void> analyze() async => _execute('ANALYZE', const <Object?>[]);

  /// Runs `PRAGMA optimize`; call before closing long-lived connections.
  Future<void> optimize() async =>
      _execute('PRAGMA optimize', const <Object?>[]);

  /// Writes a consistent, compacted copy of the database to [path]
  /// (`VACUUM INTO`). [path] must not exist. Not supported on web.
  Future<void> backupTo(String path) async {
    if (isInTransaction) {
      throw SqlEngineException('backupTo cannot run inside a transaction');
    }
    _execute('VACUUM INTO ?', <Object?>[path]);
  }

  /// Compares the live schema with the registered tables' `CREATE TABLE`
  /// statements for the current [version] and returns human-readable
  /// differences (empty = schema matches). Not supported on web.
  Future<List<String>> validateSchema() async {
    final CommonDatabase live = _requireOpen();
    final CommonDatabase mem = await _driverFactory.open(':memory:');
    final List<String> problems = <String>[];
    try {
      for (final SqlEngineTable t in _tableObjects) {
        mem.execute(t.createSqlFor(version));
        Map<String, Row> cols(CommonDatabase d) => <String, Row>{
          for (final Row r in d.select(
            'PRAGMA table_info(${quoteIdentifier(t.tableName)})',
          ))
            r['name'] as String: r,
        };
        final Map<String, Row> expected = cols(mem);
        final Map<String, Row> actual = cols(live);
        if (actual.isEmpty) {
          problems.add('Table ${t.tableName} is missing');
          continue;
        }
        for (final MapEntry<String, Row> e in expected.entries) {
          final Row? a = actual[e.key];
          if (a == null) {
            problems.add('${t.tableName}.${e.key} is missing');
            continue;
          }
          if ('${a['type']}'.toLowerCase() !=
              '${e.value['type']}'.toLowerCase()) {
            problems.add(
              '${t.tableName}.${e.key} type is ${a['type']}, expected ${e.value['type']}',
            );
          }
          if (a['notnull'] != e.value['notnull']) {
            problems.add('${t.tableName}.${e.key} nullability differs');
          }
          if (a['pk'] != e.value['pk']) {
            problems.add('${t.tableName}.${e.key} primary-key flag differs');
          }
        }
        for (final String name in actual.keys) {
          if (!expected.containsKey(name)) {
            problems.add('${t.tableName}.$name is not in the schema');
          }
        }
      }
    } finally {
      mem.close();
    }
    return problems;
  }

  // ───────────────────────────── FTS5 ─────────────────────────────

  /// Creates an FTS5 virtual table.
  ///
  /// For a model's columns prefer `@SqlSearchable`, which also keeps the index
  /// in sync.
  void createFTSTable({
    required String tableName,
    required List<String> columns,
    bool contentless = false,
    String? externalContentTable,
    String? tokenize,
    String? prefix, // e.g. '2,3'
  }) {
    final String sql = ftsCreateSql(
      tableName: tableName,
      columns: columns,
      contentless: contentless,
      externalContentTable: externalContentTable,
      tokenize: tokenize,
      prefix: prefix,
    );

    if (enableLog) {
      print('[SQL][FTS5] $sql');
    }
    _requireOpen().execute(sql);
  }

  /// Whether this SQLite build has FTS5.
  bool get fts5Supported {
    final CommonDatabase db = _requireOpen();
    // Builds can omit compile options, so also ask for the module itself.
    if (db
        .select("SELECT 1 FROM pragma_module_list WHERE name = 'fts5'")
        .isNotEmpty) {
      return true;
    }
    final ResultSet result = db.select('PRAGMA compile_options;');
    return result.any(
      (Row row) =>
          row.values.any((Object? v) => v.toString().contains('ENABLE_FTS5')),
    );
  }

  /// Alias for [fts5Supported].
  bool isFTS5Available() => fts5Supported;

  // ───────────────────────────── full-text search ─────────────────────────────

  /// Full-text searches a table annotated with `@SqlSearchable`, most relevant
  /// first.
  ///
  /// [query] is plain text unless [mode] is [SqlSearchMode.advanced]; a query
  /// without any word returns no results. [where] filters on the table's
  /// columns, and soft-deleted rows are skipped unless [includeDeleted].
  ///
  /// Generated models have a typed `search<Model>s` equivalent.
  ///
  /// ```dart
  /// final hits = await db.search('products', 'wireless head',
  ///     mode: SqlSearchMode.prefix,
  ///     where: Where.lt('price', 100),
  ///     highlight: const SqlHighlight());
  /// ```
  ///
  /// Throws [SqlSearchException] if [table] has no search index and
  /// [SqlSearchQueryException] for invalid advanced syntax.
  Future<List<SqlSearchResult<Map<String, Object?>>>> search(
    String table,
    String query, {
    int limit = 20,
    int offset = 0,
    Where? where,
    SqlSearchMode mode = SqlSearchMode.keywords,
    bool includeDeleted = false,
    SqlHighlight? highlight,
    SqlSnippet? snippet,
  }) async {
    _requireOpen();
    if (limit < 0 || offset < 0) {
      throw ArgumentError('limit and offset must not be negative');
    }
    if (snippet != null && (snippet.maxTokens < 1 || snippet.maxTokens > 64)) {
      throw ArgumentError.value(
        snippet.maxTokens,
        'maxTokens',
        'Must be from 1 to 64',
      );
    }
    final SqlEngineTable tbl = _searchableTable(table);
    final SqlSearchable config = tbl.searchable!;
    final String? match = searchMatchExpression(
      query,
      mode,
      tokenizer: config.tokenizer,
    );
    if (match == null) {
      return <SqlSearchResult<Map<String, Object?>>>[];
    }

    final String source = quoteIdentifier(tbl.tableName);
    final String fts = quoteIdentifier(searchIndexName(tbl.tableName));
    final List<Object?> params = <Object?>[
      for (final String c in config.columns) config.weights[c] ?? 1.0,
    ];
    final List<String> select = <String>[
      'rowid AS _se_rowid',
      'bm25($fts, ${List<String>.filled(config.columns.length, '?').join(', ')}) AS _se_rank',
    ];
    for (int i = 0; i < config.columns.length; i++) {
      if (highlight != null) {
        select.add('highlight($fts, $i, ?, ?) AS _se_h$i');
        params.addAll(<Object?>[highlight.start, highlight.end]);
      }
      if (snippet != null) {
        select.add('snippet($fts, $i, ?, ?, ?, ?) AS _se_s$i');
        params.addAll(<Object?>[
          snippet.start,
          snippet.end,
          snippet.ellipsis,
          snippet.maxTokens,
        ]);
      }
    }
    params.add(match);

    // The FTS columns stay inside the subquery, so the unqualified column names
    // of a [Where] resolve to the content table.
    final List<String> filters = <String>[
      if (where != null) '(${where.sql})',
      if (!includeDeleted && tbl.searchSoftDeleteColumn != null)
        '$source.${quoteIdentifier(tbl.searchSoftDeleteColumn!)} IS NULL',
    ];
    params.addAll(<Object?>[...?where?.params, limit, offset]);
    final String sql =
        'SELECT $source.*, _se_match.* FROM '
        '(SELECT ${select.join(', ')} FROM $fts WHERE $fts MATCH ?) AS _se_match '
        'JOIN $source ON $source.${quoteIdentifier(tbl.searchRowIdColumn)} = _se_match._se_rowid '
        '${filters.isEmpty ? '' : 'WHERE ${filters.join(' AND ')} '}'
        'ORDER BY _se_match._se_rank, _se_match._se_rowid LIMIT ? OFFSET ?';

    final List<Map<String, Object?>> rows;
    try {
      rows = _execute(sql, params).rows!;
    } on SqlEngineException catch (e) {
      if (mode == SqlSearchMode.advanced && !_isValidMatch(fts, match)) {
        throw SqlSearchQueryException('Invalid FTS5 query: $query', e.cause);
      }
      rethrow;
    }

    Map<String, String> texts(Map<String, Object?> row, String key) =>
        <String, String>{
          for (int i = 0; i < config.columns.length; i++)
            if (row['$key$i'] != null) config.columns[i]: '${row['$key$i']}',
        };

    return <SqlSearchResult<Map<String, Object?>>>[
      for (final Map<String, Object?> row in rows)
        SqlSearchResult<Map<String, Object?>>(
          // bm25 is smaller for better matches.
          score: -(row['_se_rank']! as num).toDouble(),
          highlights: texts(row, '_se_h'),
          snippets: texts(row, '_se_s'),
          model: row..removeWhere((String k, _) => k.startsWith('_se_')),
        ),
    ];
  }

  /// Re-indexes every row of a searchable [table].
  ///
  /// Only needed after the table was written by something that bypassed the
  /// triggers, such as another tool using `INSERT OR REPLACE` with
  /// `recursive_triggers` off.
  Future<void> rebuildSearchIndex(String table) async {
    _requireOpen();
    final String fts = quoteIdentifier(
      searchIndexName(_searchableTable(table).tableName),
    );
    _execute("INSERT INTO $fts ($fts) VALUES ('rebuild')", const <Object?>[]);
  }

  bool get _usesSearch =>
      _tableObjects.any((SqlEngineTable t) => t.searchable != null);

  SqlEngineTable _searchableTable(String table) => _tableObjects.firstWhere(
    (SqlEngineTable t) => t.tableName == table && t.searchable != null,
    orElse:
        () =>
            throw SqlSearchException(
              'Table "$table" is not registered as searchable. Annotate its '
              'model with @SqlSearchable and register the table.',
            ),
  );

  bool _isValidMatch(String fts, String match) {
    try {
      _requireOpen().select(
        'SELECT rowid FROM $fts WHERE $fts MATCH ? LIMIT 1',
        <Object?>[match],
      );
      return true;
    } on SqliteException {
      return false;
    }
  }

  bool _objectExists(CommonDatabase db, String name) =>
      db.select('SELECT 1 FROM sqlite_master WHERE name = ?', <Object?>[
        name,
      ]).isNotEmpty;

  /// The DDL the index of [table] was built from, or `null` if there is none.
  String? _indexDefinition(CommonDatabase db, String table) {
    if (!_objectExists(db, searchRegistryTable)) {
      return null;
    }
    final ResultSet rows = db.select(
      'SELECT definition FROM $searchRegistryTable WHERE table_name = ?',
      <Object?>[table],
    );
    return rows.isEmpty ? null : rows.first['definition'] as String;
  }

  void _dropSearchIndex(CommonDatabase db, String table) {
    for (final String trigger in searchTriggerNames(table)) {
      db.execute('DROP TRIGGER IF EXISTS ${quoteIdentifier(trigger)}');
    }
    // A virtual table cannot be dropped without its module; keep the record of
    // owning it, so that a build with FTS5 can finish the job.
    if (!fts5Supported) {
      return;
    }
    db.execute(
      'DROP TABLE IF EXISTS ${quoteIdentifier(searchIndexName(table))}',
    );
    db.execute(
      'DELETE FROM $searchRegistryTable WHERE table_name = ?',
      <Object?>[table],
    );
  }

  void _dropSearchIndexes(CommonDatabase db) {
    for (final SqlEngineTable tbl in _tableObjects) {
      if (_indexDefinition(db, tbl.tableName) != null) {
        _dropSearchIndex(db, tbl.tableName);
      }
    }
  }

  /// Brings the indexes of an already up-to-date schema in line with the
  /// annotations, taking the write lock only when something has to change.
  void _refreshSearchIndexes(CommonDatabase db) {
    if (!_syncSearchIndexes(db, apply: false)) {
      return;
    }
    db.execute('BEGIN IMMEDIATE');
    try {
      _syncSearchIndexes(db);
      db.execute('COMMIT');
    } on Object {
      if (!db.autocommit) {
        db.execute('ROLLBACK');
      }
      rethrow;
    }
  }

  /// Creates, rebuilds (with backfill) or removes search indexes so they match
  /// the registered tables. Returns whether anything differed; with
  /// [apply] `false` nothing is written.
  bool _syncSearchIndexes(
    CommonDatabase db, {
    bool apply = true,
    bool skipMissingColumns = false,
  }) {
    if (!_usesSearch && !_objectExists(db, searchRegistryTable)) {
      return false;
    }
    bool differs = false;
    for (final SqlEngineTable tbl in _tableObjects) {
      final String name = tbl.tableName;
      final String? current = _indexDefinition(db, name);
      final SqlSearchable? config = tbl.searchable;
      if (config == null) {
        if (current != null) {
          differs = true;
          if (apply) {
            _dropSearchIndex(db, name);
          }
        }
        continue;
      }
      final String? invalid = searchableError(config);
      if (invalid != null) {
        throw SqlSearchException('Table "$name": $invalid');
      }
      final ResultSet columns = db.select(
        'PRAGMA table_info(${quoteIdentifier(name)})',
      );
      if (columns.isEmpty) {
        continue; // Created by a later migration.
      }
      final Set<Object?> present = <Object?>{
        for (final Row r in columns) r['name'],
      };
      if (!present.containsAll(config.columns)) {
        if (skipMissingColumns) {
          continue;
        }
        throw SqlSearchException(
          'Table "$name" lacks some searchable columns '
          '(${config.columns.join(', ')}). Add a migration for them.',
        );
      }
      final List<Row> keys = columns.where((Row r) => r['pk'] != 0).toList();
      if (keys.length != 1 ||
          keys.single['name'] != tbl.searchRowIdColumn ||
          '${keys.single['type']}'.toLowerCase() != 'integer') {
        throw SqlSearchException(
          'Table "$name" needs "${tbl.searchRowIdColumn}" as its single '
          'INTEGER PRIMARY KEY to be searchable.',
        );
      }

      final List<String> ddl = searchIndexDdl(
        name,
        tbl.searchRowIdColumn,
        config,
      );
      final String definition = ddl.join('\n');
      final String index = searchIndexName(name);
      if (current == definition &&
          <String>[
            index,
            ...searchTriggerNames(name),
          ].every((String o) => _objectExists(db, o))) {
        continue;
      }
      if (current == null) {
        for (final String o in <String>[index, ...searchTriggerNames(name)]) {
          if (_objectExists(db, o)) {
            throw SqlSearchException(
              'Cannot create the search index of "$name": "$o" already exists '
              'and was not created by sql_engine.',
            );
          }
        }
      }
      differs = true;
      if (!apply) {
        continue;
      }
      if (enableLog) {
        print('[SQL][FTS5] Building search index "$index"');
      }
      db.execute(
        'CREATE TABLE IF NOT EXISTS $searchRegistryTable '
        '(table_name TEXT NOT NULL PRIMARY KEY, definition TEXT NOT NULL)',
      );
      _dropSearchIndex(db, name);
      ddl.forEach(db.execute);
      final String fts = quoteIdentifier(index);
      db.execute("INSERT INTO $fts ($fts) VALUES ('rebuild')");
      db.execute(
        'INSERT INTO $searchRegistryTable (table_name, definition) VALUES (?, ?)',
        <Object?>[name, definition],
      );
    }
    return differs;
  }
}
