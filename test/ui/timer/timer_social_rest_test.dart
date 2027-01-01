import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/timer/widget/timer_dial.dart';

import 'timer_fixture.dart';

void main() {
  testWidgets('모임에 오늘과 주간 집중 합계를 보내고 집중, 휴식, 멈춤을 구분한다', (tester) async {
    final uid = await prepareTimer(tester);
    final today = DateTime.now();
    Future<void> record(int daysAgo, Duration focus) async {
      final day = DateTime(today.year, today.month, today.day - daysAgo);
      await UserSession.studies.add(StudyData(
        date: day.toIso8601String().substring(0, 10),
        totalStudyTime: focus.toString(),
        targetedStudyTime: '1:00:00.000000',
        totalBreakTime: '0:00:00.000000',
        studyAndBreakTime: const [],
      ));
    }

    // 가져온 기록에는 같은 날짜가 여러 번 있을 수 있다.
    await record(
        0, const Duration(minutes: 14, seconds: 45, milliseconds: 500));
    await record(
        0, const Duration(minutes: 15, seconds: 14, milliseconds: 500));
    await record(6, const Duration(minutes: 130));
    await record(7, const Duration(minutes: 20));

    // 모의 모임 서비스는 만들 때 반복 타이머를 걸어서, 가짜 시간 밖에서 만든다.
    final service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;
    var shared = '';
    final states = <String>[];
    MateStatus? status;
    DateTime? startedAt;
    final watch = service.getGroupMembersStatusStream([uid]).listen((mates) {
      if (mates.isEmpty) return;
      shared = mates.single.timerState;
      if (states.lastOrNull != shared) states.add(shared);
      status = mates.single;
      startedAt = mates.single.currentSessionStartTime;
    });
    addTearDown(watch.cancel);

    await showTimer(tester);
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await settle();
    }

    await settle();
    await tap('바로 시작');
    if (find.text('알림 없이 시작').evaluate().isNotEmpty) await tap('알림 없이 시작');
    expect(shared, 'focusing');

    expect(status?.todayFocusMinutes, 30);
    expect(status?.weeklyFocusMinutes, [130, 0, 0, 0, 0, 0, 30]);
    expect(status?.weeklyGardenData, [4, 0, 0, 0, 0, 0, 1]);

    final app = tester.widget(find.byType(EasyLocalization));
    // 저장된 시각을 [ago]만큼 앞당겨 다시 열면, 그만큼 지난 뒤에 앱이 깨어난 것과 같다.
    Future<void> reopenAfter(Duration ago, {Duration? rest}) async {
      await tester.pumpWidget(const SizedBox());
      await settle();
      final box = Hive.box<dynamic>('settings_$uid');
      final saved =
          Map<dynamic, dynamic>.from(box.get('active_timer_session_v1') as Map);
      final timer = Map<dynamic, dynamic>.from(saved['timer'] as Map);
      if (rest != null) {
        // 무작위 휴식도 분 단위로 딱 떨어지지 않는 경우를 매번 재현한다.
        timer['breakTotal'] = rest.inMilliseconds;
        timer['breakRemaining'] = rest.inMilliseconds;
        timer['breakElapsed'] = 0;
        timer['deadline'] = DateTime.parse(timer['savedAt'] as String)
            .add(rest)
            .toIso8601String();
      }
      for (final key in ['savedAt', 'deadline']) {
        timer[key] = DateTime.parse(timer[key] as String)
            .subtract(ago)
            .toIso8601String();
      }
      await box.put('active_timer_session_v1', {...saved, 'timer': timer});
      startedAt = null;
      await tester.pumpWidget(app);
      await settle();
    }

    // 모임 카드는 시작한 때부터 지난 시간을 빼서 남은 시간을 보여 준다.
    int sinceStart() => DateTime.now().difference(startedAt!).inSeconds;

    void expectSameDeadline() {
      final timer = tester.widget<TimerDial>(find.byType(TimerDial)).viewModel;
      final memberEnd = startedAt!.add(
        Duration(minutes: status!.targetDurationMinutes),
      );
      expect(memberEnd.difference(timer.phaseDeadline!), Duration.zero);
    }

    // 이전 앱은 모르는 상태에도 시작 시각과 길이가 있으면 시계를 돌린다.
    void expectPaused() {
      expect(shared, 'paused');
      expect(status?.isFocusing, isFalse);
      expect(status?.statusMessage, '일시정지');
      expect(status?.focusSubject, '');
      expect(status?.targetDurationMinutes, 0);
      expect(status?.currentSessionStartTime, isNull);
    }

    // 집중 10분째에 다시 연다.
    await reopenAfter(const Duration(minutes: 10));
    expect(shared, 'focusing');
    expect(sinceStart(), greaterThanOrEqualTo(590));

    await tap('일시정지');
    expectPaused();
    await tap('집중 재개 ▶️');
    expect(shared, 'focusing');
    expect(status?.statusMessage, '집중 중');
    expect(sinceStart(), greaterThanOrEqualTo(590));

    await tap('중단');
    await tap('휴식하기');
    expect(shared, 'breaking');
    await tap('일시정지');
    expectPaused();
    await tap('휴식 재개');
    expect(shared, 'breaking');
    expect(status?.statusMessage, '쉬는 중');

    // 휴식 3분째에 다시 연다.
    await reopenAfter(const Duration(minutes: 3));
    expect(shared, 'breaking');
    expect(sinceStart(), greaterThanOrEqualTo(170));

    // 5분 37초 휴식에서 17초 남았는데 모임에 이미 초과로 보이면 안 된다.
    await reopenAfter(
      const Duration(minutes: 5, seconds: 20),
      rest: const Duration(minutes: 5, seconds: 37),
    );
    expect(shared, 'breaking');
    expectSameDeadline();
    await tap('일시정지');
    expectPaused();
    await tap('휴식 재개');
    expectSameDeadline();

    // 다시 시작한 집중은 남은 시간부터 이어진다.
    await tap('중단');
    await tap('집중 다시 시작');
    expect(shared, 'focusing');
    expect(sinceStart(), greaterThanOrEqualTo(590));
    expectSameDeadline();

    // 잠근 동안 휴식까지 끝나면 다음 집중은 새 구간을 멈춘 채 기다린다. 모임에도
    // 멈춘 것으로 보이고, 이어 하면 전체 길이부터 센다.
    await tap('중단');
    await tap('휴식하기');
    expect(shared, 'breaking');
    await reopenAfter(const Duration(minutes: 11));
    expectPaused();
    await tap('집중 재개 ▶️');
    expect(shared, 'focusing');
    expect(sinceStart(), lessThan(60));

    // 끝내려고 멈춘 것은 모임에 일시정지로 보내지 않는다.
    await tap('중단');
    await tap('타이머 종료');
    expect(states.sublist(states.length - 3), ['paused', 'focusing', 'idle']);

    // 화면을 내리고, 화면이 걸어 둔 타이머가 끝나게 둔다.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
