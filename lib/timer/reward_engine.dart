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

  factory RewardSettlementResult.fromMap(Map<dynamic, dynamic> map) =>
      RewardSettlementResult(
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

class RewardLedgerState {
  const RewardLedgerState({
    this.economyVersion = RewardEngine.economyVersion,
    this.totalExp,
    this.totalFocusPoints = 0,
    this.dailyExpCredits = const {},
    this.dailyPointCredits = const {},
    this.dailyBaseGemCredits = const {},
    this.dailyGoalBonusCredits = const {},
    this.goalBonusClaims = const {},
    this.gemEntitlements = const {},
    this.attendanceClaims = const {},
    this.settlements = const {},
  });

  final int economyVersion;
  final int? totalExp;
  final int totalFocusPoints;
  final Map<String, int> dailyExpCredits;
  final Map<String, int> dailyPointCredits;
  final Map<String, int> dailyBaseGemCredits;
  final Map<String, int> dailyGoalBonusCredits;
  final Set<String> goalBonusClaims;

  /// Kept only as a v1 audit trail. v2 never subtracts or re-awards these values.
  final Map<String, int> gemEntitlements;
  final Set<String> attendanceClaims;
  final Map<String, RewardSettlementResult> settlements;

  Map<String, dynamic> toMap() => {
        'version': economyVersion,
        'totalExp': totalExp,
        'totalFocusPoints': totalFocusPoints,
        'dailyExpCredits': dailyExpCredits,
        'dailyPointCredits': dailyPointCredits,
        'dailyBaseGemCredits': dailyBaseGemCredits,
        'dailyGoalBonusCredits': dailyGoalBonusCredits,
        'goalBonusClaims': goalBonusClaims.toList(growable: false),
        'gemEntitlements': gemEntitlements,
        'attendanceClaims': attendanceClaims.toList(growable: false),
        'settlements':
            settlements.map((key, value) => MapEntry(key, value.toMap())),
      };

  factory RewardLedgerState.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return const RewardLedgerState();
    final rawSettlements =
        Map<dynamic, dynamic>.from(map['settlements'] as Map? ?? {});
    return RewardLedgerState(
      economyVersion: map['version'] as int? ?? 1,
      totalExp: map['totalExp'] as int?,
      totalFocusPoints: map['totalFocusPoints'] as int? ?? 0,
      dailyExpCredits:
          _intMap(map['dailyExpCredits'] as Map<dynamic, dynamic>?),
      dailyPointCredits:
          _intMap(map['dailyPointCredits'] as Map<dynamic, dynamic>?),
      dailyBaseGemCredits:
          _intMap(map['dailyBaseGemCredits'] as Map<dynamic, dynamic>?),
      dailyGoalBonusCredits:
          _intMap(map['dailyGoalBonusCredits'] as Map<dynamic, dynamic>?),
      goalBonusClaims:
          Set<String>.from(map['goalBonusClaims'] as Iterable? ?? []),
      gemEntitlements:
          _intMap(map['gemEntitlements'] as Map<dynamic, dynamic>?),
      attendanceClaims:
          Set<String>.from(map['attendanceClaims'] as Iterable? ?? []),
      settlements: rawSettlements.map((key, value) => MapEntry(
            key as String,
            RewardSettlementResult.fromMap(
                Map<dynamic, dynamic>.from(value as Map)),
          )),
    );
  }

  static Map<String, int> _intMap(Map<dynamic, dynamic>? source) =>
      source == null
          ? {}
          : source.map((key, value) => MapEntry(key as String, value as int));
}

class RewardSettlementOutcome {
  const RewardSettlementOutcome({required this.result, required this.state});
  final RewardSettlementResult result;
  final RewardLedgerState state;
}

class RewardEngine {
  RewardEngine._();

  static const economyVersion = 2;
  static const dailyExpCap = 120;
  static const dailyBaseGemCap = 120;
  static const dailyGoalBonusCap = 60;
  static const maxSettlementReceipts = 500;
  static const maxRewardDays = 400;

  static GoalRewardBand bandForTarget(int targetSeconds) {
    if (targetSeconds < 900) {
      throw ArgumentError.value(targetSeconds, 'targetSeconds');
    }
    if (targetSeconds < 1800) return const GoalRewardBand('m15_30', 10);
    if (targetSeconds < 3600) return const GoalRewardBand('m30_60', 15);
    if (targetSeconds < 10800) return const GoalRewardBand('h1_3', 20);
    if (targetSeconds < 21600) return const GoalRewardBand('h3_6', 30);
    return const GoalRewardBand('h6_plus', 40);
  }

  static int baseGemEntitlement(int cumulativeFocusSeconds) => min(
        dailyBaseGemCap,
        max(0, cumulativeFocusSeconds) ~/ 300 * 5,
      );

  static int goalCompletionBonus({
    required int targetSeconds,
    required int focusedSeconds,
  }) =>
      focusedSeconds >= targetSeconds
          ? bandForTarget(targetSeconds).fullGems
          : 0;

  // Compatibility for callers that only need the current goal entitlement.
  static int gemEntitlement(
          {required int targetSeconds, required int focusedSeconds}) =>
      goalCompletionBonus(
          targetSeconds: targetSeconds, focusedSeconds: focusedSeconds);

