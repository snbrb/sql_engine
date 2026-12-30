"""Pinned MiniLM ONNX inference used only to generate/demo real embeddings."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import urllib.request

import numpy as np
import onnxruntime as ort
from tokenizers import Padding, Tokenizer, Truncation

MODEL = 'sentence-transformers/all-MiniLM-L6-v2'
REVISION = '1110a243fdf4706b3f48f1d95db1a4f5529b4d41'
DIMENSIONS = 384
MAX_TOKENS = 256


class MiniLm:
    def __init__(self, cache: Path, download: bool = False):
        cache.mkdir(parents=True, exist_ok=True)
        self.cache = cache
        names = {'model.onnx': 'onnx/model.onnx', 'tokenizer.json': 'tokenizer.json'}
        if download:
            metadata_url = f'https://huggingface.co/api/models/{MODEL}/revision/{REVISION}?blobs=true'
            with urllib.request.urlopen(metadata_url, timeout=60) as response:
                metadata = json.load(response)
            if metadata['sha'] != REVISION:
                raise ValueError('Model revision does not match the pinned version')
            for local, remote in names.items():
                target = cache / local
                if not target.exists():
                    partial = target.with_suffix('.partial')
                    try:
                        urllib.request.urlretrieve(f'https://huggingface.co/{MODEL}/resolve/{REVISION}/{remote}', partial)
                        partial.replace(target)
                    finally:
                        partial.unlink(missing_ok=True)
                entry = next(item for item in metadata['siblings'] if item['rfilename'] == remote)
                lfs = entry.get('lfs', {})
                expected = lfs.get('sha256')
                if expected and hashlib.sha256(target.read_bytes()).hexdigest() != expected:
                    raise ValueError(f'Upstream checksum mismatch: {local}')
            manifest = {
                'model': MODEL,
                'revision': REVISION,
                'files': {name: hashlib.sha256((cache / name).read_bytes()).hexdigest() for name in names},
            }
            (cache / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
        manifest_path = cache / 'manifest.json'
        if not manifest_path.exists():
            raise FileNotFoundError('Model not cached. Run generate.py --download once first.')
        self.manifest = json.loads(manifest_path.read_text())
        if self.manifest.get('model') != MODEL or self.manifest.get('revision') != REVISION:
            raise ValueError('Cached model identity does not match the pinned model')
        for name in names:
            if hashlib.sha256((cache / name).read_bytes()).hexdigest() != self.manifest['files'][name]:
                raise ValueError(f'Cached model checksum mismatch: {name}')
        tokenizer = Tokenizer.from_file(str(cache / 'tokenizer.json'))
        tokenizer.truncation = Truncation(max_length=MAX_TOKENS)
        tokenizer.padding = Padding(pad_id=0, pad_token='[PAD]')
        self.tokenizer = tokenizer.compile()
        options = ort.SessionOptions()
        options.intra_op_num_threads = 2
        self.session = ort.InferenceSession(str(cache / 'model.onnx'), sess_options=options, providers=['CPUExecutionProvider'])

    def encode(self, texts: list[str]) -> np.ndarray:
        if not texts:
            raise ValueError('At least one text is required')
        tokens = self.tokenizer.encode_batch(texts)
        all_inputs = {
            'input_ids': np.asarray([item.ids for item in tokens], dtype=np.int64),
            'attention_mask': np.asarray([item.attention_mask for item in tokens], dtype=np.int64),
            'token_type_ids': np.asarray([item.type_ids for item in tokens], dtype=np.int64),
        }
        inputs = {entry.name: all_inputs[entry.name] for entry in self.session.get_inputs()}
        hidden = self.session.run(None, inputs)[0]
        if hidden.ndim != 3 or hidden.shape[2] != DIMENSIONS:
            raise ValueError('Unexpected model output shape')
        mask = all_inputs['attention_mask'].astype(np.float32)[..., None]
        pooled = (hidden * mask).sum(axis=1) / np.maximum(mask.sum(axis=1), 1e-9)
        vectors = pooled / np.maximum(np.linalg.norm(pooled, axis=1, keepdims=True), 1e-12)
        if not np.isfinite(vectors).all():
            raise ValueError('Model produced a non-finite embedding')
        return vectors.astype(np.float32)
