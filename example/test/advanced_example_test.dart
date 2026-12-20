import 'package:example/advanced_example.dart';
import 'package:example/models/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('advanced example runs end to end', () async {
    final db = $AppDatabase(enableLog: false);
    await db.open();
    final log = await runAdvancedExamples(db);
    expect(log, contains('inner savepoint rolled back, outer continues'));
    expect(log, contains('insertAll -> 1000 rows'));
    expect(log.any((l) => l.startsWith('constraint violated: ')), isTrue);
    expect(log.any((l) => l.startsWith('watch: ')), isTrue);
    expect(log.last, 'schema drift: []');
    await db.close();
  });
}
