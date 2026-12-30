"""Generate the Flutter demo asset with real embeddings and NumPy rankings."""
import argparse
from datetime import datetime, timezone
import hashlib
import importlib.metadata
import json
from pathlib import Path
import platform

import numpy as np

from minilm import DIMENSIONS, MAX_TOKENS, MODEL, REVISION, MiniLm

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--cache', type=Path, default=Path.home() / '.cache/sql_engine/minilm')
parser.add_argument('--download', action='store_true', help='Download the pinned model once; otherwise use cached files only')
parser.add_argument('--output', type=Path, default=ROOT / 'example/assets/minilm_embeddings.json')
args = parser.parse_args()
model = MiniLm(args.cache, download=args.download)
corpus_path = Path(__file__).with_name('corpus.json')
corpus = json.loads(corpus_path.read_text())
documents = corpus['documents']
queries = corpus['queries']
vectors = model.encode([item['text'] for item in documents + queries])
doc_vectors = vectors[:len(documents)]
query_vectors = vectors[len(documents):]
for item, vector in zip(documents + queries, vectors, strict=True):
    item['embedding'] = vector.tolist()
# Reference rankings use NumPy Float64 accumulation over the Float32 outputs,
# independently of SQL Engine's Dart math and heap implementation.
a = query_vectors.astype(np.float64)
b = doc_vectors.astype(np.float64)
distances = 1 - np.clip((a @ b.T) / (np.linalg.norm(a, axis=1)[:, None] * np.linalg.norm(b, axis=1)[None, :]), -1, 1)
correct = 0
for i, query in enumerate(queries):
    ordered = sorted(range(len(documents)), key=lambda j: (float(distances[i, j]), documents[j]['id']))
    query['referenceResults'] = [{'id': documents[j]['id'], 'distance': float(distances[i, j])} for j in ordered]
    correct += documents[ordered[0]]['id'] == query['expectedId']
    print(f"{query['id']}: {documents[ordered[0]]['id']} (expected {query['expectedId']}, distance {distances[i, ordered[0]]:.6f})")
artifact = {
    'formatVersion': 1,
    'model': MODEL,
    'revision': REVISION,
    'dimensions': DIMENSIONS,
    'normalized': True,
    'pooling': 'attention-mask-weighted mean pooling, followed by L2 normalization',
    'maxTokens': MAX_TOKENS,
    'license': 'Apache-2.0',
    'modelUrl': f'https://huggingface.co/{MODEL}/tree/{REVISION}',
    'generatedAt': datetime.now(timezone.utc).isoformat(),
    'generator': {'python': platform.python_version(), **{name: importlib.metadata.version(name) for name in ['numpy', 'onnxruntime', 'tokenizers']}},
    'modelFiles': model.manifest['files'],
    'corpusSha256': hashlib.sha256(corpus_path.read_bytes()).hexdigest(),
    'evaluation': {'queries': len(queries), 'top1Correct': correct},
    'documents': documents,
    'queries': queries,
}
args.output.parent.mkdir(parents=True, exist_ok=True)
args.output.write_text(json.dumps(artifact, separators=(',', ':'), allow_nan=False) + '\n')
print(f'Wrote {args.output} ({args.output.stat().st_size} bytes), top-1 {correct}/{len(queries)}')
