import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';

import 'models/note.dart';

/// Compiles and runs the generated-model example of doc/database.md, and fails
/// when the guide and the code below no longer match.
void main() {
  late Directory previous;
  late Directory temp;

  setUp(() async {
    previous = Directory.current;
    temp = await Directory.systemTemp.createTemp('sql_engine_guide');
  });

  tearDown(() async {
    Directory.current = previous;
    await temp.delete(recursive: true);
  });

  test('the guide example runs', () async {
    Directory.current = temp;
    // ignore_for_file: always_specify_types, avoid_print
    // guide:start
    final db = SqlEngineDatabase(dbPath: 'notes.sqlite', enableLog: false)
      ..registerTable([const NoteTable()]);
    await db.open();
    try {
      final id = await NoteCrudHelpers.insert(db, title: 'Learn Flutter');
      final notes = await NoteCrudHelpers.findAll(db);
      print('Saved note $id: ${notes.first.title}');
    } finally {
      await db.close();
    }
    // guide:end
    final SqlEngineDatabase reopened = SqlEngineDatabase(
      dbPath: 'notes.sqlite',
      enableLog: false,
    );
    await reopened.open();
    expect(await reopened.query('notes'), <Map<String, Object?>>[
      <String, Object?>{'id': 1, 'title': 'Learn Flutter'},
    ]);
    await reopened.close();
  });

  test('the guide shows exactly this code', () {
    String squash(String s) => s.replaceAll(RegExp(r'\s+'), '');
    final String guide = File('doc/database.md').readAsStringSync();
    final List<String> blocks =
        RegExp(r'```dart\n(.*?)```', dotAll: true)
            .allMatches(guide)
            .map((RegExpMatch m) => squash(m.group(1)!))
            .toList();

    final String model = File('test/models/note.dart').readAsStringSync();
    expect(
      blocks,
      contains(squash(model.substring(model.indexOf('import ')))),
      reason: 'test/models/note.dart',
    );

    final String usage =
        File('test/guide_example_test.dart')
            .readAsStringSync()
            .split('// guide:start')[1]
            .split('// guide:end')[0];
    expect(blocks, contains(squash(usage)));
  });
}
