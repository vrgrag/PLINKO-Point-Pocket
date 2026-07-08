import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:point_pocket/gateway/coin_button.dart';

void main() {
  testWidgets('CoinButton renders its label', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CoinButton(label: 'Tap Me', onTap: () {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Tap Me'), findsOneWidget);
  });
}
