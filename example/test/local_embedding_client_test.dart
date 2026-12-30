import 'package:example/local_embedding_client.dart';
import 'package:example/semantic_search_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sql_engine/sql_engine.dart';

Map<String, Object?> response({
  String model = miniLmModel,
  String revision = miniLmRevision,
  List<List<double>>? embeddings,
}) => <String, Object?>{
  'model': model,
  'revision': revision,
  'dimensions': 384,
  'embeddings': embeddings ?? <List<double>>[List<double>.filled(384, 0.1)],
};

void main() {
  test('posts a text batch and validates the same model identity', () async {
    final LocalEmbeddingClient client = LocalEmbeddingClient(
      baseUrl: Uri.parse('http://127.0.0.1:8766'),
      client: MockClient((http.Request request) async {
        expect(request.url.path, '/embed');
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), <String, Object?>{
          'texts': <String>['A real question'],
        });
        return http.Response(jsonEncode(response()), 200);
      }),
    );
    try {
      expect(
        (await client.embed(<String>['A real question'])).single,
        hasLength(384),
      );
    } finally {
      client.close();
    }
  });

  test(
    'rejects malformed responses and model, shape or count mismatches',
    () async {
      final List<Object> values = <Object>[
        response(model: 'other-model'),
        response(revision: 'other-revision'),
        response(embeddings: <List<double>>[]),
        response(
          embeddings: <List<double>>[
            <double>[1, 2],
          ],
        ),
        response(embeddings: <List<double>>[List<double>.filled(384, 0)]),
        <String, Object?>{'embeddings': 'invalid'},
        <Object>[],
      ];
      for (final Object value in values) {
        final LocalEmbeddingClient client = LocalEmbeddingClient(
          baseUrl: Uri.parse('http://localhost:8766'),
          client: MockClient(
            (_) async => http.Response(jsonEncode(value), 200),
          ),
        );
        try {
          await expectLater(
            client.embed(<String>['Question']),
            throwsFormatException,
          );
        } finally {
          client.close();
        }
      }
    },
  );

  test(
    'connection and HTTP errors remain actionable without echoing texts',
    () async {
      for (final bool unavailable in <bool>[true, false]) {
        final LocalEmbeddingClient client = LocalEmbeddingClient(
          baseUrl: Uri.parse('http://localhost:8766'),
          client: MockClient((http.Request request) async {
            if (unavailable) {
              throw http.ClientException('sensitive question');
            }
            return http.Response('sensitive question', 500);
          }),
        );
        try {
          await expectLater(
            client.embed(<String>['sensitive question']),
            throwsA(
              isA<StateError>().having(
                (StateError e) => e.message,
                'message',
                isNot(contains('sensitive question')),
              ),
            ),
          );
        } finally {
          client.close();
        }
      }
    },
  );

  test('malformed JSON errors omit raw server payloads', () async {
    final LocalEmbeddingClient client = LocalEmbeddingClient(
      baseUrl: Uri.parse('http://localhost:8766'),
      client: MockClient(
        (_) async => http.Response('sensitive invalid response', 200),
      ),
    );
    try {
      await expectLater(
        client.embed(<String>['Question']),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.toString(),
            'message',
            isNot(contains('sensitive')),
          ),
        ),
      );
    } finally {
      client.close();
    }
  });

  test('rejects invalid URLs and input before making a request', () async {
    final MockClient mock = MockClient((_) async {
      fail('Should not send a request');
    });
    for (final String url in <String>[
      'file:///tmp/model',
      'http://user:secret@localhost',
      'http://localhost?token=secret',
    ]) {
      expect(
        () => LocalEmbeddingClient(baseUrl: Uri.parse(url), client: mock),
        throwsFormatException,
      );
    }
    final LocalEmbeddingClient client = LocalEmbeddingClient(
      baseUrl: Uri.parse('http://localhost'),
      client: mock,
    );
    try {
      for (final List<String> texts in <List<String>>[
        <String>[],
        <String>[' '],
        List<String>.filled(65, 'x'),
        <String>['x' * 8193],
      ]) {
        await expectLater(client.embed(texts), throwsFormatException);
      }
    } finally {
      client.close();
    }
  });
}
