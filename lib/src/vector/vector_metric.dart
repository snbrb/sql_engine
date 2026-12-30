/// Distance used to rank embeddings. Smaller distances always rank first.
///
/// {@category Vector search}
enum VectorMetric {
  /// `1 - cosine similarity`, in `0..2`. Zero vectors are rejected.
  cosine,

  /// Euclidean (L2) distance, in [0, infinity).
  euclidean,

  /// Negative dot product. Larger dot products produce smaller distances.
  dotProduct,
}