  static LevelProgress levelProgress(int totalExp) {
    if (totalExp >= 6000) return const LevelProgress(level: 5, exp: 0);
    if (totalExp >= 3000) return LevelProgress(level: 4, exp: totalExp - 3000);
    if (totalExp >= 1200) return LevelProgress(level: 3, exp: totalExp - 1200);
    if (totalExp >= 360) return LevelProgress(level: 2, exp: totalExp - 360);
    return LevelProgress(level: 1, exp: max(0, totalExp));
  }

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
          result: previousResult.asReplay(), state: state);
    }

    final cumulative = max(0, input.cumulativeUserFocusSeconds);
    final previousExpCredit = state.dailyExpCredits[input.rewardDay] ?? 0;
    final expEntitlement = min(dailyExpCap, cumulative ~/ 60);
    final earnedExp = max(0, expEntitlement - previousExpCredit);
    final previousPointCredit = state.dailyPointCredits[input.rewardDay] ?? 0;
    final pointEntitlement = cumulative ~/ 60;
    final earnedPoints = max(0, pointEntitlement - previousPointCredit);

    final baseEntitlement = baseGemEntitlement(cumulative);
    // v1 recorded cumulative credited minutes for both points and EXP. Use the
    // larger persisted value as the historical baseline so focus added before
    // this first v2 settlement is not paid twice, while focus added afterwards
    // still earns the base-gem difference.
    final legacyCreditedMinutes = max(
      state.dailyPointCredits[input.rewardDay] ?? 0,
      state.dailyExpCredits[input.rewardDay] ?? 0,
    );
    final legacyBaseCredit = baseGemEntitlement(
      min(cumulative, max(0, legacyCreditedMinutes) * 60),
    );
    final previousBaseCredit = state.economyVersion < economyVersion
        ? legacyBaseCredit
        : state.dailyBaseGemCredits[input.rewardDay] ?? 0;
    final earnedBaseGems = max(0, baseEntitlement - previousBaseCredit);

    final hadLegacyGoalCredit = state.economyVersion < economyVersion &&
        state.gemEntitlements.keys
            .any((key) => key.startsWith('${input.rewardDay}|'));
    final nextGoalClaims = Set<String>.from(state.goalBonusClaims);
    var goalCredit = hadLegacyGoalCredit
        ? dailyGoalBonusCap
        : state.dailyGoalBonusCredits[input.rewardDay] ?? 0;
    var earnedGoalGems = 0;
    final goalBonuses = <String, int>{};
    final nextAttendanceClaims = Set<String>.from(state.attendanceClaims);
    final newAttendanceGroups = <String>[];
    for (final goal in input.goals) {
      final bonus = goalCompletionBonus(
        targetSeconds: goal.targetSeconds,
        focusedSeconds: goal.focusedSeconds,
      );
      final claimKey = '${input.rewardDay}|${goal.identity}';
      goalBonuses[claimKey] = max(goalBonuses[claimKey] ?? 0, bonus);
      final groupId = goal.attendanceGroupId;
      final attendanceKey = '${input.rewardDay}|attendance|$groupId';
      if (groupId != null &&
          goal.focusedSeconds >= goal.targetSeconds &&
          nextAttendanceClaims.add(attendanceKey)) {
        newAttendanceGroups.add(groupId);
      }
    }
    for (final entry in goalBonuses.entries) {
      if (entry.value <= 0 ||
          nextGoalClaims.contains(entry.key) ||
          goalCredit >= dailyGoalBonusCap) {
        continue;
      }
      final awarded = min(entry.value, dailyGoalBonusCap - goalCredit);
      earnedGoalGems += awarded;
      goalCredit += awarded;
      nextGoalClaims.add(entry.key);
    }

    final previousTotalExp =
        state.totalExp ?? bootstrapTotalExp(input.legacyLevel, input.legacyExp);
    final totalExp = previousTotalExp + earnedExp;
    final totalPoints = state.totalFocusPoints + earnedPoints;
    final progress = levelProgress(totalExp);
    final result = RewardSettlementResult(
      earnedExp: earnedExp,
      earnedGems: earnedBaseGems + earnedGoalGems,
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
        economyVersion: economyVersion,
        totalExp: totalExp,
        totalFocusPoints: totalPoints,
        dailyExpCredits: _pruneDailyMap({
          ...state.dailyExpCredits,
          input.rewardDay: max(previousExpCredit, expEntitlement)
        }),
        dailyPointCredits: _pruneDailyMap({
          ...state.dailyPointCredits,
          input.rewardDay: max(previousPointCredit, pointEntitlement)
        }),
        dailyBaseGemCredits: _pruneDailyMap({
          ...state.dailyBaseGemCredits,
          input.rewardDay: max(previousBaseCredit, baseEntitlement)
        }),
        dailyGoalBonusCredits: _pruneDailyMap({
          ...state.dailyGoalBonusCredits,
          input.rewardDay:
              max(state.dailyGoalBonusCredits[input.rewardDay] ?? 0, goalCredit)
        }),
        goalBonusClaims: _pruneCompositeSet(nextGoalClaims),
        gemEntitlements: _pruneCompositeMap(state.gemEntitlements),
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
        if (keep.contains(entry.key)) entry.key: entry.value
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
          entry.key: entry.value
    };
  }

  static Set<String> _pruneCompositeSet(Set<String> source) {
    final keepDays = _recentRewardDays(source);
    return source
        .where((key) => keepDays.contains(key.split('|').first))
        .toSet();
  }
}
