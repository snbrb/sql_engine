// ignore_for_file: deprecated_member_use

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:source_gen/source_gen.dart';

import '../annotations/sql_searchable.dart';

/// The `@SqlSearchable` annotation of [element], or `null`.
SqlSearchable? extractSqlSearchable(ClassElement element) {
  for (final ElementAnnotation metadata in element.metadata.annotations) {
    final DartObject? value = metadata.computeConstantValue();
    if (value == null) {
      continue;
    }
    final ConstantReader reader = ConstantReader(value);
    if (!reader.instanceOf(
      TypeChecker.typeNamed(SqlSearchable, inPackage: 'sql_engine'),
    )) {
      continue;
    }
    final ConstantReader tokenizer = reader.read('tokenizer');
    return SqlSearchable(
      columns: <String>[
        for (final DartObject c in reader.read('columns').listValue)
          c.toStringValue()!,
      ],
      tokenizer: tokenizer.isNull ? null : tokenizer.stringValue,
      prefix: <int>[
        for (final DartObject p in reader.read('prefix').listValue)
          p.toIntValue()!,
      ],
      weights: <String, double>{
        for (final MapEntry<DartObject?, DartObject?> w
            in reader.read('weights').mapValue.entries)
          w.key!.toStringValue()!:
              w.value!.toDoubleValue() ?? w.value!.toIntValue()!.toDouble(),
      },
    );
  }
  return null;
}
