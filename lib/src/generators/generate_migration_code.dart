import '../classes/sql_engine_migration.dart';

/// Convert a list of SqlEngineMigration objects into Dart source code
/// that can be embedded into a generated table class.
String generateMigrationCode(List<SqlEngineMigration> migrations) {
  final List<String> lines = <String>[];

  String literal(String s) =>
      "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

  for (final SqlEngineMigration migration in migrations) {
    final String removal =
        migration.removedColumns.isEmpty
            ? ''
            : '''
      table: ${literal(migration.table!)},
      removedColumns: <String>[${migration.removedColumns.map(literal).join(', ')}],
      rebuildsTable: ${migration.rebuildsTable},
''';
    lines.add('''
    const SqlEngineMigration(
      version: ${migration.version},
      up: r"""${migration.up.trim()}""",
      down: r"""${migration.down.trim()}""",
      description: '${migration.description}',
$removal    ),
''');
  }

  return lines.join();
}
