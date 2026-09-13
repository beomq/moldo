import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_choice.dart';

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
    phase: 'focusing',
    savedAt: DateTime.utc(2026, 9, 3, 12),
    phaseDeadline: DateTime.utc(2026, 9, 3, 12, 25),
    elapsedFocusBeforePhase: const Duration(minutes: 10),
    phaseElapsedFocus: const Duration(minutes: 5),
    elapsedBreakBeforePhase: const Duration(minutes: 3),
    phaseElapsedBreak: const Duration(minutes: 2),
    phaseRemaining: const Duration(minutes: 20),
    primaryGoal: primary,
    targetGroups: const [groupGoal],
    timeline: const [
      Duration(minutes: 10),
      Duration(minutes: 3),
      Duration(minutes: 4),
    ],
    config: SessionConfig(
      subjectId: '공부',
      focusSeconds: 1500,
      breakMin: 5,
      breakMax: 9,
      preset: 'study',
    ),
    currentBreakDuration: const Duration(minutes: 7),
  );

  test('스냅샷 왕복이 세션 선택과 시간 상태를 보존한다', () {
    final restored = ActiveSessionSnapshot.fromMap(snapshot.toMap());

    expect(restored.userId, snapshot.userId);
    expect(restored.settlementId, snapshot.settlementId);
    expect(restored.rewardDay, snapshot.rewardDay);
    expect(restored.phase, snapshot.phase);
    expect(restored.phaseDeadline, snapshot.phaseDeadline);
    expect(restored.elapsedFocusBeforePhase, snapshot.elapsedFocusBeforePhase);
    expect(restored.elapsedBreakBeforePhase, const Duration(minutes: 3));
    expect(restored.phaseElapsedBreak, const Duration(minutes: 2));
    expect(restored.timeline, snapshot.timeline);
    expect(restored.config?.focusSeconds, 1500);
    expect(restored.config?.breakMax, 9);
    expect(restored.currentBreakDuration, const Duration(minutes: 7));
    expect(restored.primaryGoal.id, 'direct');
    expect(restored.primaryGoal.targetSeconds, 1800);
    expect(restored.targetGroups.single.groupId, 'g1');
    expect(
      restored.plan.resultGoals.map((goal) => goal.id),
      ['direct', 'group:g1'],
    );
  });

  test('버전 1·2 스냅샷은 집계 시간을 호환 타임라인으로 마이그레이션한다', () {
    final v1 = snapshot.toMap()
      ..['version'] = 1
      ..remove('elapsedBreakBeforePhase')
      ..remove('phaseElapsedBreak')
      ..remove('timeline')
      ..remove('config')
      ..remove('currentBreakDuration');
    final v2 = snapshot.toMap()
      ..['version'] = 2
      ..remove('timeline')
      ..remove('config')
      ..remove('currentBreakDuration');

    final restoredV1 = ActiveSessionSnapshot.fromMap(v1);
    final restoredV2 = ActiveSessionSnapshot.fromMap(v2);

    expect(restoredV1.timeline,
        const [Duration(minutes: 10), Duration.zero]);
    expect(restoredV1.phaseElapsedBreak, Duration.zero);
    expect(restoredV1.config, isNull);
    expect(restoredV2.timeline,
        const [Duration(minutes: 10), Duration(minutes: 3)]);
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
