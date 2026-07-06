import 'package:flutter_test/flutter_test.dart';

import 'package:point_pocket/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const PointPocketApp());
    await tester.pump();
    expect(find.byType(PointPocketApp), findsOneWidget);
  });
}
