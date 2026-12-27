import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/session_choice.dart';

class SessionRecommendation {
  const SessionRecommendation({
    required this.goalId,
    required this.focusSeconds,
  });

  final String? goalId;
  final int focusSeconds;
}

SessionRecommendation recommendSession({
  required List<SessionGoal> goals,
  required String? savedGoalId,
  required Map<String, int> focusedSecondsByGoal,
  required Set<String> scheduledGroupIds,
  required List<int> recentSessionSeconds,
}) {
  // 젬이 없는 짧은 모임은 직접 고를 때만 따라간다.
  final nonDirectGoals = goals
      .where((goal) =>
          goal.type != SessionGoalType.direct &&
          goal.targetSeconds >= RewardEngine.minimumTargetSeconds)
      .toList(growable: false);
  final incompleteGoals = nonDirectGoals
      .where(
        (goal) => (focusedSecondsByGoal[goal.id] ?? 0) < goal.targetSeconds,
      )
      .toList(growable: false);
  final candidates = incompleteGoals;
  if (candidates.isEmpty) {
    return SessionRecommendation(
      goalId: null,
      focusSeconds: _recommendedFocusSeconds(recentSessionSeconds),
    );
  }

  SessionGoal? firstWhere(bool Function(SessionGoal goal) predicate) {
    return candidates.where(predicate).firstOrNull;
  }

  final recommendedGoal = firstWhere(
        (goal) =>
            goal.type == SessionGoalType.group &&
            goal.groupId != null &&
            scheduledGroupIds.contains(goal.groupId),
      ) ??
      firstWhere((goal) => goal.type == SessionGoalType.weeklyPlan) ??
      firstWhere((goal) => goal.id == savedGoalId) ??
      firstWhere((goal) => goal.type == SessionGoalType.defaultGoal) ??
      candidates.first;

  return SessionRecommendation(
    goalId: recommendedGoal.id,
    focusSeconds: _recommendedFocusSeconds(recentSessionSeconds),
  );
}

int _recommendedFocusSeconds(List<int> recentSessionSeconds) {
  if (recentSessionSeconds.isEmpty) return 25 * 60;
  final sorted = [...recentSessionSeconds]..sort();
  final median = sorted.length.isOdd
      ? sorted[sorted.length ~/ 2]
      : (sorted[sorted.length ~/ 2 - 1] + sorted[sorted.length ~/ 2]) ~/ 2;
  const options = [25 * 60, 30 * 60, 45 * 60, 50 * 60];
  return options.reduce((best, value) {
    final bestDistance = (best - median).abs();
    final valueDistance = (value - median).abs();
    return valueDistance < bestDistance ||
            (valueDistance == bestDistance && value > best)
        ? value
        : best;
  });
}
