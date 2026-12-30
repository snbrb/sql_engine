import 'dart:math' as math;

import 'vector_metric.dart';

// Inputs are dimension-checked, finite Float32 values with non-zero cosine
// norms by the codec. Products and sums use Dart double precision.
double vectorDistance(List<double> a, List<double> b, VectorMetric metric) {
  double dot = 0;
  double aa = 0;
  double bb = 0;
  double squared = 0;
  for (int i = 0; i < a.length; i++) {
    final double x = a[i];
    final double y = b[i];
    switch (metric) {
      case VectorMetric.cosine:
        dot += x * y;
        aa += x * x;
        bb += y * y;
      case VectorMetric.euclidean:
        final double delta = x - y;
        squared += delta * delta;
      case VectorMetric.dotProduct:
        dot += x * y;
    }
  }
  return switch (metric) {
    VectorMetric.cosine =>
      1 - (dot / (math.sqrt(aa) * math.sqrt(bb))).clamp(-1.0, 1.0),
    VectorMetric.euclidean => math.sqrt(squared),
    VectorMetric.dotProduct => -dot,
  };
}
