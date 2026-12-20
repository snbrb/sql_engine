// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// ignore_for_file: type=lint, unnecessary_brace_in_string_interps,  unused_element, unnecessary_null_comparison, unnecessary_cast, invalid_null_aware_operator

part of 'app_database.dart';

// **************************************************************************
// SqlDatabaseGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND

class $AppDatabase extends SqlEngineDatabase {
  $AppDatabase({
    String dbPath = ':memory:',
    JournalMode mode = JournalMode.delete,
    bool enableLog = true,
    bool foreignKeys = true,
    Duration busyTimeout = const Duration(seconds: 5),
    Map<String, Object> pragmas = const <String, Object>{},
    void Function(SqlQueryEvent event)? onQuery,
    void Function(SqlQueryEvent event)? onSlowQuery,
    Duration slowQueryThreshold = const Duration(milliseconds: 200),
  }) : super(
         dbPath: dbPath,
         version: 1,
         mode: mode,
         migrations: _migrations,
         enableLog: enableLog,
         foreignKeys: foreignKeys,
         busyTimeout: busyTimeout,
         pragmas: pragmas,
         onQuery: onQuery,
         onSlowQuery: onSlowQuery,
         slowQueryThreshold: slowQueryThreshold,
       ) {
    registerTable(_tables);
  }

  static const List<SqlEngineTable> _tables = [
    UserTable(),
    OrderTable(),
    OrderItemTable(),
  ];

  static final List<SqlEngineMigration> _migrations = [
    ...UserTable.migrations,
    ...OrderTable.migrations,
    ...OrderItemTable.migrations,
  ];
}
