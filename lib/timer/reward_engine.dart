import 'dart:math';

class GoalRewardBand {
  const GoalRewardBand(this.id, this.fullGems);

  final String id;
  final int fullGems;
}

class GoalRewardInput {
  const GoalRewardInput({
    required this.identity,
    required this.targetSeconds,
    required this.focusedSeconds,
    this.attendanceGroupId,
    this.label = '',
  });

  final String identity;
  final int targetSeconds;
  final int focusedSeconds;
  final String? attendanceGroupId;
  final String label;
}

class RewardSettlementInput {
  const RewardSettlementInput({
    required this.rewardDay,
    required this.settlementId,
    required this.cumulativeUserFocusSeconds,
    required this.goals,
    required this.legacyLevel,
    required this.legacyExp,
  });

  final String rewardDay;
  final String settlementId;
  final int cumulativeUserFocusSeconds;
  final List<GoalRewardInput> goals;
  final int legacyLevel;
  final int legacyExp;
}

class LevelProgress {
  const LevelProgress({required this.level, required this.exp});

  final int level;
  final int exp;
}

class RewardSettlementResult {
  const RewardSettlementResult({
    required this.earnedExp,
    required this.earnedGems,
    required this.earnedFocusPoints,
    required this.totalExp,
    required this.totalFocusPoints,
    required this.newLevel,
    required this.newExp,
    this.newAttendanceGroupIds = const [],
    this.isReplay = false,
  });

  final int earnedExp;
  final int earnedGems;
  final int earnedFocusPoints;
  final int totalExp;
  final int totalFocusPoints;
  final int newLevel;
  final int newExp;
  final List<String> newAttendanceGroupIds;
  final bool isReplay;

  RewardSettlementResult asReplay() => RewardSettlementResult(
        earnedExp: earnedExp,
        earnedGems: earnedGems,
        earnedFocusPoints: earnedFocusPoints,
        totalExp: totalExp,
        totalFocusPoints: totalFocusPoints,
        newLevel: newLevel,
        newExp: newExp,
        newAttendanceGroupIds: newAttendanceGroupIds,
        isReplay: true,
      );

  Map<String, dynamic> toMap() => {
        'earnedExp': earnedExp,
        'earnedGems': earnedGems,
        'earnedFocusPoints': earnedFocusPoints,
        'totalExp': totalExp,
        'totalFocusPoints': totalFocusPoints,
        'newLevel': newLevel,
        'newExp': newExp,
        'newAttendanceGroupIds': newAttendanceGroupIds,
      };

  factory RewardSettlementResult.fromMap(Map<dynamic, dynamic> map) {
    return RewardSettlementResult(
      earnedExp: map['earnedExp'] as int? ?? 0,
      earnedGems: map['earnedGems'] as int? ?? 0,
      earnedFocusPoints: map['earnedFocusPoints'] as int? ?? 0,
      totalExp: map['totalExp'] as int? ?? 0,
      totalFocusPoints: map['totalFocusPoints'] as int? ?? 0,
      newLevel: map['newLevel'] as int? ?? 1,
      newExp: map['newExp'] as int? ?? 0,
      newAttendanceGroupIds:
          List<String>.from(map['newAttendanceGroupIds'] as Iterable? ?? []),
    );
  }
}

class RewardLedgerState {
  const RewardLedgerState({
    this.totalExp,
    this.totalFocusPoints = 0,
    this.dailyExpCredits = const {},
    this.dailyPointCredits = const {},
    this.gemEntitlements = const {},
    this.attendanceClaims = const {},
    this.settlements = const {},
  });

  final int? totalExp;
  final int totalFocusPoints;
  final Map<String, int> dailyExpCredits;
  final Map<String, int> dailyPointCredits;
  final Map<String, int> gemEntitlements;
  final Set<String> attendanceClaims;
  final Map<String, RewardSettlementResult> settlements;

  Map<String, dynamic> toMap() => {
        'version': 1,
        'totalExp': totalExp,
        'totalFocusPoints': totalFocusPoints,
        'dailyExpCredits': dailyExpCredits,
        'dailyPointCredits': dailyPointCredits,
        'gemEntitlements': gemEntitlements,
        'attendanceClaims': attendanceClaims.toList(growable: false),
        'settlements': settlements.map(
          (key, value) => MapEntry(key, value.toMap()),
        ),
      };

