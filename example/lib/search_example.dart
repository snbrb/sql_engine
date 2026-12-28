import 'package:flutter/material.dart';
import 'package:sql_engine/sql_engine.dart';

import 'models/product.dart';

/// Search-as-you-type over a local table.
class SearchExamplePage extends StatefulWidget {
  const SearchExamplePage({super.key});

  @override
  State<SearchExamplePage> createState() => _SearchExamplePageState();
}

class _SearchExamplePageState extends State<SearchExamplePage> {
  // In memory to keep the demo self-contained; pass a file path to persist.
  final SqlEngineDatabase db = SqlEngineDatabase(enableLog: false)
    ..registerTable(<SqlEngineTable>[const ProductTable()]);

  late final Future<void> _ready = _open();
  List<SqlSearchResult<Product>> _hits = <SqlSearchResult<Product>>[];
  String _query = '';

  Future<void> _open() async {
    await db.open(); // creates the FTS5 index and its triggers
    await db.insertAllProducts(const <Product>[
      Product(
        name: 'Wireless Headphones',
        description: 'Over-ear with noise cancelling',
      ),
      Product(name: 'Headphone Stand', description: 'Solid walnut'),
      Product(name: 'Bluetooth Speaker', description: 'Portable and wireless'),
      Product(name: 'USB-C Cable', description: 'Charges headphones quickly'),
    ]);
  }

  Future<void> _search(String query) async {
    _query = query;
    await _ready;
    final hits = await db.searchProducts(
      query,
      mode: SqlSearchMode.prefix,
      // Control characters mark the matches, so product text that happens to
      // contain brackets or tags is never mistaken for a marker.
      highlight: const SqlHighlight(start: '\u0001', end: '\u0002'),
    );
    // Ignore the answer to a query that has since been typed over.
    if (mounted && query == _query) {
      setState(() => _hits = hits);
    }
  }

  @override
  void dispose() {
    db.close();
    super.dispose();
  }

  /// [text] with the highlighted parts in bold.
  Widget _highlighted(String text) {
    final parts = text.split(RegExp('[\u0001\u0002]'));
    return Text.rich(
      TextSpan(
        children: <TextSpan>[
          for (var i = 0; i < parts.length; i++)
            TextSpan(
              text: parts[i],
              style:
                  i.isOdd ? const TextStyle(fontWeight: FontWeight.bold) : null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Full-text search')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Try "wire head"',
              ),
              onChanged: _search,
            ),
          ),
          Expanded(
            child: ListView(
              children: <Widget>[
                for (final hit in _hits)
                  ListTile(
                    title: _highlighted(
                      hit.highlights['name'] ?? hit.model.name,
                    ),
                    subtitle: _highlighted(
                      hit.highlights['description'] ?? hit.model.description,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
