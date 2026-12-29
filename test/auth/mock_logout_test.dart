import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/app_environment.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';

void main() {
  final cancelled = <int>[];
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'cancel') {
          cancelled.add((call.arguments as Map)['id'] as int);
        }
        return true;
      },
    );
    await NotificationManager().init();
  });
  setUp(cancelled.clear);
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

    // 가짜 시계 밖에서 초기화한 알림 채널의 취소 응답까지 기다린다.
    await tester.runAsync(() => SettingsViewModel().logout());
    expect(cancelled, [NotificationManager.morningReminderId, 301]);

    await tester.pumpWidget(const MaterialApp(home: AuthGate()));

    expect(find.byKey(const Key('mock-login')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mock-login')));
    expect(MockAuthSession.isSignedIn.value, isTrue);
  }, skip: appEnvironment != AppEnvironment.mock);
}
