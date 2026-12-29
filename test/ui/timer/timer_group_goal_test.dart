import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/ui/timer/widget/timer_dial.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  late String uid;
  late SocialService service;
  Box<dynamic> settings() => Hive.box<dynamic>('settings_$uid');
  String day(int daysAgo) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - daysAgo)
        .toIso8601String()
        .substring(0, 10);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label).first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settle(tester);
  }

  /// 게이지는 집중을 시작한 뒤 정산할 때까지만 있다.
  TimerPhase phase(WidgetTester tester) =>
      tester
          .widgetList<TimerDial>(find.byType(TimerDial))
          .firstOrNull
          ?.viewModel
          .currentPhase ??
      TimerPhase.idle;

  Future<void> closeTimer(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  /// 혼자 50분 집중한 [aloneOn]을 남기고 1시간 모임으로 집중을 시작한다.
  Future<void> startWithGroup(
    WidgetTester tester, {
    required int interval,
    int aloneOn = 0,
    Map<String, int> focusedToday = const {},
  }) async {
    await settings().clear();
    await UserSession.studies.clear();
    await settings().putAll({
      'notification_permission_prompted': true,
      'group_focus_seconds_${day(0)}': focusedToday,
    });
    await UserSession.studies.add(StudyData(
      date: day(aloneOn),
      totalStudyTime: const Duration(minutes: 50).toString(),
      targetedStudyTime: const Duration(hours: 2).toString(),
      totalBreakTime: Duration.zero.toString(),
      studyAndBreakTime: const [],
    ));
    await service.createGroup(MoldoGroup.fromMap({
      'groupId': 'study',
      'groupName': '공부 모임',
      'category': '공부',
      'members': [uid],
      'createdAt': DateTime.now().toIso8601String(),
      'targetStudySeconds': 3600,
    }));
    await showTimer(tester);
    await settle(tester);
    await tap(tester, '목표 선택');
    await tap(tester, '집중 리듬');
    await tester.tap(find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.text('$interval분'),
    ));
    await settle(tester);
    await tap(tester, '공부 모임');
    await tap(tester, '집중 시작');
    expect(phase(tester), TimerPhase.focusing);
  }

  /// 저장된 시각을 [minutes]만큼 앞당겨 다시 열면, 앱이 꺼진 채 그만큼 지난 것과 같다.
  Future<void> reopenAfter(
    WidgetTester tester,
    int minutes, {
    Map<String, Object?> change = const {},
  }) async {
    await closeTimer(tester);
    final saved = Map<dynamic, dynamic>.from(
        settings().get('active_timer_session_v1') as Map);
    final timer = Map<dynamic, dynamic>.from(saved['timer'] as Map);
    for (final key in ['savedAt', 'deadline']) {
      timer[key] = DateTime.parse(timer[key] as String)
          .subtract(Duration(minutes: minutes))
          .toIso8601String();
    }
    await settings().put(
      'active_timer_session_v1',
      {...saved, ...change, 'timer': timer},
    );
    await showTimer(tester);
    await settle(tester);
  }

  Future<void> focusAgain(WidgetTester tester) async {
    await tap(tester, '중단');
    await tap(tester, '집중 다시 시작');
    expect(phase(tester), TimerPhase.focusing);
  }

  /// 목표를 채운 집중은 스스로 정산하고 결과 창을 연다. 결과와 출석을 본다.
  Future<void> finish(WidgetTester tester, {required String percent}) async {
    expect(phase(tester), TimerPhase.idle);
    expect(find.text(percent), findsOneWidget);
    final group = (await service.getMyGroupsStream(uid).first)
        .singleWhere((group) => group.groupId == 'study');
    expect(group.checkedInMembers, [uid]);
    await tap(tester, '확인');
    await closeTimer(tester);
    await service.deleteGroup('study');
  }

  Future<void> fiftyMinutesAlone(
    WidgetTester tester, {
    required int interval,
    required int rounds,
    required String percent,
  }) async {
    await startWithGroup(tester, interval: interval);
    for (var round = 1; round < rounds; round++) {
      await reopenAfter(tester, interval);
      expect(phase(tester), TimerPhase.breaking);
      await focusAgain(tester);
    }
    await reopenAfter(tester, interval);
    await finish(tester, percent: percent);
  }

  Future<void> secondSessionOfTheDay(WidgetTester tester) async {
    await startWithGroup(tester, interval: 30);
    await reopenAfter(tester, 30);
    expect(phase(tester), TimerPhase.breaking);
    await tap(tester, '중단');
    await tap(tester, '타이머 종료');
    expect(find.text('50%'), findsOneWidget);
    await tap(tester, '확인');

    await tap(tester, '목표 선택');
    await tap(tester, '집중 리듬');
    await tester.tap(find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.text('30분'),
    ));
    await settle(tester);
    await tap(tester, '공부 모임');
    await tap(tester, '집중 시작');
    await reopenAfter(tester, 30);
    await finish(tester, percent: '100%');
  }

  /// 모임 시간까지 더하고 꺼지면, 다시 열 때 이어 가지 않고 정산을 마친다.
  Future<void> stoppedWhileSettling(WidgetTester tester) async {
    await startWithGroup(tester, interval: 30);
    await reopenAfter(tester, 30);
    expect(phase(tester), TimerPhase.breaking);
    final saved = settings().get('active_timer_session_v1') as Map;
    await settings().putAll({
      'group_focus_seconds_${day(0)}': {'study': 1800},
      'group_focus_settlements_v1': [saved['settlementId']],
    });
    await reopenAfter(tester, 0);
    expect(phase(tester), TimerPhase.idle);
    expect(find.text('50%'), findsOneWidget);
    expect(settings().get('group_focus_seconds_${day(0)}'), {'study': 1800});
    await tap(tester, '확인');
    await closeTimer(tester);
    await service.deleteGroup('study');
  }

  Future<void> stoppedBeforeGroupSave(WidgetTester tester) async {
    await startWithGroup(tester, interval: 30, aloneOn: 1);
    await reopenAfter(tester, 12);
    await tap(tester, '일시정지');
    await closeTimer(tester);
    await showTimer(tester);
    await settle(tester);
    expect(phase(tester), TimerPhase.pausedFocus);

    await tap(tester, '중단');
    // 종료 직전의 자료에 모임 시간이 쓰이기 전까지의 저장만 반영한다.
    final before = settings().toMap();
    final studies = UserSession.studies.values.toList();
    final writes = settings().watch().listen((event) {
      if (event.key == ActiveSessionStore.key &&
          !event.deleted &&
          !settings().containsKey('group_focus_settlements_v1')) {
        before[event.key] = event.value;
      }
    });
    await tap(tester, '타이머 종료');
    unawaited(writes.cancel());
    await closeTimer(tester);
    await settings().clear();
    await settings().putAll(before);
    await UserSession.studies.clear();
    await UserSession.studies.addAll(studies);
    final saved =
        ActiveSessionSnapshot.fromMap(before[ActiveSessionStore.key] as Map);
    final timer = saved.timer;
    final decision = decideSessionRecovery(
      timer,
      now: timer.savedAt.subtract(const Duration(minutes: 10)),
    );
    expect(decision.creditedFocus, timer.focusElapsed);
    final recoveredTimes = <DateTime>[];
    final recovery = settings().watch(key: ActiveSessionStore.key).listen((e) {
      if (!e.deleted) {
        recoveredTimes
            .add(ActiveSessionSnapshot.fromMap(e.value as Map).timer.savedAt);
      }
    });
    await showTimer(tester);
    await settle(tester);
    unawaited(recovery.cancel());
    expect(phase(tester), TimerPhase.idle);
    expect(recoveredTimes.toSet(), {timer.savedAt});
    expect(decision.action, RecoveryAction.recordAndClose);
    expect(settings().get('group_focus_seconds_${saved.rewardDay}'),
        {'study': timer.focusElapsed.inSeconds});
    expect(settings().get('group_focus_settlements_v1'), [saved.settlementId]);
    expect(settings().containsKey(ActiveSessionStore.key), isFalse);
    await closeTimer(tester);
    await showTimer(tester);
    await settle(tester);
    expect(UserSession.studies.length, 2);
    expect(UserSession.studies.values.last.totalStudyTime,
        timer.focusElapsed.toString());
    await closeTimer(tester);
    await service.deleteGroup('study');
  }

  /// 모임 시간을 더하는 순간 꺼지고 시계가 뒤로 가도, 끝난 시간 그대로 정산한다.
  Future<void> clockMovedWhileSettling(WidgetTester tester) async {
    await startWithGroup(tester, interval: 30);
    await reopenAfter(tester, 30);
    await focusAgain(tester);
    Object? saved;
    final settling = settings()
        .watch(key: 'group_focus_settlements_v1')
        .listen((_) => saved = settings().get('active_timer_session_v1'));
    await reopenAfter(tester, 30);
    // 취소를 기다리면 그 뒤가 가짜 시간 밖에서 이어져 테스트가 끝나지 않는다.
    unawaited(settling.cancel());
    final timer = ActiveSessionSnapshot.fromMap(saved! as Map).timer;
    final reopened = decideSessionRecovery(
      timer,
      now: timer.savedAt.subtract(const Duration(hours: 1)),
    );
    expect(reopened.action, RecoveryAction.recordAndClose);
    expect(reopened.creditedFocus, const Duration(hours: 1));
    await finish(tester, percent: '100%');
  }

  /// 되살린 기록에 어느 모임인지 없으면 하루 전체가 아니라 이번 세션만 센다.
  Future<void> unknownGroup(WidgetTester tester) async {
    await startWithGroup(tester, interval: 30);
    final saved = settings().get('active_timer_session_v1') as Map;
    await reopenAfter(tester, 30, change: {
      'primaryGoal': {...saved['primaryGoal'] as Map, 'groupId': null},
    });
    expect(phase(tester), TimerPhase.breaking);
    await focusAgain(tester);
    await reopenAfter(tester, 30);
    await finish(tester, percent: '100%');
  }

  /// 자정을 넘기면 시작한 날에 그 모임에서 집중한 시간만 센다.
  Future<void> overMidnight(WidgetTester tester) async {
    await startWithGroup(
      tester,
      interval: 30,
      aloneOn: 1,
      focusedToday: {'study': 1800},
    );
    await reopenAfter(tester, 30, change: {'rewardDay': day(1)});
    expect(phase(tester), TimerPhase.breaking);
    await focusAgain(tester);
    await reopenAfter(tester, 30);
    await finish(tester, percent: '100%');
    expect(settings().get('group_focus_seconds_${day(1)}'), {'study': 3600});
    expect(settings().get('group_focus_seconds_${day(0)}'), {'study': 1800});
  }

  // 세션 저장소의 대기열이 전역이라, 가짜 시간을 나누지 않게 한 테스트에서 잇는다.
  testWidgets('모임 집중은 그 모임에서 집중한 시간이 목표에 닿을 때 끝나고 출석이 남는다', (tester) async {
    uid = await prepareTimer(tester);
    // 모의 모임 서비스는 만들 때 반복 타이머를 걸어서, 가짜 시간 밖에서 만든다.
    service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;
    await fiftyMinutesAlone(tester, interval: 25, rounds: 3, percent: '125%');
    await fiftyMinutesAlone(tester, interval: 30, rounds: 2, percent: '100%');
    await secondSessionOfTheDay(tester);
    await stoppedWhileSettling(tester);
    await clockMovedWhileSettling(tester);
    await unknownGroup(tester);
    await overMidnight(tester);
    await stoppedBeforeGroupSave(tester);
  });
}
