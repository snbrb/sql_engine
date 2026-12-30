part of 'vector_engine.dart';

/// A persistent fixed-dimension collection. Handles remain usable after reopen,
/// but cannot address a deleted collection or its later replacement.
///
/// {@category Vector search}
class VectorCollection {
  final VectorEngine _engine;
  final int _collectionId;
  final String _identityToken;

  /// Unique collection name.
  final String name;

  /// Fixed number of Float32 components per embedding.
  final int dimensions;

  /// Distance metric used for validation and search.
  final VectorMetric metric;

  /// Collection creation time in UTC.
  final DateTime createdAt;

  VectorCollection._(
    this._engine,
    this._collectionId,
    this._identityToken,
    this.name,
    this.dimensions,
    this.metric,
    this.createdAt,
  );

  SqlEngineDatabase get _db => _engine._db;

  Future<T> _run<T>(Future<T> Function() action) => _engine._run<T>(() async {
    final List<Map<String, dynamic>> rows = await _db.queryRaw(
      'SELECT * FROM $_collections WHERE collection_id = ?',
      <Object?>[_collectionId],
    );
    if (rows.isEmpty) {
      throw VectorCollectionNotFoundException();
    }
    final VectorCollection current = _engine._collection(rows.single);
    if (current._identityToken != _identityToken) {
      throw VectorCollectionNotFoundException();
    }
    if (current.dimensions != dimensions ||
        current.metric != metric ||
        current.name != name) {
      throw VectorCollectionConfigurationException(
        'Stored collection configuration changed. Retrieve the collection again.',
      );
    }
    return action();
  });

  String? _encodeMetadata(Map<String, dynamic>? metadata) {
    if (metadata == null) {
      return null;
    }
    // JSON encoding detects cycles. Explicit validation excludes toJson objects,
    // non-string keys and non-finite numbers, including nested values.
    void validate(Object? value, Set<Object> parents) {
      if (value == null || value is String || value is bool || value is int) {
        return;
      }
      if (value is double && value.isFinite) {
        return;
      }
      if (value is! List && value is! Map) {
        throw const FormatException();
      }
      if (!parents.add(value)) {
        throw const FormatException();
      }
      if (value is List) {
        for (final Object? item in value) {
          validate(item, parents);
        }
      } else if (value is Map) {
        for (final Object? key in value.keys) {
          if (key is! String) {
            throw const FormatException();
          }
          validate(value[key], parents);
        }
      }
      parents.remove(value);
    }

    try {
      validate(metadata, Set<Object>.identity());
      return jsonEncode(metadata);
    } on Object {
      throw VectorException(
        'Metadata must be an acyclic JSON object with finite numbers and string keys.',
      );
    }
  }

