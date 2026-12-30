import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sql_engine/sql_engine.dart';
import 'package:sql_engine/src/vector/vector_codec.dart';
import 'package:sql_engine/src/vector/vector_math.dart';

void main() {
  test('IEEE-754 little-endian bytes, offsets and Float32 round trips', () {
    final Uint8List bytes = encodeVector(
      <double>[1, -2, 0.1],
      3,
      VectorMetric.euclidean,
    );
    expect(bytes.sublist(0, 8), <int>[0, 0, 128, 63, 0, 0, 0, 192]);
    final Uint8List padded = Uint8List(bytes.length + 3)
      ..setRange(3, bytes.length + 3, bytes);
    final Float32List decoded = decodeVector(
      Uint8List.sublistView(padded, 3),
      3,
      VectorMetric.euclidean,
    );
    expect(decoded, <double>[
      1,
      -2,
      Float32List.fromList(<double>[0.1]).single,
    ]);
    expect(encodeVector(decoded, 3, VectorMetric.euclidean), bytes);
  });

  for (final int dimension in <int>[
    1,
    7,
    128,
    256,
    384,
    512,
    768,
    1024,
    1536,
    3072,
  ]) {
    test('codec supports dimension $dimension', () {
      final List<double> values = List<double>.generate(
        dimension,
        (int i) => (i + 1) / dimension,
      );
      expect(
        decodeVector(
          encodeVector(values, dimension, VectorMetric.cosine),
          dimension,
          VectorMetric.cosine,
        ),
        hasLength(dimension),
      );
    });
  }

  test('cosine identical, orthogonal, opposite, negative and precision', () {
    expect(
      vectorDistance(<double>[1, 0], <double>[1, 0], VectorMetric.cosine),
      0,
    );
    expect(
      vectorDistance(<double>[1, 0], <double>[0, 1], VectorMetric.cosine),
      1,
    );
    expect(
      vectorDistance(<double>[1, 0], <double>[-1, 0], VectorMetric.cosine),
      2,
    );
    expect(
      vectorDistance(<double>[-3, 4], <double>[6, -8], VectorMetric.cosine),
      2,
    );
    final Random random = Random(12);
    for (int i = 0; i < 100; i++) {
      final List<double> v = List<double>.generate(
        384,
        (_) => random.nextDouble() * 2 - 1,
      );
      expect(vectorDistance(v, v, VectorMetric.cosine), closeTo(0, 1e-14));
    }
  });

  test('L2 and negative dot product have distance semantics', () {
    expect(
      vectorDistance(<double>[0, 0], <double>[3, 4], VectorMetric.euclidean),
      5,
    );
    expect(
      vectorDistance(<double>[-1, 2], <double>[3, -4], VectorMetric.dotProduct),
      11,
    );
    expect(
      vectorDistance(<double>[2, 3], <double>[4, 5], VectorMetric.dotProduct),
      -23,
    );
  });

  test('invalid input vectors, dimensions, overflow and cosine underflow', () {
    for (final List<double> values in <List<double>>[
      <double>[],
      <double>[1],
      <double>[double.nan, 1],
      <double>[double.infinity, 1],
      <double>[double.negativeInfinity, 1],
      <double>[1e40, 1],
      <double>[0, 0],
      <double>[1e-50, 0],
    ]) {
      expect(
        () => encodeVector(values, 2, VectorMetric.cosine),
        throwsA(isA<InvalidVectorException>()),
      );
    }
    expect(
      () => encodeVector(<double>[], 0, VectorMetric.euclidean),
      throwsA(isA<InvalidVectorException>()),
    );
    expect(
      () => encodeVector(<double>[1], 2, VectorMetric.cosine),
      throwsA(isA<VectorDimensionMismatchException>()),
    );
    for (final VectorMetric metric in <VectorMetric>[
      VectorMetric.euclidean,
      VectorMetric.dotProduct,
    ]) {
      expect(
        decodeVector(encodeVector(<double>[0, 0], 2, metric), 2, metric),
        <double>[0, 0],
      );
    }
  });

  test('corrupt byte lengths, types, non-finite values and zero cosine', () {
    final ByteData nan = ByteData(4)..setFloat32(0, double.nan, Endian.little);
    final ByteData infinity = ByteData(4)
      ..setFloat32(0, double.infinity, Endian.little);
    for (final Object? value in <Object?>[
      null,
      'bad',
      <int>[0, 0, 0, 0],
      Uint8List(3),
      Uint8List(8),
      nan.buffer.asUint8List(),
      infinity.buffer.asUint8List(),
      Uint8List(4),
    ]) {
      expect(
        () => decodeVector(value, 1, VectorMetric.cosine),
        throwsA(isA<VectorStorageException>()),
      );
    }
  });
}
