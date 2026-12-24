import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:moldo/ui/tab_page.dart';

void main() {
  testWidgets(
    'production backend failure renders blocking retry without app body',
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
          find.byKey(const Key('backend-bootstrap-blocked')), findsOneWidget);
      expect(find.byKey(const Key('backend-bootstrap-retry')), findsOneWidget);
      expect(find.byType(TabPage), findsNothing);

      await tester.tap(find.byKey(const Key('backend-bootstrap-retry')));
      expect(retries, 1);
    },
  );
}
