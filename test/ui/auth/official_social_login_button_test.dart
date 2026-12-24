import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/social_auth_service.dart';
import 'package:moldo/ui/auth/auth_gate.dart';

void main() {
  testWidgets('소셜 로그인 원형 마크는 각 제공자별 진입점을 제공한다', (WidgetTester tester) async {
    var taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SocialLoginIconButton(
                provider: SocialLoginProvider.google,
                onPressed: () => taps++,
              ),
              SocialLoginIconButton(
                provider: SocialLoginProvider.kakao,
                onPressed: () => taps++,
              ),
              SocialLoginIconButton(
                provider: SocialLoginProvider.naver,
                onPressed: () => taps++,
              ),
              SocialLoginIconButton(
                provider: SocialLoginProvider.apple,
                onPressed: () => taps++,
              ),
            ],
          ),
        ),
      ),
    );

    for (final provider in SocialLoginProvider.values) {
      await tester.tap(find.byKey(Key('social-login-icon-${provider.name}')));
    }

    expect(taps, SocialLoginProvider.values.length);
  });
}
