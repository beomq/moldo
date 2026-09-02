import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

void main() {
  testWidgets('Apple 로그인은 공식 네이티브 버튼을 사용한다',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OfficialAppleSignInButton(onPressed: () {}),
        ),
      ),
    );

    expect(find.byType(SignInWithAppleButton), findsOneWidget);
  });
}
