import 'package:sql_engine/sql_engine.dart';

part 'product.g.dart';

/// Offline full-text search takes one annotation: `@SqlSearchable`.
@SqlTable(tableName: 'products', version: 1)
@SqlSearchable(
  columns: <String>['name', 'description'],
  prefix: <int>[2, 3], // faster search-as-you-type
  weights: <String, double>{'name': 10}, // a title match counts for more
)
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
    SqlColumn(name: 'name', type: SqlType.text, nullable: false),
    SqlColumn(name: 'description', type: SqlType.text, nullable: false),
  ],
)
class Product {
  final int? id;
  final String name;
  final String description;

  const Product({this.id, required this.name, required this.description});
}
