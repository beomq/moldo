import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/timer/active_session_snapshot.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  testWidgets('이번만 직접 15분은 타이머와 모임에 반영하고 리셋 뒤에는 남기지 않는다', (tester) async {
    final uid = await prepareTimer(tester);
    tester.view.physicalSize = const Size(390, 844);
    final box = Hive.box<dynamic>('settings_$uid');
    final service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;
    MateStatus? status;
    final watch = service.getGroupMembersStatusStream([uid]).listen((mates) {
      if (mates.isNotEmpty) status = mates.single;
    });
    addTearDown(watch.cancel);
    await showTimer(tester);
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await settle();
    }

    await settle();
    await tap('목표 선택');
    await tap('이번만 직접');
    await tester.enterText(find.byType(TextFormField), '15');
    await tap('집중 시작');
    if (find.text('알림 없이 시작').evaluate().isNotEmpty) await tap('알림 없이 시작');
    final active = ActiveSessionSnapshot.fromMap(
      box.get('active_timer_session_v1') as Map,
    );
    const direct = Duration(minutes: 15);
    expect(active.primaryGoal.target, direct);
    expect(active.timer.focusInterval, direct);
    expect(active.timer.focusRemaining, direct);
    expect(status?.targetDurationMinutes, 15);
    expect((box.get('last_session_config') as Map)['focusSeconds'], 25 * 60);
    await tap('리셋');
    await tap('초기화');
    await tap('바로 시작');
    if (find.text('알림 없이 시작').evaluate().isNotEmpty) await tap('알림 없이 시작');
    expect(status?.targetDurationMinutes, 25);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
