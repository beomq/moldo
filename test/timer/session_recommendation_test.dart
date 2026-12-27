import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/session_recommendation.dart';

void main() {
  const defaultGoal = SessionGoal(
    id: 'default',
    type: SessionGoalType.defaultGoal,
    title: '기본 목표',
    targetSeconds: 7200,
  );
  const weeklyGoal = SessionGoal(
    id: 'weekly',
    type: SessionGoalType.weeklyPlan,
    title: '영어 공부',
    targetSeconds: 3600,
  );
  const groupGoal = SessionGoal(
    id: 'group:g1',
    type: SessionGoalType.group,
    title: '아침 몰두',
    targetSeconds: 3600,
    groupId: 'g1',
  );

  test('오늘 일정이 있는 미완료 모임 목표를 가장 먼저 추천한다', () {
    final recommendation = recommendSession(
      goals: const [defaultGoal, weeklyGoal, groupGoal],
      savedGoalId: 'default',
      focusedSecondsByGoal: const {'group:g1': 1200},
      scheduledGroupIds: const {'g1'},
      recentSessionSeconds: const [1500, 1800, 2700],
    );

    expect(recommendation.goalId, 'group:g1');
    expect(recommendation.focusSeconds, 30 * 60);
  });

  test('모임 일정이 없으면 오늘 루틴 목표를 추천한다', () {
    final recommendation = recommendSession(
      goals: const [defaultGoal, weeklyGoal, groupGoal],
      savedGoalId: 'group:g1',
      focusedSecondsByGoal: const {},
      scheduledGroupIds: const {},
      recentSessionSeconds: const [2700, 3000],
    );

    expect(recommendation.goalId, 'weekly');
    expect(recommendation.focusSeconds, 50 * 60);
  });

  test('완료한 목표와 직접 입력 목표는 추천 후보에서 제외한다', () {
    const directGoal = SessionGoal(
      id: 'direct',
      type: SessionGoalType.direct,
      title: '이번만 직접',
      targetSeconds: 1800,
    );
    final recommendation = recommendSession(
      goals: const [defaultGoal, weeklyGoal, groupGoal, directGoal],
      savedGoalId: 'group:g1',
      focusedSecondsByGoal: const {
        'weekly': 3600,
        'group:g1': 3600,
      },
      scheduledGroupIds: const {'g1'},
      recentSessionSeconds: const [],
    );

    expect(recommendation.goalId, 'default');
    expect(recommendation.focusSeconds, 25 * 60);
  });

  test('15분보다 짧은 모임은 모이는 날에도 추천하지 않는다', () {
    for (final seconds in const [0, 600, 899]) {
      final shortGroup = groupGoal.copyWith(targetSeconds: seconds);
      SessionRecommendation recommend(List<SessionGoal> goals) =>
          recommendSession(
            goals: goals,
            savedGoalId: shortGroup.id,
            focusedSecondsByGoal: const {},
            scheduledGroupIds: const {'g1'},
            recentSessionSeconds: const [],
          );

      expect(recommend([defaultGoal, shortGroup]).goalId, 'default');
      expect(recommend([shortGroup]).goalId, isNull);
    }
  });

  test('모든 저장 목표를 완료했으면 목표를 추천하지 않는다', () {
    final recommendation = recommendSession(
      goals: const [defaultGoal, weeklyGoal, groupGoal],
      savedGoalId: 'default',
      focusedSecondsByGoal: const {
        'default': 7200,
        'weekly': 3600,
        'group:g1': 3600,
      },
      scheduledGroupIds: const {'g1'},
      recentSessionSeconds: const [],
    );

    expect(recommendation.goalId, isNull);
  });
}
