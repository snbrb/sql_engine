// ignore_for_file: avoid_print

import 'package:sqlite3/wasm.dart';

import '../config.dart';
import 'sqlite_driver_factory.dart'; // for `enableLog`

class SqliteDriverFactoryWeb implements SqliteDriverFactory {
  WasmSqlite3? _sqlite3;

  /// One IndexedDB file system per database, registered on first open.
  final Map<String, IndexedDbFileSystem> _fileSystems =
      <String, IndexedDbFileSystem>{};

  @override
  Future<CommonDatabase> open(String dbPath) async {
    final WasmSqlite3 sqlite3 =
        _sqlite3 ??= await WasmSqlite3.loadFromUrl(
          Uri.parse('sqlite3.wasm'), // or use `sqlite3.wasm` for release
        );

    if (enableLog) {
      print('[SQLITE3][WEB] SQLite version: ${sqlite3.version}');
    }

    IndexedDbFileSystem? fileSystem = _fileSystems[dbPath];
    if (fileSystem == null) {
      fileSystem = await IndexedDbFileSystem.open(
        dbName: dbPath,
        vfsName: 'indexeddb-$dbPath',
      );
      _fileSystems[dbPath] = fileSystem;
      sqlite3.registerVirtualFileSystem(fileSystem, makeDefault: true);
    }

    // Open the database (typically `/db.sqlite` or similar)
    return sqlite3.open('/$dbPath', vfs: fileSystem.name);
  }
}

SqliteDriverFactory createDriverFactory() => SqliteDriverFactoryWeb();
