import 'vector_record.dart';

// Max heap: the worst retained result is at the root. Only K candidates live
// here; sorting is limited to the final K results.
class VectorTopK {
  final int limit;
  final List<VectorSearchResult> _heap = <VectorSearchResult>[];

  VectorTopK(this.limit);

  static int compare(VectorSearchResult a, VectorSearchResult b) {
    final int distance = a.distance.compareTo(b.distance);
    return distance == 0 ? a.id.compareTo(b.id) : distance;
  }

  bool accepts(String id, double distance) =>
      _heap.length < limit ||
      compare(VectorSearchResult(id: id, distance: distance), _heap.first) < 0;

  void add(VectorSearchResult value) {
    if (_heap.length < limit) {
      _heap.add(value);
      int i = _heap.length - 1;
      while (i > 0) {
        final int parent = (i - 1) ~/ 2;
        if (compare(_heap[parent], _heap[i]) >= 0) {
          break;
        }
        _swap(parent, i);
        i = parent;
      }
      return;
    }
    if (compare(value, _heap.first) >= 0) {
      return;
    }
    _heap[0] = value;
    int i = 0;
    while (i * 2 + 1 < _heap.length) {
      int child = i * 2 + 1;
      if (child + 1 < _heap.length &&
          compare(_heap[child + 1], _heap[child]) > 0) {
        child++;
      }
      if (compare(_heap[i], _heap[child]) >= 0) {
        break;
      }
      _swap(i, child);
      i = child;
    }
  }

  void _swap(int a, int b) {
    final VectorSearchResult value = _heap[a];
    _heap[a] = _heap[b];
    _heap[b] = value;
  }

  List<VectorSearchResult> finish() => _heap..sort(compare);
}
