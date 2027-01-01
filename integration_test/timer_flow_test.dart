import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:moldo/main.dart' as app;
import 'package:patrol_finders/patrol_finders.dart';

/// 서버 없이 도는 Mock 모드에서 집중 한 번을 처음부터 끝까지 진행한다.
///
/// flutter test integration_test/timer_flow_test.dart --dart-define=ENV=mock
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  patrolWidgetTest(
    '집중을 시작하고 1분 뒤 끝내면 보상을 받고 대기 화면으로 돌아온다',
    config: const PatrolTesterConfig(
      visibleTimeout: Duration(seconds: 60),
      settlePolicy: SettlePolicy.trySettle,
    ),
    ($) async {
      app.main();
      // 첫 화면은 기기 언어로 나온다. 그다음부터는 한국어로 확인한다.
      await $(find.textContaining(RegExp('바로 시작|Quick Start')))
          .waitUntilVisible();
      await $.tester.element(find.byType(Scaffold).first).setLocale(
            const Locale('ko'),
          );
      await $('타이머').waitUntilVisible();

      await $('바로 시작').tap();
      // 알림 권한이 이미 있는 기기에서는 묻지 않고 바로 시작한다.
      await $.pump(const Duration(seconds: 2));
      if ($('알림 없이 시작').exists) await $('알림 없이 시작').tap();
      await $('일시정지').waitUntilVisible();

      // 1분을 채워야 기록되고 보상이 나온다.
      final recordableAt = DateTime.now().add(const Duration(seconds: 62));
      while (DateTime.now().isBefore(recordableAt)) {
        await $.pump(const Duration(seconds: 1));
      }

      await $('중단').tap();
      await $('타이머 종료').tap();

      await $('세션 완료').waitUntilVisible();
      expect($('EXP'), findsOneWidget);
      expect($('젬'), findsOneWidget);
      expect($('몰두 P'), findsOneWidget);

      await $('확인').tap();
      await $('바로 시작').waitUntilVisible();
    },
  );
}
