import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/session_choice.dart';

void main() {
  group('SessionStartResolver', () {
    const defaultGoal = SessionGoal(
      id: 'default',
      type: SessionGoalType.defaultGoal,
      title: '기본 목표',
      targetSeconds: 7200,
    );
    const studyGroup = SessionGoal(
      id: 'group-study',
      type: SessionGoalType.group,
      title: '알고리즘 스터디',
      targetSeconds: 3600,
      groupId: 'study',
    );
    const readingGroup = SessionGoal(
      id: 'group-reading',
      type: SessionGoalType.group,
      title: '독서 모임',
      targetSeconds: 5400,
      groupId: 'reading',
    );
    const weeklyGoal = SessionGoal(
      id: 'weekly',
      type: SessionGoalType.weeklyPlan,
      title: '이번 주 몰두 계획',
      targetSeconds: 2700,
    );
    const directGoal = SessionGoal(
      id: 'direct',
      type: SessionGoalType.direct,
      title: '이번만 직접',
      targetSeconds: 1800,
    );

    test('저장값이 없으면 기본 목표만 고르고 모임은 선택하지 않는다', () {
      final choice = SessionStartResolver.resolve(
        goals: const [defaultGoal, studyGroup, readingGroup],
      );

      expect(choice.selectedGoalId, 'default');
      expect(choice.targetGroupIds, isEmpty);
    });

    test('모임 목표를 고르면 해당 모임은 반드시 반영 대상에 포함한다', () {
      final choice = SessionStartResolver.resolve(
        goals: const [defaultGoal, studyGroup, readingGroup],
        savedChoice: const SessionStartChoice(
          selectedGoalId: 'group-study',
          targetGroupIds: {'reading'},
        ),
      );

      expect(choice.selectedGoalId, 'group-study');
      expect(choice.targetGroupIds, {'study', 'reading'});
    });

    test('탈퇴한 모임과 사라진 목표 저장값을 제거한다', () {
      final choice = SessionStartResolver.resolve(
        goals: const [defaultGoal, studyGroup],
        savedChoice: const SessionStartChoice(
          selectedGoalId: 'missing',
          targetGroupIds: {'study', 'missing'},
        ),
      );

      expect(choice.selectedGoalId, 'default');
      expect(choice.targetGroupIds, {'study'});
    });

    test('이번만 직접 목표는 저장 대상이 아니다', () {
      const choice = SessionStartChoice(
        selectedGoalId: 'direct',
        targetGroupIds: {'study'},
        isOneTimeDirect: true,
      );

      expect(choice.shouldPersist, isFalse);
    });

    test('직접 목표를 해석해도 일회성 상태를 유지한다', () {
      final choice = SessionStartResolver.resolve(
        goals: const [defaultGoal, directGoal],
        savedChoice: const SessionStartChoice(
          selectedGoalId: 'direct',
          targetGroupIds: {},
          isOneTimeDirect: true,
        ),
      );

      expect(choice.selectedGoalId, 'direct');
      expect(choice.isOneTimeDirect, isTrue);
      expect(choice.shouldPersist, isFalse);
    });

    test('직접 목표는 이전 빠른 시작 선택을 덮어쓰지 않는다', () {
      const previous = SessionStartChoice(
        selectedGoalId: 'default',
        targetGroupIds: {'study'},
      );
      const direct = SessionStartChoice(
        selectedGoalId: 'direct',
        targetGroupIds: {},
        isOneTimeDirect: true,
      );

      expect(
        rememberedChoiceAfterSession(previous: previous, current: direct),
        same(previous),
      );
    });

    test('저장 선택이 없으면 오늘의 주간 계획을 기본 목표보다 우선한다', () {
      final choice = SessionStartResolver.resolve(
        goals: const [defaultGoal, weeklyGoal, directGoal],
      );

      expect(choice.selectedGoalId, 'weekly');
    });

    test('과거에 잘못 저장된 직접 목표는 주간 계획으로 복구한다', () {
      final choice = SessionStartResolver.resolve(
        goals: const [defaultGoal, weeklyGoal, directGoal],
        savedChoice: const SessionStartChoice(
          selectedGoalId: 'direct',
          targetGroupIds: {},
        ),
      );

      expect(choice.selectedGoalId, 'weekly');
      expect(choice.shouldPersist, isTrue);
    });

    test('저장 맵에서 목표와 복수 모임 선택을 복원한다', () {
      const choice = SessionStartChoice(
        selectedGoalId: 'group-study',
        targetGroupIds: {'study', 'reading'},
      );

      final restored = SessionStartChoice.fromMap(choice.toMap());

      expect(restored.selectedGoalId, choice.selectedGoalId);
      expect(restored.targetGroupIds, choice.targetGroupIds);
      expect(restored.shouldPersist, isTrue);
    });

    test('주 목표 모임은 결과 목록에서 중복되지 않는다', () {
      final plan = SessionStartResolver.buildPlan(
        goals: const [defaultGoal, studyGroup, readingGroup],
        choice: const SessionStartChoice(
          selectedGoalId: 'group-study',
          targetGroupIds: {'study', 'reading'},
        ),
      );

      expect(plan.primaryGoal, studyGroup);
      expect(plan.resultGoals, [studyGroup, readingGroup]);
    });
  });

  group('SessionOutcome', () {
    test('오늘 누적 집중은 초 단위 경계에서 목표를 달성한다', () {
      expect(
        hasReachedGoal(
          focused: const Duration(minutes: 59, seconds: 59),
          targetSeconds: 3600,
        ),
        isFalse,
      );
      expect(
        hasReachedGoal(
          focused: const Duration(hours: 1),
          targetSeconds: 3600,
        ),
        isTrue,
      );
    });

    test('이번만 직접 목표는 이전 오늘 기록을 포함하지 않는다', () {
      const direct = SessionGoal(
        id: 'direct',
        type: SessionGoalType.direct,
        title: '이번만 직접',
        targetSeconds: 1800,
      );

      final focused = focusedDurationForGoal(
        goal: direct,
        todayFocused: const Duration(hours: 2),
        sessionFocused: const Duration(minutes: 10),
        groupFocusSeconds: const {},
      );

      expect(focused, const Duration(minutes: 10));
      expect(
        accumulatedFocusSecondsForGoal(
          isOneTime: true,
          todaySavedSeconds: const Duration(hours: 2).inSeconds,
          currentSessionSeconds: const Duration(minutes: 10).inSeconds,
        ),
        const Duration(minutes: 10).inSeconds,
      );
    });

    test('모임의 기록을 모르면 하루 전체가 아니라 이번 세션만 센다', () {
      const unknown = SessionGoal(
        id: 'group-study',
        type: SessionGoalType.group,
        title: '공부 모임',
        targetSeconds: 3600,
      );

      expect(
        focusedDurationForGoal(
          goal: unknown,
          todayFocused: const Duration(hours: 2),
          sessionFocused: const Duration(minutes: 10),
          groupFocusSeconds: const {'reading': 3000},
        ),
        const Duration(minutes: 10),
      );
    });

    test('같은 90분을 2시간과 1시간 목표에 각각 계산한다', () {
      final outcomes = calculateSessionOutcomes(
        focused: const Duration(minutes: 90),
        goals: const [
          SessionGoal(
            id: 'default',
            type: SessionGoalType.defaultGoal,
            title: '기본 목표',
            targetSeconds: 7200,
          ),
          SessionGoal(
            id: 'group',
            type: SessionGoalType.group,
            title: '공부 모임',
            targetSeconds: 3600,
            groupId: 'study',
          ),
        ],
      );

      expect(outcomes[0].progressPercent, 75);
      expect(outcomes[0].remaining, const Duration(minutes: 30));
      expect(outcomes[0].overtime, Duration.zero);
      expect(outcomes[1].progressPercent, 150);
      expect(outcomes[1].remaining, Duration.zero);
      expect(outcomes[1].overtime, const Duration(minutes: 30));
      expect(outcomes[1].isAchieved, isTrue);
    });

    test('게이지 진행률은 초과 집중에서도 100퍼센트로 제한한다', () {
      final outcome = calculateSessionOutcomes(
        focused: const Duration(hours: 3),
        goals: const [
          SessionGoal(
            id: 'group',
            type: SessionGoalType.group,
            title: '공부 모임',
            targetSeconds: 3600,
            groupId: 'study',
          ),
        ],
      ).single;

      expect(outcome.progress, 1);
      expect(outcome.progressPercent, 300);
    });
  });
}
