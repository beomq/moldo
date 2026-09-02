import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:moldo/ui/tab_page.dart';

void main() {
  testWidgets(
    'production Firebase failure renders blocking retry without app body',
    (WidgetTester tester) async {
      var retries = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            onRetry: () {
              retries += 1;
            },
          ),
        ),
      );

      expect(
          find.byKey(const Key('firebase-bootstrap-blocked')), findsOneWidget);
      expect(find.byKey(const Key('firebase-bootstrap-retry')), findsOneWidget);
      expect(find.byType(TabPage), findsNothing);

      await tester.tap(find.byKey(const Key('firebase-bootstrap-retry')));
      expect(retries, 1);
    },
  );
}
