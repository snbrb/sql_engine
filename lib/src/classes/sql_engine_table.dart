/// Base class of generated `<Model>Table` classes: describes how to create a
/// table at every schema version.
abstract class SqlEngineTable {
  /// table name
  final String tableName;

  /// Full history of CREATE TABLE scripts – must include *every* version.
  Map<int, String> get createTableHistory => <int, String>{};

  /// `CREATE INDEX` statements run after table creation.
  List<String> get createIndexes => <String>[];

  /// Latest version’s script (handy for ad‑hoc use).
  String get createTable => createTableHistory[createTableHistory.keys.last]!;

  /// Utility – pick the script for a specific version, or throw.
  String createSqlFor(int version) =>
      createTableHistory[version] ??
      (throw ArgumentError('No CREATE TABLE for $tableName version $version'));

  /// optional seed data
  List<Map<String, dynamic>> get initialSeedData => <Map<String, dynamic>>[];

  //String get createTable => '';

  /// Creates a table description.
  const SqlEngineTable({required this.tableName});
}
