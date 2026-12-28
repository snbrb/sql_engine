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
}