  factory RewardLedgerState.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const RewardLedgerState();
    final rawSettlements =
        Map<dynamic, dynamic>.from(map['settlements'] as Map? ?? {});
    return RewardLedgerState(
      totalExp: map['totalExp'] as int?,
      totalFocusPoints: map['totalFocusPoints'] as int? ?? 0,
      dailyExpCredits:
          _intMap(map['dailyExpCredits'] as Map<dynamic, dynamic>?),
      dailyPointCredits:
          _intMap(map['dailyPointCredits'] as Map<dynamic, dynamic>?),
      gemEntitlements:
          _intMap(map['gemEntitlements'] as Map<dynamic, dynamic>?),
      attendanceClaims:
          Set<String>.from(map['attendanceClaims'] as Iterable? ?? []),
      settlements: rawSettlements.map(
        (key, value) => MapEntry(
          key as String,
          RewardSettlementResult.fromMap(
            Map<dynamic, dynamic>.from(value as Map),
          ),
        ),
      ),
    );
  }

  static Map<String, int> _intMap(Map<dynamic, dynamic>? source) {
    if (source == null) return {};
    return source.map(
      (key, value) => MapEntry(key as String, value as int),
    );
  }
}

class RewardSettlementOutcome {
  const RewardSettlementOutcome({required this.result, required this.state});

  final RewardSettlementResult result;
  final RewardLedgerState state;
}

class RewardEngine {
  RewardEngine._();

  static const dailyExpCap = 120;

  /// 이보다 짧은 목표는 출석만 되고 젬은 없다.
  static const minimumTargetSeconds = 900;
  static const maxSettlementReceipts = 500;
  static const maxRewardDays = 400;

  static GoalRewardBand bandForTarget(int targetSeconds) {
    if (targetSeconds < minimumTargetSeconds) {
      throw ArgumentError.value(targetSeconds, 'targetSeconds');
    }
    if (targetSeconds < 1800) return const GoalRewardBand('m15_30', 20);
    if (targetSeconds < 3600) return const GoalRewardBand('m30_60', 50);
    if (targetSeconds < 10800) return const GoalRewardBand('h1_3', 100);
    if (targetSeconds < 21600) return const GoalRewardBand('h3_6', 150);
    return const GoalRewardBand('h6_plus', 200);
  }

  static int gemEntitlement({
    required int targetSeconds,
    required int focusedSeconds,
  }) {
    final full = bandForTarget(targetSeconds).fullGems;
    final focused = max(0, focusedSeconds);
    if (focused * 2 < targetSeconds) return 0;
    if (focused <= targetSeconds) {
      return full * (7 * focused - 2 * targetSeconds) ~/ (5 * targetSeconds);
    }
    if (focused * 2 <= targetSeconds * 3) {
      return full * (2 * focused + 3 * targetSeconds) ~/ (5 * targetSeconds);
    }
    return full * 6 ~/ 5;
  }

  static LevelProgress levelProgress(int totalExp) {
    if (totalExp >= 6000) return const LevelProgress(level: 5, exp: 0);
    if (totalExp >= 3000) {
      return LevelProgress(level: 4, exp: totalExp - 3000);
    }
    if (totalExp >= 1200) {
      return LevelProgress(level: 3, exp: totalExp - 1200);
    }
    if (totalExp >= 360) {
      return LevelProgress(level: 2, exp: totalExp - 360);
    }
    return LevelProgress(level: 1, exp: max(0, totalExp));
  }

  /// [levelProgress]의 반대. 서버에 저장된 레벨과 EXP를 누적 EXP로 되돌린다.
  static int totalExpFor(int level, int exp) {
    const floors = [0, 360, 1200, 3000, 6000];
    final step = level.clamp(1, floors.length);
    return floors[step - 1] + (step == floors.length ? 0 : max(0, exp));
  }

  /// 레벨마다 100씩 세던 예전 기록을 누적 EXP로 환산한다.
  static int bootstrapTotalExp(int level, int exp) {
    switch (level.clamp(1, 5)) {
      case 1:
        return exp.clamp(0, 100) * 360 ~/ 100;
      case 2:
        return 360 + exp.clamp(0, 250) * 840 ~/ 250;
      case 3:
        return 1200 + exp.clamp(0, 500) * 1800 ~/ 500;
      case 4:
        return 3000 + exp.clamp(0, 1000) * 3000 ~/ 1000;
      default:
        return 6000;
    }
  }

