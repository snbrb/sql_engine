/// An embedding and optional JSON object. Inputs are validated when written.
///
/// {@category Vector search}
class VectorRecord {
  /// Unique, non-blank identifier within the collection.
  final String id;

  /// Embedding components; persisted as little-endian Float32 values.
  final List<double> embedding;

  /// Optional JSON-compatible object, stored independently of the embedding.
  final Map<String, dynamic>? metadata;

  /// UTC creation time on fetched records; ignored when writing.
  final DateTime? createdAt;

  /// UTC last write time on fetched records; ignored when writing.
  final DateTime? updatedAt;

  /// Creates a record for insert/upsert, or represents a fetched record.
  const VectorRecord({
    required this.id,
    required this.embedding,
    this.metadata,
    this.createdAt,
    this.updatedAt,
  });
}

/// One exact nearest-neighbour result. Smaller [distance] is more relevant.
///
/// {@category Vector search}
class VectorSearchResult {
  /// Identifier within the searched collection.
  final String id;

  /// Metric-specific distance, including negative dot product.
  final double distance;

  /// Stored JSON object, if any.
  final Map<String, dynamic>? metadata;

  /// Only populated when search requests `includeEmbedding: true`.
  final List<double>? embedding;

  /// Creates a search result.
  const VectorSearchResult({
    required this.id,
    required this.distance,
    this.metadata,
    this.embedding,
  });
}
