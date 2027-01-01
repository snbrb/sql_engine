// The model from doc/database.md, kept word for word; see
// test/guide_example_test.dart.
// ignore_for_file: always_specify_types, always_put_required_named_parameters_first

import 'package:sql_engine/sql_engine.dart';

part 'note.g.dart';

@SqlTable(tableName: 'notes', version: 1)
@SqlSchema(
  version: 1,
  columns: [
    SqlColumn(
      name: 'id',
      type: SqlType.integer,
      primaryKey: true,
      autoincrement: true,
      nullable: false,
    ),
    SqlColumn(name: 'title', type: SqlType.text, nullable: false),
  ],
)
class Note {
  final int? id;
  final String title;

  const Note({this.id, required this.title});
}
