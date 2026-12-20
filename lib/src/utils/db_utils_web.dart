bool isNewDatabase(String dbPath) => true;

Future<void> deleteDatabaseFiles(String dbPath) async =>
    throw UnsupportedError(
      'deleteDatabase is not supported on web; clear the IndexedDB database '
      'named "$dbPath" instead.',
    );
