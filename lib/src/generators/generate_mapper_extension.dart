import '../../sql_engine.dart';
import '../utils/string_utils.dart';

String generateMapperExtension(String className, List<SqlColumn> columns) {
  final StringBuffer fromBuffer = StringBuffer();
  final StringBuffer toBuffer = StringBuffer();

  for (final SqlColumn col in columns) {
    final String name = col.name;
    final String dartKey = StringUtils.snakeToCamel(name);
    final String dartType = StringUtils.inferDartType(col);
    final bool nullable = col.nullable;

    if (dartType == 'bool') {
      fromBuffer.writeln(
        nullable
            ? "      $dartKey: SqlCodec.toBool(row['$name']),"
            : "      $dartKey: SqlCodec.toBool(row['$name']) ?? false,",
      );
      toBuffer.writeln("      '$name': SqlCodec.fromBool($dartKey),");
      continue;
    }

    if (col.type == SqlType.date) {
      fromBuffer.writeln(
        nullable
            ? "      $dartKey: SqlCodec.toDate(row['$name']),"
            : "      $dartKey: SqlCodec.toDate(row['$name']) ?? DateTime.fromMillisecondsSinceEpoch(0),",
      );
      toBuffer.writeln("      '$name': SqlCodec.fromDate($dartKey),");
      continue;
    }

    if (dartType == 'double') {
      fromBuffer.writeln(
        nullable
            ? "      $dartKey: (row['$name'] as num?)?.toDouble(),"
            : "      $dartKey: (row['$name'] as num).toDouble(),",
      );
      toBuffer.writeln("      '$name': $dartKey,");
      continue;
    }

    if (dartType == 'List<int>') {
      fromBuffer.writeln(
        nullable
            ? "      $dartKey: row['$name'] as List<int>?,"
            : "      $dartKey: row['$name'] as List<int>,",
      );
      toBuffer.writeln("      '$name': $dartKey,");
      continue;
    }

    // fallback: int, String
    fromBuffer.writeln(
      nullable
          ? "      $dartKey: row['$name'] as $dartType?,"
          : "      $dartKey: row['$name'] as $dartType,",
    );
    toBuffer.writeln("      '$name': $dartKey,");
  }

  return '''
extension ${className}Mapper on $className {
  static $className fromRow(Map<String, dynamic> row) {
    return $className(
${fromBuffer.toString()}    );
  }

  Map<String, Object?> toRow() {
    return {
${toBuffer.toString()}    };
  }
}
''';
}
