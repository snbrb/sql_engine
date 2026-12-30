import 'dart:convert';
import 'dart:typed_data';

import '../classes/sql_engine_database.dart';
import '../query/where.dart';
import 'vector_codec.dart';
import 'vector_exception.dart';
import 'vector_math.dart';
import 'vector_metric.dart';
import 'vector_record.dart';
import 'vector_top_k.dart';

part 'vector_collection.dart';

const String _collections = '_sql_engine_vector_v1_collections';
const String _records = '_sql_engine_vector_v1_records';

void _validateText(String value, String label, int maxLength) {
  if (value.trim().isEmpty ||
      value.length > maxLength ||
      value.contains('\u0000')) {
    throw VectorException(
      '$label must be non-blank, at most $maxLength characters and contain no NUL.',
    );
  }
}

/// SQLite-backed vector collections, available through `db.vector`.
///
/// Schema creation is lazy and does not change application `user_version`.
/// All operations use the database's existing transaction queue/savepoints.
///
/// {@category Vector search}
class VectorEngine {
  final SqlEngineDatabase _db;

  /// Binds vector storage to an existing database's connection and lifecycle.
  VectorEngine(SqlEngineDatabase database) : _db = database;

  Future<void> _ensureSchema() async {
    await _db.executeScript('''
CREATE TABLE IF NOT EXISTS $_collections (
  collection_id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  identity_token TEXT NOT NULL DEFAULT (hex(randomblob(16))),
  dimensions INTEGER NOT NULL CHECK(dimensions > 0),
  metric TEXT NOT NULL,
  format_version INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS $_records (
  collection_id INTEGER NOT NULL REFERENCES $_collections(collection_id) ON DELETE CASCADE,
  id TEXT NOT NULL,
  embedding BLOB NOT NULL,
  metadata TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY(collection_id, id)
);
''');
  }

  Future<T> _run<T>(Future<T> Function() action) =>
      _db.transaction<T>(() async {
        await _ensureSchema();
        return action();
      });

  VectorCollection _collection(Map<String, Object?> row) {
    final Object? dimensions = row['dimensions'];
    final Object? metricName = row['metric'];
    final List<VectorMetric> metrics =
        VectorMetric.values
            .where((VectorMetric m) => m.name == metricName)
            .toList();
    if (row['format_version'] != 1 ||
        dimensions is! int ||
        dimensions <= 0 ||
        metrics.isEmpty ||
        row['identity_token'] is! String ||
        row['collection_id'] is! int ||
        row['name'] is! String ||
        row['created_at'] is! int) {
      throw VectorStorageException(
        'Unsupported or corrupt vector collection configuration. Expected format version 1 and a supported metric.',
      );
    }
    return VectorCollection._(
      this,
      row['collection_id']! as int,
      row['identity_token']! as String,
      row['name']! as String,
      dimensions,
      metrics.single,
      DateTime.fromMillisecondsSinceEpoch(
        row['created_at']! as int,
        isUtc: true,
      ),
    );
  }

  /// Creates a collection, or returns a matching existing one.
  ///
  /// Conflicting dimensions or metric throw a configuration exception.
  Future<VectorCollection> createCollection({
    required String name,
    required int dimensions,
    VectorMetric metric = VectorMetric.cosine,
  }) async {
    _validateText(name, 'Collection name', 255);
    if (dimensions <= 0) {
      throw InvalidVectorException('Collection dimensions must be positive.');
    }
    return _run<VectorCollection>(() async {
      await _db.runSql<int>(
        'INSERT INTO $_collections (name, dimensions, metric, format_version, created_at) VALUES (?, ?, ?, 1, ?) ON CONFLICT(name) DO NOTHING',
        positionalParams: <Object?>[
          name,
          dimensions,
          metric.name,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      final VectorCollection collection = _collection(
        (await _db.queryRaw(
          'SELECT * FROM $_collections WHERE name = ?',
          <Object?>[name],
        )).single,
      );
      if (collection.dimensions != dimensions || collection.metric != metric) {
        throw VectorCollectionConfigurationException(
          'Collection already exists with ${collection.dimensions} dimensions and ${collection.metric.name} metric. Use a different name or matching configuration.',
        );
      }
      return collection;
    });
  }

  /// Retrieves a collection; throws when missing. Optional expectations are checked.
  Future<VectorCollection> getCollection(
    String name, {
    int? dimensions,
    VectorMetric? metric,
  }) async {
    _validateText(name, 'Collection name', 255);
    return _run<VectorCollection>(() async {
      final List<Map<String, dynamic>> rows = await _db.queryRaw(
        'SELECT * FROM $_collections WHERE name = ?',
        <Object?>[name],
      );
      if (rows.isEmpty) {
        throw VectorCollectionNotFoundException();
      }
      final VectorCollection collection = _collection(rows.single);
      if ((dimensions != null && collection.dimensions != dimensions) ||
          (metric != null && collection.metric != metric)) {
        throw VectorCollectionConfigurationException(
          'Collection dimensions or metric do not match the requested configuration.',
        );
      }
      return collection;
    });
  }

  /// Lists collections in name order, including their configuration.
  Future<List<VectorCollection>> listCollections() =>
      _run<List<VectorCollection>>(
        () async =>
            (await _db.queryRaw(
              'SELECT * FROM $_collections ORDER BY name',
            )).map(_collection).toList(),
      );

  /// Removes a collection and all records atomically. Returns false if missing.
  Future<bool> deleteCollection(String name) async {
    _validateText(name, 'Collection name', 255);
    return _run<bool>(() async {
      // Explicit deletion also works when the caller disables foreign keys.
      await _db.runSql<int>(
        'DELETE FROM $_records WHERE collection_id IN (SELECT collection_id FROM $_collections WHERE name = ?)',
        positionalParams: <Object?>[name],
      );
      return await _db.runSql<int>(
            'DELETE FROM $_collections WHERE name = ?',
            positionalParams: <Object?>[name],
          ) >
          0;
    });
  }
}
