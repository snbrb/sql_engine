import 'package:example/main.dart';
import 'package:example/semantic_search_example.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> runUntilReady(
  WidgetTester tester,
  Future<void> Function() action,
) async {
  // Asset decoding and the SQLite driver's first native-library initialization
  // use real I/O. Let those futures finish outside the widget fake clock.
  await tester.runAsync(() async {
    await action();
    final Stopwatch deadline = Stopwatch()..start();
    while (deadline.elapsed < const Duration(seconds: 5)) {
      // Advance route transitions too: their page may be built on a later frame.
      await tester.pump(const Duration(milliseconds: 50));
      final bool pageBuilt =
          find
              .byKey(const ValueKey<String>('semantic-status'))
              .evaluate()
              .isNotEmpty;
      if (pageBuilt &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  await tester.pumpAndSettle();
  expect(find.byType(LinearProgressIndicator), findsNothing);
}

void main() {
  testWidgets(
    'real-embedding offline page retrieves notes for preset questions',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await runUntilReady(
        tester,
        () => tester.pumpWidget(
          const MaterialApp(home: SemanticSearchExamplePage()),
        ),
      );
      expect(find.textContaining('9 notes indexed locally'), findsOneWidget);
      expect(
        tester.widget<Card>(find.byType(Card).first).key,
        const ValueKey<String>('semantic-result-offline'),
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await runUntilReady(
        tester,
        () => tester.tap(
          find
              .text('What can I wear to stay comfortable in freezing weather?')
              .last,
        ),
      );
      expect(
        tester.widget<Card>(find.byType(Card).first).key,
        const ValueKey<String>('semantic-result-jacket'),
      );
      expect(find.textContaining('Cosine distance'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('live mode accepts free text and validates an empty question', (
    WidgetTester tester,
  ) async {
    await runUntilReady(
      tester,
      () => tester.pumpWidget(
        const MaterialApp(home: SemanticSearchExamplePage()),
      ),
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).last, '');
    await tester.ensureVisible(find.text('Search notes'));
    await tester.tap(find.text('Search notes'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a question first.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('home page opens the semantic search example', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.scrollUntilVisible(
      find.text('Vector search with real embeddings'),
      200,
    );
    await runUntilReady(
      tester,
      () => tester.tap(find.text('Vector search with real embeddings')),
    );
    expect(find.byType(SemanticSearchExamplePage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('leaving while embeddings load closes without late setState', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SemanticSearchExamplePage()),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
