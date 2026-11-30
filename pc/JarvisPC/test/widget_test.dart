import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis_pc/main.dart';

void main() {
  testWidgets('JarvisPcApp builds', (WidgetTester tester) async {
    await tester.pumpWidget(const JarvisPcApp());
    expect(find.text('J.A.R.V.I.S. PC'), findsOneWidget);
  });
}
