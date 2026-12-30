import 'dart:typed_data';

import 'vector_exception.dart';
import 'vector_metric.dart';

// Storage format 1: exactly dimensions * 4 bytes, IEEE-754 Float32,
// little endian, without padding or a header. Version lives in the collection.
Uint8List encodeVector(
  List<double> values,
  int dimensions,
  VectorMetric metric,
) {
  if (values.length != dimensions) {
    throw VectorDimensionMismatchException(dimensions, values.length);
  }
  if (dimensions <= 0) {
    throw InvalidVectorException('Embeddings must have positive dimensions.');
  }
  final ByteData data = ByteData(dimensions * 4);
  bool nonZero = false;
  for (int i = 0; i < dimensions; i++) {
    if (!values[i].isFinite) {
      throw InvalidVectorException('Embedding components must be finite.');
    }
    data.setFloat32(i * 4, values[i], Endian.little);
    final double rounded = data.getFloat32(i * 4, Endian.little);
    if (!rounded.isFinite) {
      throw InvalidVectorException(
        'Embedding component exceeds Float32 range.',
      );
    }
    nonZero |= rounded != 0;
  }
  if (metric == VectorMetric.cosine && !nonZero) {
    throw InvalidVectorException(
      'Cosine embeddings must have non-zero Float32 magnitude.',
    );
  }
  return data.buffer.asUint8List();
}

Float32List decodeVector(Object? blob, int dimensions, VectorMetric metric) {
  if (dimensions <= 0 ||
      blob is! Uint8List ||
      blob.lengthInBytes != dimensions * 4) {
    throw VectorStorageException(
      'Corrupt embedding: expected ${dimensions * 4} Float32 bytes.',
    );
  }
  final ByteData data = ByteData.sublistView(blob);
  final Float32List values = Float32List(dimensions);
  bool nonZero = false;
  for (int i = 0; i < dimensions; i++) {
    final double value = data.getFloat32(i * 4, Endian.little);
    if (!value.isFinite) {
      throw VectorStorageException(
        'Corrupt embedding: non-finite Float32 component.',
      );
    }
    values[i] = value;
    nonZero |= value != 0;
  }
  if (metric == VectorMetric.cosine && !nonZero) {
    throw VectorStorageException('Corrupt embedding: zero cosine magnitude.');
  }
  return values;
}
