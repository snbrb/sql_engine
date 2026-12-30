import 'package:http/http.dart' as http;
import 'package:sql_engine/sql_engine.dart';

import 'semantic_search_data.dart';

/// Calls the example's local Python MiniLM server. SQL Engine never calls it.
class LocalEmbeddingClient {
  final Uri baseUrl;
  final http.Client _client;

  factory LocalEmbeddingClient({required Uri baseUrl, http.Client? client}) {
    if (!<String>['http', 'https'].contains(baseUrl.scheme) ||
        baseUrl.host.isEmpty ||
        baseUrl.userInfo.isNotEmpty ||
        baseUrl.hasQuery ||
        baseUrl.hasFragment) {
      throw const FormatException(
        'Enter an http:// or https:// embedding server URL.',
      );
    }
    return LocalEmbeddingClient._(baseUrl, client ?? http.Client());
  }

  LocalEmbeddingClient._(this.baseUrl, this._client);

  Future<List<List<double>>> embed(List<String> texts) async {
    if (texts.isEmpty ||
        texts.length > 64 ||
        texts.any((String t) => t.trim().isEmpty || t.length > 8192)) {
      throw const FormatException('Provide 1–64 texts of 1–8192 characters.');
    }
    final http.Response response;
    try {
      response = await _client
          .post(
            baseUrl.resolve('/embed'),
            headers: <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(<String, Object>{'texts': texts}),
          )
          .timeout(const Duration(seconds: 30));
    } on Object {
      throw StateError(
        'Could not reach the local embedding server. Start serve.py and check its URL.',
      );
    }
    if (response.statusCode != 200) {
      throw StateError(
        'The embedding server returned HTTP ${response.statusCode}.',
      );
    }
    try {
      final Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on Object {
        throw const FormatException(
          'The embedding server returned invalid JSON.',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'The embedding server returned an invalid response.',
        );
      }
      final Map<String, dynamic> data = decoded;
      if (data['model'] != miniLmModel ||
          data['revision'] != miniLmRevision ||
          data['dimensions'] != miniLmDimensions) {
        throw const FormatException(
          'The server uses a different model or revision. Use the provided MiniLM server.',
        );
      }
      final List<dynamic> embeddings = data['embeddings'] as List<dynamic>;
      if (embeddings.length != texts.length) {
        throw const FormatException(
          'The embedding server returned an incomplete batch.',
        );
      }
      return embeddings.map((dynamic item) {
        final List<double> vector =
            (item as List<dynamic>)
                .map((dynamic n) => (n as num).toDouble())
                .toList();
        if (vector.length != miniLmDimensions ||
            vector.any((double n) => !n.isFinite) ||
            vector.every((double n) => n == 0)) {
          throw const FormatException(
            'The embedding server returned an invalid vector.',
          );
        }
        return vector;
      }).toList();
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException(
        'The embedding server returned an invalid response.',
      );
    }
  }

  void close() => _client.close();
}
