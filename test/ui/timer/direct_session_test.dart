import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/ui/widget/custom_time_text.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  testWidgets('직접 목표의 첫 구간과 복원한 마지막 구간을 모임과 공유하고 리셋하면 리듬을 쓴다', (tester) async {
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
    await tap('리셋');
    await tap('초기화');
    await tap('목표 선택');
    await tap('이번만 직접');
    await tester.enterText(find.byType(TextFormField), '40');
    await tap('집중 시작');
    if (find.text('알림 없이 시작').evaluate().isNotEmpty) await tap('알림 없이 시작');
    final first = ActiveSessionSnapshot.fromMap(
      box.get('active_timer_session_v1') as Map,
    );
    expect(first.primaryGoal.target, const Duration(minutes: 40));
    expect(first.timer.focusInterval, const Duration(minutes: 25));
    expect(status?.targetDurationMinutes, 25);

    // 첫 구간과 휴식이 끝난 뒤 다시 열면 15분 구간을 기다린다.
    await tester.pumpWidget(const SizedBox());
    await settle();
    final saved = first.toMap();
    final clock = saved['timer'] as Map;
    for (final key in ['savedAt', 'deadline']) {
      clock[key] = DateTime.parse(clock[key] as String)
          .subtract(const Duration(minutes: 36))
          .toIso8601String();
    }
    await box.put('active_timer_session_v1', saved);
    status = null;
    await showTimer(tester);
    await settle();
    expect(find.text('집중 재개 ▶️'), findsOneWidget);
    expect(tester.widget<CustomTimeText>(find.byType(CustomTimeText)).time,
        const Duration(minutes: 15));
    expect(status?.timerState, 'paused');
    final beforeResume = DateTime.now();
    await tap('집중 재개 ▶️');
    expect(status?.targetDurationMinutes, 15);
    final firstResume = status!.currentSessionStartTime!;
    expect(firstResume.isAfter(beforeResume), isTrue);
    await tap('일시정지');
    expect(status?.timerState, 'paused');
    await tap('집중 재개 ▶️');
    expect(status?.targetDurationMinutes, 15);
    expect(status!.currentSessionStartTime!.isAfter(firstResume), isTrue);

    // 30초 집중 후 먼저 쉬었다면 마지막 14분 30초의 종료 시각도 맞아야 한다.
    await tester.pumpWidget(const SizedBox());
    await settle();
    clock['timeline'] = [30000, 300000];
    await box.put('active_timer_session_v1', saved);
    status = null;
    await showTimer(tester);
    await settle();
    const short = Duration(minutes: 14, seconds: 30);
    expect(
        tester.widget<CustomTimeText>(find.byType(CustomTimeText)).time, short);
    await tap('집중 재개 ▶️');
    final sharedEnd = status!.currentSessionStartTime!
        .add(Duration(minutes: status!.targetDurationMinutes));
    expect(sharedEnd.difference(DateTime.now()).inSeconds,
        closeTo(short.inSeconds, 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
