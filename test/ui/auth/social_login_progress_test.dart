import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/social_auth_service.dart';
import 'package:moldo/ui/auth/auth_gate.dart';

void main() {
  for (final provider in SocialLoginProvider.values) {
    testWidgets('$provider 로그인 진행 상태는 제공자를 식별한다', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SocialLoginProgress(provider: provider),
          ),
        ),
      );

      expect(
        find.byKey(Key('social-login-progress-${provider.name}')),
        findsOneWidget,
      );
    });
  }
}
