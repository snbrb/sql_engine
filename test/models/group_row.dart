import 'package:sql_engine/sql_engine.dart';

part 'group_row.g.dart';

/// Uses SQL reserved words as table and column names.
@SqlTable(tableName: 'group', version: 1, softDelete: true)
@SqlSchema(
  version: 1,
  columns: <SqlColumn>[
    SqlColumn(
      name: 'id',
      type: SqlType.integer,
      primaryKey: true,
      autoincrement: true,
      nullable: false,
    ),
    SqlColumn(name: 'select', type: SqlType.text, nullable: false),
    SqlColumn(name: 'order', type: SqlType.integer),
    SqlColumn(name: 'active', type: SqlType.boolean, nullable: false),
    SqlColumn(name: 'price', type: SqlType.real),
    SqlColumn(name: 'deleted_at', type: SqlType.date),
  ],
)
class GroupRow {
  final int? id;
  final String select;
  final int? order;
  final bool active;
  final double? price;
  final DateTime? deletedAt;

  GroupRow({
    required this.select,
    required this.active,
    this.id,
    this.order,
    this.price,
    this.deletedAt,
  });
}
