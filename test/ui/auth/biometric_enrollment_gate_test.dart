import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/ui/auth/biometric_enrollment_gate.dart';

void main() {
  testWidgets('첫 로그인 뒤 다음 로그인 생체인식을 제안한다',
      (WidgetTester tester) async {
    var enabled = false;
    var dismissed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: BiometricEnrollmentGate(
          shouldPrompt: () async => true,
          isSupported: () async => true,
          enable: () async {
            enabled = true;
            return true;
          },
          dismiss: () async => dismissed = true,
          child: const Text('보호된 앱'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('다음 로그인도 생체 인증으로 할까요?'), findsOneWidget);
    expect(find.text('나중에'), findsOneWidget);
    expect(find.text('생체 인증 켜기'), findsOneWidget);

    await tester.tap(find.text('생체 인증 켜기'));
    await tester.pumpAndSettle();

    expect(enabled, isTrue);
    expect(dismissed, isTrue);
    expect(find.text('보호된 앱'), findsOneWidget);
  });

  testWidgets('나중에를 선택하면 같은 로그인에서 안내를 닫는다',
      (WidgetTester tester) async {
    var dismissed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: BiometricEnrollmentGate(
          shouldPrompt: () async => true,
          isSupported: () async => true,
          enable: () async => true,
          dismiss: () async => dismissed = true,
          child: const Text('보호된 앱'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
    expect(find.text('다음 로그인도 생체 인증으로 할까요?'), findsNothing);
  });
}
