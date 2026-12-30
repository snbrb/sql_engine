# SQLite WASM asset

`sqlite3.wasm` is the official asset from the
[sqlite3-3.5.2 release](https://github.com/simolus3/sqlite3.dart/releases/tag/sqlite3-3.5.2),
matching the version resolved by `example/pubspec.lock`.

Download URL:
https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.5.2/sqlite3.wasm

Size: 748,686 bytes.

SHA-256: `13d3f11d05b39ba0618a7115fb41640a5d48b6300f5d3f325f554b42bd6688a4`.

Downloaded bytes were checked against the release asset's published digest.
SQLite itself is public domain; the sqlite3.dart wrapper's MIT license is
included in `sqlite3-LICENSE.txt`. This binary contains no vector extension.

The earlier example asset failed to instantiate with the current binding. Only
the example's web asset was replaced; SQL Engine's driver/initialization is
unchanged. Update this asset when changing the example's sqlite3 dependency.
