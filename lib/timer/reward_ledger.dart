import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/item_sync.dart';
import 'package:moldo/timer/reward_engine.dart';

class RewardLedgerRepository {
  RewardLedgerRepository();

  static const ledgerKey = 'reward_ledger_v1';
  static const gemsKey = 'moldo_gems';
  static const expKey = 'garden_exp';
  static const levelKey = 'garden_level';
  static const pointsKey = 'moldo_points';

  Future<void> _tail = Future.value();

  Future<RewardSettlementResult> settle({
    required Box<dynamic> box,
    required RewardSettlementInput input,
  }) {
    late RewardSettlementResult result;
    final operation = _tail.then((_) async {
      result = await _settle(box: box, input: input);
    });
    _tail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation.then((_) => result);
  }

  Future<RewardSettlementResult> _settle({
    required Box<dynamic> box,
    required RewardSettlementInput input,
  }) async {
    final rawLedger = box.get(ledgerKey);
    final state = RewardLedgerState.fromMap(
      rawLedger is Map ? Map<dynamic, dynamic>.from(rawLedger) : null,
    );
    final outcome = RewardEngine.settle(input: input, state: state);
    if (outcome.result.isReplay) return outcome.result;

    final currentGems = box.get(gemsKey, defaultValue: 0) as int;
    final defaultGoalEarned = input.goals.any(
      (goal) =>
          goal.identity == 'default' &&
          RewardEngine.gemEntitlement(
                targetSeconds: goal.targetSeconds,
                focusedSeconds: goal.focusedSeconds,
              ) >
              0,
    );
    await box.putAll({
      if (outcome.result.earnedGems > 0 || outcome.result.earnedExp > 0)
        pendingPurchasesKey: queuedProgress(
          box,
          gems: outcome.result.earnedGems,
          exp: outcome.result.earnedExp,
          day: input.rewardDay,
          opId: 'reward-${input.settlementId}',
        ),
      ledgerKey: outcome.state.toMap(),
      gemsKey: currentGems + outcome.result.earnedGems,
      expKey: outcome.result.newExp,
      levelKey: outcome.result.newLevel,
      pointsKey: outcome.result.totalFocusPoints,
      if (defaultGoalEarned) 'is_daily_goal_rewarded_${input.rewardDay}': true,
    });
    return outcome.result;
  }
}

final rewardLedgerRepository = RewardLedgerRepository();
