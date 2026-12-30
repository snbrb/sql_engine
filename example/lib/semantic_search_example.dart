import 'dart:async';

import 'package:flutter/foundation.dart' as platform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sql_engine/sql_engine.dart';

import 'local_embedding_client.dart';
import 'semantic_search_data.dart';
import 'semantic_search_store.dart';

/// Real MiniLM embeddings: offline preset questions, or live local inference.
class SemanticSearchExamplePage extends StatefulWidget {
  const SemanticSearchExamplePage({super.key});

  @override
  State<SemanticSearchExamplePage> createState() =>
      _SemanticSearchExamplePageState();
}

class _SemanticSearchExamplePageState extends State<SemanticSearchExamplePage> {
  final SemanticSearchStore _store = SemanticSearchStore(
    dbPath: platform.kIsWeb ? 'sql_engine_semantic_demo.sqlite' : ':memory:',
  );
  final TextEditingController _question = TextEditingController();
  final TextEditingController _server = TextEditingController(
    text: 'http://127.0.0.1:8766',
  );
  SemanticDataset? _dataset;
  List<VectorSearchResult> _hits = <VectorSearchResult>[];
  String? _selectedQuery;
  String? _error;
  String _status = 'Loading real embeddings…';
  bool _busy = true;
  bool _live = false;
  bool _closed = false;
  Future<void> _operation = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _operation = _load();
  }

  Future<void> _load() async {
    try {
      final SemanticDataset data = SemanticDataset.fromJson(
        await rootBundle.loadString('assets/minilm_embeddings.json'),
      );
      await _store.open();
      await _store.index(data.documents);
      final List<VectorSearchResult> hits = await _store.search(
        data.queries.first.embedding,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _dataset = data;
        _selectedQuery = data.queries.first.id;
        _question.text = data.queries.first.text;
        _hits = hits;
        _status =
            '${data.documents.length} notes indexed locally · 384 dimensions';
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not prepare semantic search: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _selectQuestion(String? id) {
    if (id == null) {
      return;
    }
    final SemanticText query = _dataset!.queries.singleWhere(
      (SemanticText q) => q.id == id,
    );
    setState(() {
      _selectedQuery = id;
      _question.text = query.text;
    });
    _operation = _search();
  }

  Future<void> _search() async {
    final SemanticDataset? data = _dataset;
    if (_busy || data == null) {
      return;
    }
    if (_question.text.trim().isEmpty) {
      setState(() => _error = 'Enter a question first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    LocalEmbeddingClient? client;
    final Stopwatch watch = Stopwatch()..start();
    try {
      final List<double> embedding;
      if (_live) {
        client = LocalEmbeddingClient(baseUrl: Uri.parse(_server.text.trim()));
        embedding =
            (await client.embed(<String>[_question.text.trim()])).single;
      } else {
        embedding =
            data.queries
                .singleWhere((SemanticText q) => q.id == _selectedQuery)
                .embedding;
      }
      if (!mounted) {
        return;
      }
      final List<VectorSearchResult> hits = await _store.search(embedding);
      if (!mounted) {
        return;
      }
      setState(() {
        _hits = hits;
        _status =
            '${data.documents.length} notes searched locally · ${watch.elapsedMilliseconds} ms${_live ? ' including local embedding' : ''}';
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _hits = <VectorSearchResult>[];
          _error = e.toString();
        });
      }
    } finally {
      client?.close();
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _shutdown() async {
    if (_closed) {
      return;
    }
    _closed = true;
    await _operation;
    await _store.close();
  }

  @override
  void dispose() {
    _question.dispose();
    _server.dispose();
    unawaited(_shutdown());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SemanticDataset? data = _dataset;
    return Scaffold(
      appBar: AppBar(title: const Text('Semantic search with real embeddings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          const Text(
            'Find notes by meaning',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Real MiniLM embeddings. SQLite stores the notes and finds the nearest matches on this device.',
          ),
          const SizedBox(height: 16),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Generate embeddings locally'),
            subtitle: Text(
              _live
                  ? 'Type any question; a local MiniLM server generates its embedding.'
                  : 'Offline demo: choose a question with a bundled model-generated embedding.',
            ),
            value: _live,
            onChanged:
                _busy || data == null
                    ? null
                    : (bool value) => setState(() {
                      _live = value;
                      _error = null;
                      _hits = <VectorSearchResult>[];
                    }),
          ),
          if (_live) ...<Widget>[
            TextField(
              controller: _server,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Local embedding server URL',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _question,
              enabled: !_busy,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Ask about your notes',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) {
                _operation = _search();
              },
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed:
                  _busy
                      ? null
                      : () {
                        _operation = _search();
                      },
              icon: const Icon(Icons.search),
              label: const Text('Search notes'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Start tool/real_embeddings/serve.py on your computer. The app does not download a model or call a cloud API.',
            ),
          ] else if (data != null)
            DropdownButtonFormField<String>(
              initialValue: _selectedQuery,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Choose a question',
                border: OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<String>>[
                for (final SemanticText query in data.queries)
                  DropdownMenuItem<String>(
                    value: query.id,
                    child: Text(
                      query.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy ? null : _selectQuestion,
            ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          Text(_status, key: const ValueKey<String>('semantic-status')),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          for (int i = 0; i < _hits.length; i++)
            Card(
              key: ValueKey<String>('semantic-result-${_hits[i].id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${i + 1}. ${_hits[i].metadata?['title']}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(_hits[i].metadata?['text'] as String? ?? ''),
                    const SizedBox(height: 8),
                    Text(
                      'Cosine distance ${_hits[i].distance.toStringAsFixed(4)} · ${_hits[i].metadata?['category']}',
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          const Text(
            'Smaller distance means a closer match, not a confidence percentage. These are retrieved notes, not an LLM-generated answer.',
          ),
        ],
      ),
    );
  }
}
