"""Development-only local embedding server. No model downloads or inference APIs."""
import argparse
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path

from minilm import DIMENSIONS, MODEL, REVISION, MiniLm

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--cache', type=Path, default=Path.home() / '.cache/sql_engine/minilm')
parser.add_argument('--host', default='127.0.0.1')
parser.add_argument('--port', type=int, default=8766)
args = parser.parse_args()
model = MiniLm(args.cache)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass  # Do not log submitted texts.

    def respond(self, status, body):
        data = b'' if status == 204 else json.dumps(body, allow_nan=False).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        # Local Flutter web development only; no credentials are accepted.
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type')
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self.respond(204, {})

    def do_GET(self):
        if self.path != '/health':
            self.respond(404, {'error': 'Not found'})
            return
        self.respond(200, {'model': MODEL, 'revision': REVISION, 'dimensions': DIMENSIONS})

    def do_POST(self):
        if self.path != '/embed':
            self.respond(404, {'error': 'Not found'})
            return
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if not 0 < length <= 1_000_000:
                raise ValueError()
            body = json.loads(self.rfile.read(length))
            texts = body['texts']
            if not isinstance(texts, list) or not 1 <= len(texts) <= 64 or any(not isinstance(text, str) or not text.strip() or len(text) > 8192 for text in texts):
                raise ValueError()
        except (ValueError, TypeError, KeyError, json.JSONDecodeError):
            self.respond(400, {'error': 'Provide 1-64 non-blank texts, each at most 8192 characters, in a JSON texts array.'})
            return
        try:
            vectors = model.encode(texts)
            self.respond(200, {'model': MODEL, 'revision': REVISION, 'dimensions': DIMENSIONS, 'embeddings': vectors.tolist()})
        except Exception:
            self.respond(500, {'error': 'Embedding generation failed'})


print(f'MiniLM ready at http://{args.host}:{args.port}; model {MODEL}@{REVISION}; CPU inference; cached files only', flush=True)
HTTPServer((args.host, args.port), Handler).serve_forever()
