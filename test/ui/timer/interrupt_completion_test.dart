import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/timer_snapshot.dart';
import 'package:moldo/ui/timer/widget/timer_dial.dart';
import 'package:moldo/ui/widget/sega_button.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  testWidgets('마감과 중단이 겹쳐도 창은 남지 않고 15분·젬·모임을 한 번만 정산한다', (tester) async {
    final uid = await prepareTimer(tester);
    final box = Hive.box<dynamic>('settings_$uid');
    final service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;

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

    // 같은 가짜 시계에서, 마감 직전 누른 버튼이 늦게 도착하는 경우도 본다.
    for (final lateTap in [null, '타이머 종료', '휴식하기']) {
      await box.clear();
      await UserSession.studies.clear();
      await box.put('notification_permission_prompted', true);
      const id = 'free';
      await service.createGroup(MoldoGroup.fromMap({
        'groupId': id,
        'groupName': '자유 모임',
        'category': '개발',
        'members': [uid],
        'createdAt': DateTime.now().toIso8601String(),
        'targetStudySeconds': 0,
      }));
      await showTimer(tester);
      await settle();
      await tap('목표 선택');
      await tap('이번만 직접');
      await tester.enterText(find.byType(TextFormField), '15');
      final group = find.widgetWithText(CheckboxListTile, '자유 모임');
      await tester.ensureVisible(group);
      if (tester.widget<CheckboxListTile>(group).value != true) {
        await tester.tap(group);
        await settle();
      }
      await tap('집중 시작');
      final timer = tester.widget<TimerDial>(find.byType(TimerDial)).viewModel;
      final active = ActiveSessionSnapshot.fromMap(
        box.get(ActiveSessionStore.key) as Map,
      );
      await tap('중단');
      await tap('계속 집중');
      expect(timer.currentPhase, TimerPhase.focusing);
      await tap('중단');
      final pressed = lateTap == null
          ? null
          : tester
              .widget<SegaButton>(find.widgetWithText(SegaButton, lateTap))
              .onPressed;

      // 중단 창이 열린 채 잠금 중 마감이 지났다. 결과 창은 한참 뒤에 닫는다.
      final saved = timer.snapshot().toMap();
      for (final key in ['deadline', 'savedAt']) {
        saved[key] = DateTime.parse(saved[key] as String)
            .subtract(const Duration(minutes: 17))
            .toIso8601String();
      }
      timer.restore(TimerSnapshot.fromMap(saved));
      pressed?.call();
      await settle();
      await tester.pump(const Duration(minutes: 30));
      await tap('확인');

      expect(timer.currentPhase, TimerPhase.idle);
      expect(box.containsKey(ActiveSessionStore.key), isFalse);
      expect(box.get('moldo_gems'), 20);
      expect(
          UserSession.studies.values.single.totalStudyTime, '0:15:00.000000');
      expect(box.get('group_focus_settlements_v1'), [active.settlementId]);
      expect(box.get('group_focus_seconds_${active.rewardDay}'), {id: 900});
      final room = (await service.getMyGroupsStream(uid).first)
          .singleWhere((group) => group.groupId == id);
      expect(room.checkedInMembers, [uid]);
      expect(room.guestbook.single['message'], endsWith('출석 완료! 🌱'));
      expect(find.text('휴식하기'), findsNothing);
      expect(find.text('확인'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
      await service.deleteGroup(id);
    }
  });
}
