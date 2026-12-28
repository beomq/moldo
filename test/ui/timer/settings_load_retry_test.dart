import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/timer/widget/session_start_sheet.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  testWidgets('설정을 읽지 못하면 알리고, 다시 시도하면 저장된 집중 시간으로 연다', (tester) async {
    final uid = await prepareTimer(tester);
    final box = Hive.box<dynamic>('settings_$uid');
    await tester.runAsync(() async => SocialServiceFactory.create());

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await box.put('last_session_config', '읽을 수 없는 값');
    await showTimer(tester);
    await settle();

    await tester.tap(find.text('목표 선택'));
    await settle();
    expect(find.text('집중 설정을 불러오지 못했습니다.'), findsOneWidget);
    expect(find.byType(SessionStartSheet), findsNothing);
    expect(box.get('last_session_config'), '읽을 수 없는 값');

    final saved = SessionConfig.defaultConfig().copyWith(focusSeconds: 45 * 60);
    await box.put('last_session_config', saved.toMap());
    await tester.tap(find.text('다시 시도'));
    await settle();
    expect(find.byType(SessionStartSheet), findsOneWidget);
    expect(find.textContaining('집중 45분 ·'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
