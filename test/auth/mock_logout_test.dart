import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/app_environment.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';

void main() {
  setUp(MockAuthSession.reset);

  test('위젯 데이터 삭제 실패와 무관하게 인증 로그아웃을 완료한다', () async {
    var signedOut = false;
    final viewModel = SettingsViewModel(
      widgetClear: () => Future<void>.error(StateError('plugin failed')),
      authSignOut: () async => signedOut = true,
    );

    await expectLater(viewModel.logout(), completes);

    expect(signedOut, isTrue);
  });

  testWidgets('mock 로그아웃은 테스트 데이터 대신 세션만 종료한다', (WidgetTester tester) async {
    expect(appEnvironment, AppEnvironment.mock);

    await SettingsViewModel().logout();

    await tester.pumpWidget(const MaterialApp(home: AuthGate()));

    expect(find.byKey(const Key('mock-login')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mock-login')));
    expect(MockAuthSession.isSignedIn.value, isTrue);
  }, skip: appEnvironment != AppEnvironment.mock);
}
