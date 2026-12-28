import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/timer/active_session_snapshot.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  testWidgets('목표 선택 창은 최근 기록과 상관없이 마지막에 정한 집중 시간으로 열고 시작한다', (tester) async {
    final uid = await prepareTimer(tester);
    final box = Hive.box<dynamic>('settings_$uid');
    await box.put('notification_permission_prompted', true);
    // 모의 모임 서비스는 만들 때 반복 타이머를 걸어서, 가짜 시간 밖에서 만든다.
    await tester.runAsync(() async => SocialServiceFactory.create());

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label).first);
      await settle();
    }

    Future<void> startAndReset(int minutes) async {
      await tap('집중 시작');
      final focus = Duration(minutes: minutes);
      final active = ActiveSessionSnapshot.fromMap(
        box.get('active_timer_session_v1') as Map,
      );
      expect(active.timer.focusInterval, focus);
      expect(
        (box.get('last_session_config') as Map)['focusSeconds'],
        focus.inSeconds,
      );
      await tap('리셋');
      await tap('초기화');
    }

    Future<void> reopenAndStart(int minutes) async {
      await tap('목표 선택');
      expect(find.textContaining('집중 $minutes분 ·'), findsOneWidget);
      await startAndReset(minutes);
    }

    await showTimer(tester);
    await settle();
    await tap('목표 선택');
    await tap('집중 리듬');
    await tap('50분');
    await startAndReset(50);
    await reopenAndStart(50);

    await Hive.box<StudyData>(uid).add(StudyData(
      date: DateTime.now().toIso8601String().substring(0, 10),
      totalStudyTime: '00:25:00',
      targetedStudyTime: '02:00:00',
      totalBreakTime: '00:05:00',
      studyAndBreakTime: const [Duration(minutes: 25), Duration(minutes: 5)],
    ));
    await reopenAndStart(50);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
