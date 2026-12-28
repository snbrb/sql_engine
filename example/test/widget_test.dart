import 'package:example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home page lists the demo actions', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('sql_engine Example'), findsOneWidget);
    expect(find.text('Create Database'), findsOneWidget);
    expect(find.text('Insert Data'), findsOneWidget);
    expect(find.text('2.1 features demo'), findsOneWidget);

    // The list is lazy, so the last entry has to be scrolled into view.
    await tester.scrollUntilVisible(find.text('Full-text search (2.2)'), 100);
    expect(find.text('Full-text search (2.2)'), findsOneWidget);
  });
}
