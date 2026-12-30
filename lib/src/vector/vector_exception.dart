import '../exceptions.dart';

/// Base class for vector validation, configuration and storage errors.
///
/// {@category Vector search}
class VectorException extends SqlEngineException {
  /// Creates a vector error without including embeddings or metadata.
  VectorException(super.message);
}

/// An embedding is empty, non-finite, unrepresentable or has zero cosine norm.
///
/// {@category Vector search}
class InvalidVectorException extends VectorException {
  /// Describes how to correct the embedding.
  InvalidVectorException(super.message);
}

/// An embedding does not match the collection's fixed dimensionality.
///
/// {@category Vector search}
class VectorDimensionMismatchException extends InvalidVectorException {
  /// Reports the expected and actual dimensionality.
  VectorDimensionMismatchException(int expected, int actual)
    : super('Expected $expected dimensions, received $actual.');
}

/// The collection was deleted, or does not exist.
///
/// {@category Vector search}
class VectorCollectionNotFoundException extends VectorException {
  /// Creates a missing collection error.
  VectorCollectionNotFoundException()
    : super('Vector collection not found. Retrieve or create it first.');
}

/// A collection configuration conflicts with the requested configuration.
///
/// {@category Vector search}
class VectorCollectionConfigurationException extends VectorException {
  /// Describes the conflicting configuration.
  VectorCollectionConfigurationException(super.message);
}

/// Stored vector data is corrupt or uses an unsupported format.
///
/// {@category Vector search}
class VectorStorageException extends VectorException {
  /// Creates a storage error without exposing stored payloads.
  VectorStorageException(super.message);
}
