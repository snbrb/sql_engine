import 'dart:io';

bool isNewDatabase(String dbPath) {
  if (dbPath == ':memory:' || dbPath.isEmpty) {
    return true;
  }
  final File file = File(dbPath);
  return !file.existsSync() || file.lengthSync() == 0;
}

/// Deletes the database file and its `-wal`, `-shm` and `-journal` siblings.
Future<void> deleteDatabaseFiles(String dbPath) async {
  if (dbPath == ':memory:' || dbPath.isEmpty) {
    return;
  }
  for (final String suffix in const <String>['', '-wal', '-shm', '-journal']) {
    final File f = File('$dbPath$suffix');
    if (f.existsSync()) {
      await f.delete();
    }
  }
}
