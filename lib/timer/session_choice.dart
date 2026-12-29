enum SessionGoalType {
  defaultGoal,
  weeklyPlan,
  group,
  direct,
}

class SessionGoal {
  const SessionGoal({
    required this.id,
    required this.type,
    required this.title,
    required this.targetSeconds,
    this.groupId,
  });

  final String id;
  final SessionGoalType type;
  final String title;
  final int targetSeconds;
  final String? groupId;

  Duration get target => Duration(seconds: targetSeconds);

  SessionGoal copyWith({int? targetSeconds}) {
    return SessionGoal(
      id: id,
      type: type,
      title: title,
      targetSeconds: targetSeconds ?? this.targetSeconds,
      groupId: groupId,
    );
  }
}

class SessionStartChoice {
  const SessionStartChoice({
    required this.selectedGoalId,
    required this.targetGroupIds,
    this.isOneTimeDirect = false,
  });

  final String selectedGoalId;
  final Set<String> targetGroupIds;
  final bool isOneTimeDirect;

  bool get shouldPersist => !isOneTimeDirect;

  Map<String, dynamic> toMap() => {
        'selectedGoalId': selectedGoalId,
        'targetGroupIds': targetGroupIds.toList(growable: false),
      };

  factory SessionStartChoice.fromMap(Map<dynamic, dynamic> map) {
    return SessionStartChoice(
      selectedGoalId: map['selectedGoalId'] as String,
      targetGroupIds:
          Set<String>.from(map['targetGroupIds'] as Iterable? ?? const []),
    );
  }

  SessionStartChoice copyWith({
    String? selectedGoalId,
    Set<String>? targetGroupIds,
    bool? isOneTimeDirect,
  }) {
    return SessionStartChoice(
      selectedGoalId: selectedGoalId ?? this.selectedGoalId,
      targetGroupIds: targetGroupIds ?? this.targetGroupIds,
      isOneTimeDirect: isOneTimeDirect ?? this.isOneTimeDirect,
    );
  }
}

class SessionStartPlan {
  const SessionStartPlan({
    required this.primaryGoal,
    required this.targetGroups,
  });

  final SessionGoal primaryGoal;
  final List<SessionGoal> targetGroups;

  Set<String> get targetGroupIds =>
      targetGroups.map((goal) => goal.groupId).whereType<String>().toSet();

  List<SessionGoal> get resultGoals {
    final goalsById = <String, SessionGoal>{primaryGoal.id: primaryGoal};
    for (final goal in targetGroups) {
      goalsById[goal.id] = goal;
    }
    return goalsById.values.toList(growable: false);
  }
}

class SessionStartResolver {
  const SessionStartResolver._();

  static SessionStartChoice resolve({
    required List<SessionGoal> goals,
    SessionStartChoice? savedChoice,
  }) {
    if (goals.isEmpty) {
      throw ArgumentError.value(goals, 'goals', '목표가 하나 이상 필요합니다.');
    }

    final groupIds =
        goals.map((goal) => goal.groupId).whereType<String>().toSet();
    final savedGoal = goals
        .where((goal) => goal.id == savedChoice?.selectedGoalId)
        .firstOrNull;
    final hasValidSavedGoal = savedGoal != null &&
        (savedGoal.type != SessionGoalType.direct ||
            savedChoice!.isOneTimeDirect);
    final weeklyFallback = goals
        .where((goal) => goal.type == SessionGoalType.weeklyPlan)
        .firstOrNull;
    final defaultFallback = goals
        .where((goal) => goal.type == SessionGoalType.defaultGoal)
        .firstOrNull;
    final selectedGoalId = hasValidSavedGoal
        ? savedGoal.id
        : (weeklyFallback ?? defaultFallback ?? goals.first).id;
    final selectedGoal = goals.firstWhere((goal) => goal.id == selectedGoalId);

    final targetGroupIds =
        savedChoice?.targetGroupIds.intersection(groupIds) ?? <String>{};
    if (selectedGoal.groupId case final groupId?) {
      targetGroupIds.add(groupId);
    }

    return SessionStartChoice(
      selectedGoalId: selectedGoalId,
      targetGroupIds: targetGroupIds,
      isOneTimeDirect: selectedGoal.type == SessionGoalType.direct &&
          (savedChoice?.isOneTimeDirect ?? false),
    );
  }

  static SessionStartPlan buildPlan({
    required List<SessionGoal> goals,
    required SessionStartChoice choice,
  }) {
    final validChoice = resolve(goals: goals, savedChoice: choice);
    final primaryGoal =
        goals.firstWhere((goal) => goal.id == validChoice.selectedGoalId);
    final targetGroups = goals
        .where((goal) =>
            goal.groupId != null &&
            validChoice.targetGroupIds.contains(goal.groupId))
        .toList(growable: false);
    return SessionStartPlan(
      primaryGoal: primaryGoal,
      targetGroups: targetGroups,
    );
  }
}

SessionStartChoice? rememberedChoiceAfterSession({
  required SessionStartChoice? previous,
  required SessionStartChoice current,
}) {
  return current.shouldPersist ? current : previous;
}

class SessionGoalOutcome {
  const SessionGoalOutcome({
    required this.goal,
    required this.progress,
    required this.progressPercent,
    required this.remaining,
    required this.overtime,
  });

  final SessionGoal goal;
  final double progress;
  final int progressPercent;
  final Duration remaining;
  final Duration overtime;

  bool get isAchieved => remaining == Duration.zero;
}

List<SessionGoalOutcome> calculateSessionOutcomes({
  required Duration focused,
  required List<SessionGoal> goals,
}) {
  return goals.map((goal) {
    final target = goal.target;
    final ratio =
        target == Duration.zero ? 0.0 : focused.inSeconds / target.inSeconds;
    final remaining = focused < target ? target - focused : Duration.zero;
    final overtime = focused > target ? focused - target : Duration.zero;

    return SessionGoalOutcome(
      goal: goal,
      progress: ratio.clamp(0, 1),
      progressPercent: (ratio * 100).round(),
      remaining: remaining,
      overtime: overtime,
    );
  }).toList(growable: false);
}

Duration focusedDurationForGoal({
  required SessionGoal goal,
  required Duration todayFocused,
  required Duration sessionFocused,
  required Map<String, int> groupFocusSeconds,
}) {
  switch (goal.type) {
    case SessionGoalType.group:
      // 모임의 기록을 모르면 하루 전체가 아니라 이번 세션만 센다.
      final seconds = groupFocusSeconds[goal.groupId];
      return seconds == null ? sessionFocused : Duration(seconds: seconds);
    case SessionGoalType.direct:
      return sessionFocused;
    case SessionGoalType.defaultGoal:
    case SessionGoalType.weeklyPlan:
      return todayFocused;
  }
}

int accumulatedFocusSecondsForGoal({
  required bool isOneTime,
  required int todaySavedSeconds,
  required int currentSessionSeconds,
}) {
  return isOneTime
      ? currentSessionSeconds
      : todaySavedSeconds + currentSessionSeconds;
}

bool hasReachedGoal({
  required Duration focused,
  required int targetSeconds,
}) {
  return focused.inSeconds >= targetSeconds;
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
