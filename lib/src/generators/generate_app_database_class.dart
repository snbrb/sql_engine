/// generate app database class
String generateAppDatabaseClass({
  required String dbClassName,
  required int version,
  required String tableList,
  required String migrationList,
}) => '''
// GENERATED CODE - DO NOT MODIFY BY HAND

class \$$dbClassName extends SqlEngineDatabase {
  \$$dbClassName({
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
          version: $version,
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
    $tableList
  ];

  static final List<SqlEngineMigration> _migrations = [
    $migrationList
  ];
}
''';
