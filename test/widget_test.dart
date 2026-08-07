import 'package:flutter_test/flutter_test.dart';
import 'package:spt/main.dart';

void main() {
  testWidgets('App shows intro screen content', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Elevate Your Grades'), findsOneWidget);
    expect(find.text('AI-Powered Student Insights'), findsOneWidget);
  });
}
