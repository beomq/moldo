import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/app_environment.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';

void main() {
  setUp(MockAuthSession.reset);

  testWidgets('mock 로그아웃은 테스트 데이터 대신 세션만 종료한다',
      (WidgetTester tester) async {
    expect(appEnvironment, AppEnvironment.mock);

    await SettingsViewModel().logout();

    await tester.pumpWidget(const MaterialApp(home: AuthGate()));

    expect(find.byKey(const Key('mock-login')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mock-login')));
    expect(MockAuthSession.isSignedIn.value, isTrue);
  }, skip: appEnvironment != AppEnvironment.mock);
}
