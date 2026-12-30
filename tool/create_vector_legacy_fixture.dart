// Run with the PUBLISHED sql_engine 2.2.0 package, not this working tree.
// See test/fixtures/README.md for the isolated-package reproduction command.
import 'package:sql_engine/sql_engine.dart';

class LegacyTable extends SqlEngineTable {
  const LegacyTable() : super(tableName: 'legacy_documents');

  @override
  Map<int, String> get createTableHistory => <int, String>{
    1: 'CREATE TABLE legacy_documents (id INTEGER PRIMARY KEY, title TEXT NOT NULL)',
  };
}

Future<void> main(List<String> args) async {
  final SqlEngineDatabase db = SqlEngineDatabase(
    dbPath: args.single,
    enableLog: false,
  )..registerTable(<SqlEngineTable>[const LegacyTable()]);
  await db.open();
  await db.insertRow('legacy_documents', <String, Object?>{
    'id': 1,
    'title': 'Created by published sql_engine 2.2.0',
  });
  await db.close();
}
