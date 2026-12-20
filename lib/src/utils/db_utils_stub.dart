bool isNewDatabase(String dbPath) =>
    throw UnsupportedError(
      'isNewDatabase() is not supported on this platform.',
    );

Future<void> deleteDatabaseFiles(String dbPath) async =>
    throw UnsupportedError('deleteDatabase is not supported on this platform.');
