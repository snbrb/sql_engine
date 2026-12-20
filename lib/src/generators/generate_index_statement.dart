import '../annotations/sql_index.dart';
import '../query/sql_identifier.dart';

List<String> generateIndexStatements(
  String tableName,
  List<SqlIndex> indexes,
) =>
    indexes.map((SqlIndex index) {
      final String cols = index.columns.map(quoteIdentifier).join(', ');
      return 'CREATE INDEX ${quoteIdentifier(index.name)} ON ${quoteIdentifier(tableName)} ($cols);';
    }).toList();