  Map<String, dynamic>? _decodeMetadata(Object? value) {
    if (value == null) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(value as String);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }
      _encodeMetadata(decoded);
      return decoded;
    } on Object {
      throw VectorStorageException(
        'Corrupt vector metadata: expected a JSON object.',
      );
    }
  }

  VectorRecord _record(Map<String, Object?> row) {
    if (row['id'] is! String ||
        row['created_at'] is! int ||
        row['updated_at'] is! int) {
      throw VectorStorageException(
        'Corrupt vector record identifier or timestamps.',
      );
    }
    return VectorRecord(
      id: row['id']! as String,
      embedding: decodeVector(row['embedding'], dimensions, metric),
      metadata: _decodeMetadata(row['metadata']),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row['created_at']! as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        row['updated_at']! as int,
        isUtc: true,
      ),
    );
  }

  Map<String, Object?> _row(VectorRecord record) {
    _validateText(record.id, 'Record ID', 1024);
    final int now = DateTime.now().millisecondsSinceEpoch;
    return <String, Object?>{
      'collection_id': _collectionId,
      'id': record.id,
      'embedding': encodeVector(record.embedding, dimensions, metric),
      'metadata': _encodeMetadata(record.metadata),
      'created_at': now,
      'updated_at': now,
    };
  }

  /// Inserts a record. Duplicate identifiers throw `SqlConstraintException`.
  Future<void> insert({
    required String id,
    required List<double> embedding,
    Map<String, dynamic>? metadata,
  }) async {
    await insertAll(<VectorRecord>[
      VectorRecord(id: id, embedding: embedding, metadata: metadata),
    ]);
  }

  /// Inserts all records atomically, reusing a prepared statement.
  Future<int> insertAll(List<VectorRecord> records) async {
    final List<Map<String, Object?>> rows = records.map(_row).toList();
    return _run<int>(() => _db.insertAll(_records, rows));
  }

  /// Creates or replaces the embedding/metadata; preserves original creation time.
  Future<void> upsert({
    required String id,
    required List<double> embedding,
    Map<String, dynamic>? metadata,
  }) async {
    await upsertAll(<VectorRecord>[
      VectorRecord(id: id, embedding: embedding, metadata: metadata),
    ]);
  }

  /// Upserts all records atomically, preserving existing creation timestamps.
  Future<int> upsertAll(List<VectorRecord> records) async {
    final List<Map<String, Object?>> rows = records.map(_row).toList();
    return _run<int>(
      () => _db.upsertAll(
        _records,
        rows,
        conflictColumns: <String>['collection_id', 'id'],
        updateColumns: <String>['embedding', 'metadata', 'updated_at'],
      ),
    );
  }

  /// Fetches a record, or null when its ID is absent.
  Future<VectorRecord?> get(String id) async {
    _validateText(id, 'Record ID', 1024);
    return _run<VectorRecord?>(() async {
      final List<Map<String, dynamic>> rows = await _db.queryRaw(
        'SELECT * FROM $_records WHERE collection_id = ? AND id = ?',
        <Object?>[_collectionId, id],
      );
      return rows.isEmpty ? null : _record(rows.single);
    });
  }

  /// Fetches a page in SQLite binary ID order. Omit [limit] to fetch all records.
  Future<List<VectorRecord>> getAll({int? limit, int offset = 0}) async {
    if ((limit != null && limit <= 0) || offset < 0) {
      throw VectorException('Limit must be positive and offset non-negative.');
    }
    return _run<List<VectorRecord>>(
      () async =>
          (await _db.queryRaw(
            'SELECT * FROM $_records WHERE collection_id = ? ORDER BY id LIMIT ? OFFSET ?',
            <Object?>[_collectionId, limit ?? -1, offset],
          )).map(_record).toList(),
    );
  }

  /// Deletes one record; returns whether it existed.
  Future<bool> delete(String id) async => await deleteAll(<String>[id]) > 0;

  /// Deletes the specified IDs atomically. Duplicate IDs count only once.
  Future<int> deleteAll(List<String> ids) async {
    for (final String id in ids) {
      _validateText(id, 'Record ID', 1024);
    }
    return _run<int>(() async {
      // Where.inList binds large ID sets using JSON rather than variable overflow.
      final Where where =
          Where.eq('collection_id', _collectionId) & Where.inList('id', ids);
      return _db.runSql<int>(
        'DELETE FROM $_records WHERE ${where.sql}',
        positionalParams: where.params,
      );
    });
  }

  /// Counts records in this collection.
  Future<int> count() => _run<int>(
    () async =>
        (await _db.queryRaw(
              'SELECT COUNT(*) AS n FROM $_records WHERE collection_id = ?',
              <Object?>[_collectionId],
            )).single['n']
            as int,
  );

  /// Reports whether a record exists without decoding its embedding.
  Future<bool> exists(String id) async {
    _validateText(id, 'Record ID', 1024);
    return _run<bool>(
      () async =>
          (await _db.queryRaw(
            'SELECT 1 FROM $_records WHERE collection_id = ? AND id = ?',
            <Object?>[_collectionId, id],
          )).isNotEmpty,
    );
  }

  /// Deletes all records while retaining collection configuration. Returns count.
  Future<int> clear() => _run<int>(
    () => _db.runSql<int>(
      'DELETE FROM $_records WHERE collection_id = ?',
      positionalParams: <Object?>[_collectionId],
    ),
  );

  /// Exact nearest neighbours, ordered by distance then Dart string ID order.
  ///
  /// Every candidate is evaluated using stored Float32 precision. Query vectors
  /// are rounded to the same precision. Uses a cursor and O(topK) retained
  /// candidates. Work executes on the calling isolate and holds a transaction
  /// snapshot; vector operations on this connection queue until it completes.
  Future<List<VectorSearchResult>> search({
    required List<double> embedding,
    int topK = 10,
    bool includeEmbedding = false,
  }) async {
    if (topK <= 0) {
      throw VectorException('topK must be positive.');
    }
    final Float32List query = decodeVector(
      encodeVector(embedding, dimensions, metric),
      dimensions,
      metric,
    );
    return _run<List<VectorSearchResult>>(() async {
      final VectorTopK heap = VectorTopK(topK);
      await for (final Map<String, Object?> row in _db.queryStream(
        'SELECT id, embedding, metadata FROM $_records WHERE collection_id = ?',
        <Object?>[_collectionId],
      )) {
        final Float32List values = decodeVector(
          row['embedding'],
          dimensions,
          metric,
        );
        final double distance = vectorDistance(query, values, metric);
        final Object? id = row['id'];
        if (id is! String) {
          throw VectorStorageException('Corrupt vector record identifier.');
        }
        if (heap.accepts(id, distance)) {
          heap.add(
            VectorSearchResult(
              id: id,
              distance: distance,
              metadata: _decodeMetadata(row['metadata']),
              embedding: includeEmbedding ? values : null,
            ),
          );
        }
      }
      return heap.finish();
    });
  }
}
