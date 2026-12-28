import '../annotations/sql_searchable.dart';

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

  /// Full-text search configuration, or `null` when the table is not
  /// searchable.
  SqlSearchable? get searchable => null;

  /// The integer primary key the search index refers to.
  String get searchRowIdColumn => 'id';

  /// Column marking soft-deleted rows, which searches skip by default.
  String? get searchSoftDeleteColumn => null;

  /// Creates a table description.
  const SqlEngineTable({required this.tableName});
}
