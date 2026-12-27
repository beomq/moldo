import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/timer_snapshot.dart';

void main() {
  const primary = SessionGoal(
    id: 'direct',
    type: SessionGoalType.direct,
    title: '이번만 직접',
    targetSeconds: 1800,
  );
  const groupGoal = SessionGoal(
    id: 'group:g1',
    type: SessionGoalType.group,
    title: '집중 모임',
    targetSeconds: 3600,
    groupId: 'g1',
  );
  final snapshot = ActiveSessionSnapshot(
    userId: 'user-1',
    settlementId: 'session-1',
    rewardDay: '2026-09-03',
    timer: TimerSnapshot(
      phase: TimerPhase.focusing,
      savedAt: DateTime.utc(2026, 9, 3, 12),
      deadline: DateTime.utc(2026, 9, 3, 12, 20),
      timeline: const [Duration(minutes: 10), Duration(minutes: 3)],
      focusInterval: const Duration(minutes: 25),
      focusElapsed: const Duration(minutes: 5),
      focusRemaining: const Duration(minutes: 20),
      breakMin: const Duration(minutes: 5),
      breakMax: const Duration(minutes: 9),
      plannedBreak: const Duration(minutes: 7, seconds: 31),
      breakTotal: const Duration(minutes: 3),
      breakElapsed: Duration.zero,
      breakRemaining: Duration.zero,
    ),
    primaryGoal: primary,
    targetGroups: const [groupGoal],
    dailyGoalSeconds: 5400,
  );

  test('스냅샷 왕복이 세션 선택과 시간 상태를 보존한다', () {
    final restored = ActiveSessionSnapshot.fromMap(snapshot.toMap());

    expect(restored.userId, snapshot.userId);
    expect(restored.settlementId, snapshot.settlementId);
    expect(restored.rewardDay, snapshot.rewardDay);
    expect(restored.timer.toMap(), snapshot.timer.toMap());
    expect(restored.timer.deadline, snapshot.timer.deadline);
    expect(restored.primaryGoal.id, 'direct');
    expect(restored.primaryGoal.targetSeconds, 1800);
    expect(restored.targetGroups.single.groupId, 'g1');
    expect(restored.dailyGoalSeconds, 5400);
    expect(
      restored.plan.resultGoals.map((goal) => goal.id),
      ['direct', 'group:g1'],
    );
  });

  test('하루 목표를 저장하기 전의 스냅샷도 이어 간다', () {
    final map = snapshot.toMap()..remove('dailyGoalSeconds');

    expect(ActiveSessionSnapshot.fromMap(map).dailyGoalSeconds, isNull);
  });

  test('지원하지 않는 버전은 거부한다', () {
    final map = snapshot.toMap()..['version'] = 999;

    expect(
      () => ActiveSessionSnapshot.fromMap(map),
      throwsFormatException,
    );
  });

  group('ActiveSessionStore', () {
    late Directory tempDirectory;
    late Box<dynamic> box;

    setUp(() async {
      tempDirectory =
          await Directory.systemTemp.createTemp('moldo_session_test_');
      Hive.init(tempDirectory.path);
      box = await Hive.openBox<dynamic>('settings');
    });

    tearDown(() async {
      await box.close();
      await tempDirectory.delete(recursive: true);
    });

    test('사용자와 정산 ID가 일치할 때만 읽고 제거한다', () async {
      await activeSessionStore.save(box, snapshot);

      expect(
        (await activeSessionStore.read(box, userId: 'user-1'))?.settlementId,
        'session-1',
      );
      expect(
        await activeSessionStore.read(box, userId: 'other-user'),
        isNull,
      );
      await activeSessionStore.clear(
        box,
        settlementId: 'other-session',
      );
      expect(await activeSessionStore.read(box, userId: 'user-1'), isNotNull);

      await activeSessionStore.clear(box, settlementId: 'session-1');
      expect(await activeSessionStore.read(box, userId: 'user-1'), isNull);
    });
  });
}
