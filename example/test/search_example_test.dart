import 'package:example/search_example.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('search page filters as you type', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SearchExamplePage()));
    await tester.enterText(find.byType(TextField), 'wire head');
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsOneWidget);
    expect(find.textContaining('Wireless Headphones'), findsOneWidget);
  });

  testWidgets('clearing or missing a query empties the list', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SearchExamplePage()));
    await tester.enterText(find.byType(TextField), 'head');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(3));

    for (final String query in <String>['', 'zeppelin', '"(']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNothing, reason: query);
      expect(tester.takeException(), isNull);
    }
  });
}
