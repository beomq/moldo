import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/biometric_authenticator.dart';
import 'package:moldo/ui/auth/biometric_lock_gate.dart';

class _SuccessfulAuthenticator implements BiometricAuthenticator {
  @override
  Future<bool> authenticate() async => true;

  @override
  Future<bool> isSupported() async => true;
}

void main() {
  testWidgets('활성화된 생체인식은 인증 전까지 앱을 잠근다',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BiometricLockGate(
          isEnabled: () async => true,
          authenticator: _SuccessfulAuthenticator(),
          child: const Text('보호된 앱', key: Key('protected-app')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('biometric-lock')), findsOneWidget);
    expect(find.byKey(const Key('protected-app')), findsNothing);

    await tester.tap(find.byKey(const Key('biometric-unlock')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('protected-app')), findsOneWidget);
  });
}
