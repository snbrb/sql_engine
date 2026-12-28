import 'package:sql_engine/sql_engine.dart';

part 'product.g.dart';

@SqlTable(tableName: 'products', version: 1, softDelete: true)
@SqlSearchable(
  columns: <String>['name', 'description'],
  tokenizer: 'unicode61 remove_diacritics 2',
  prefix: <int>[2, 3],
  weights: <String, double>{'name': 10, 'description': 1},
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
    SqlColumn(name: 'name', type: SqlType.text, nullable: false, unique: true),
    SqlColumn(name: 'description', type: SqlType.text),
    SqlColumn(name: 'price', type: SqlType.real, nullable: false),
    SqlColumn(name: 'deleted_at', type: SqlType.date),
  ],
)
class Product {
  final int? id;
  final String name;
  final String? description;
  final double price;
  final DateTime? deletedAt;

  const Product({
    required this.name,
    required this.price,
    this.id,
    this.description,
    this.deletedAt,
  });
}