  static RewardSettlementOutcome settle({
    required RewardSettlementInput input,
    required RewardLedgerState state,
  }) {
    final previousResult = state.settlements[input.settlementId];
    if (previousResult != null) {
      return RewardSettlementOutcome(
        result: previousResult.asReplay(),
        state: state,
      );
    }

    final previousExpCredit = state.dailyExpCredits[input.rewardDay] ?? 0;
    final expEntitlement = min(
      dailyExpCap,
      max(0, input.cumulativeUserFocusSeconds) ~/ 60,
    );
    final earnedExp = max(0, expEntitlement - previousExpCredit);

    final previousPointCredit = state.dailyPointCredits[input.rewardDay] ?? 0;
    final pointEntitlement = max(0, input.cumulativeUserFocusSeconds) ~/ 60;
    final earnedPoints = max(0, pointEntitlement - previousPointCredit);

    final nextGemEntitlements = Map<String, int>.from(state.gemEntitlements);
    final calculatedEntitlements = <String, int>{};
    final nextAttendanceClaims = Set<String>.from(state.attendanceClaims);
    final newAttendanceGroups = <String>[];
    for (final goal in input.goals) {
      if (goal.targetSeconds >= minimumTargetSeconds) {
        final band = bandForTarget(goal.targetSeconds);
        final claimKey = '${input.rewardDay}|${goal.identity}|${band.id}';
        final entitlement = gemEntitlement(
          targetSeconds: goal.targetSeconds,
          focusedSeconds: goal.focusedSeconds,
        );
        calculatedEntitlements[claimKey] = max(
          calculatedEntitlements[claimKey] ?? 0,
          entitlement,
        );
      }
      final groupId = goal.attendanceGroupId;
      final attendanceKey = '${input.rewardDay}|attendance|$groupId';
      if (groupId != null &&
          goal.focusedSeconds >= goal.targetSeconds &&
          nextAttendanceClaims.add(attendanceKey)) {
        newAttendanceGroups.add(groupId);
      }
    }
    var earnedGems = 0;
    for (final entry in calculatedEntitlements.entries) {
      final previous = state.gemEntitlements[entry.key] ?? 0;
      earnedGems += max(0, entry.value - previous);
      nextGemEntitlements[entry.key] = max(previous, entry.value);
    }

    final previousTotalExp =
        state.totalExp ?? bootstrapTotalExp(input.legacyLevel, input.legacyExp);
    final totalExp = previousTotalExp + earnedExp;
    final totalPoints = state.totalFocusPoints + earnedPoints;
    final progress = levelProgress(totalExp);
    final result = RewardSettlementResult(
      earnedExp: earnedExp,
      earnedGems: earnedGems,
      earnedFocusPoints: earnedPoints,
      totalExp: totalExp,
      totalFocusPoints: totalPoints,
      newLevel: progress.level,
      newExp: progress.exp,
      newAttendanceGroupIds: newAttendanceGroups,
    );
    final nextSettlements =
        Map<String, RewardSettlementResult>.from(state.settlements)
          ..[input.settlementId] = result;
    while (nextSettlements.length > maxSettlementReceipts) {
      nextSettlements.remove(nextSettlements.keys.first);
    }
    return RewardSettlementOutcome(
      result: result,
      state: RewardLedgerState(
        totalExp: totalExp,
        totalFocusPoints: totalPoints,
        dailyExpCredits: _pruneDailyMap({
          ...state.dailyExpCredits,
          input.rewardDay: max(previousExpCredit, expEntitlement),
        }),
        dailyPointCredits: _pruneDailyMap({
          ...state.dailyPointCredits,
          input.rewardDay: max(previousPointCredit, pointEntitlement),
        }),
        gemEntitlements: _pruneCompositeMap(nextGemEntitlements),
        attendanceClaims: _pruneCompositeSet(nextAttendanceClaims),
        settlements: nextSettlements,
      ),
    );
  }

  static Map<String, int> _pruneDailyMap(Map<String, int> source) {
    final keys = source.keys.toList()..sort();
    final keep = keys.skip(max(0, keys.length - maxRewardDays)).toSet();
    return {
      for (final entry in source.entries)
        if (keep.contains(entry.key)) entry.key: entry.value,
    };
  }

  static Set<String> _recentRewardDays(Iterable<String> keys) {
    final days = keys.map((key) => key.split('|').first).toSet().toList()
      ..sort();
    return days.skip(max(0, days.length - maxRewardDays)).toSet();
  }

  static Map<String, int> _pruneCompositeMap(Map<String, int> source) {
    final keepDays = _recentRewardDays(source.keys);
    return {
      for (final entry in source.entries)
        if (keepDays.contains(entry.key.split('|').first))
          entry.key: entry.value,
    };
  }

  static Set<String> _pruneCompositeSet(Set<String> source) {
    final keepDays = _recentRewardDays(source);
    return source
        .where((key) => keepDays.contains(key.split('|').first))
        .toSet();
  }
}
