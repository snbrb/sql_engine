import 'package:sql_engine/sql_engine.dart';

part 'task.g.dart';

const SqlColumn _id = SqlColumn(
  name: 'id',
  type: SqlType.integer,
  primaryKey: true,
  autoincrement: true,
  nullable: false,
);
const SqlColumn _title = SqlColumn(
  name: 'title',
  type: SqlType.text,
  nullable: false,
);
const SqlColumn _code = SqlColumn(
  name: 'code',
  type: SqlType.text,
  nullable: false,
  unique: true,
);

/// Exercises column removal:
///   • v2 drops `body` (NOT NULL, indexed by v1 apps)
///   • v3 drops `code` (UNIQUE, so the table is rebuilt), renames `title` to
///     `name` and adds `priority`
@SqlTable(tableName: 'tasks', version: 3)
@SqlSchema(
  version: 1,
  columns: <SqlColumn>[
    _id,
    _title,
    SqlColumn(name: 'body', type: SqlType.text, nullable: false),
    _code,
  ],
)
@SqlSchema(version: 2, columns: <SqlColumn>[_id, _title, _code])
@SqlSchema(
  version: 3,
  columns: <SqlColumn>[
    _id,
    SqlColumn(
      name: 'name',
      type: SqlType.text,
      nullable: false,
      renamedFrom: 'title',
    ),
    SqlColumn(
      name: 'priority',
      type: SqlType.integer,
      nullable: false,
      defaultValue: 0,
    ),
  ],
)
@SqlIndex(name: 'idx_tasks_name', columns: <String>['name'])
class Task {
  final int? id;
  final String name;
  final int priority;

  const Task({required this.name, this.priority = 0, this.id});
}
