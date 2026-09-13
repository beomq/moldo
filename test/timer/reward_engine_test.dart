import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/reward_engine.dart';

void main() {
  group('RewardEngine 젬 경제', () {
    test('목표 완료 보너스 구간은 10/15/20/30/40젬이다', () {
      expect(RewardEngine.bandForTarget(900).fullGems, 10);
      expect(RewardEngine.bandForTarget(1799).fullGems, 10);
      expect(RewardEngine.bandForTarget(1800).fullGems, 15);
      expect(RewardEngine.bandForTarget(3599).fullGems, 15);
      expect(RewardEngine.bandForTarget(3600).fullGems, 20);
      expect(RewardEngine.bandForTarget(10799).fullGems, 20);
      expect(RewardEngine.bandForTarget(10800).fullGems, 30);
      expect(RewardEngine.bandForTarget(21599).fullGems, 30);
      expect(RewardEngine.bandForTarget(21600).fullGems, 40);
      expect(() => RewardEngine.bandForTarget(899), throwsArgumentError);
    });

    test('목표 보너스는 부분 달성에는 없고 완료 시 한 번만 생긴다', () {
      expect(
          RewardEngine.goalCompletionBonus(
              targetSeconds: 1800, focusedSeconds: 1799),
          0);
      expect(
          RewardEngine.goalCompletionBonus(
              targetSeconds: 1800, focusedSeconds: 1800),
          15);
      expect(
          RewardEngine.goalCompletionBonus(
              targetSeconds: 1800, focusedSeconds: 99999),
          15);
    });

    test('기본 젬은 누적 5분마다 5젬이며 하루 120젬으로 제한된다', () {
      expect(RewardEngine.baseGemEntitlement(299), 0);
      expect(RewardEngine.baseGemEntitlement(300), 5);
      expect(RewardEngine.baseGemEntitlement(25 * 60), 25);
      expect(RewardEngine.baseGemEntitlement(200 * 60), 120);
    });
  });

  group('RewardEngine 일일 정산', () {
    test('25분 집중은 기본 25젬과 완료한 15분 목표 보너스 10젬을 받는다', () {
      final outcome = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'session-1',
          cumulativeUserFocusSeconds: 25 * 60,
          goals: [
            GoalRewardInput(
                identity: 'default',
                targetSeconds: 15 * 60,
                focusedSeconds: 25 * 60)
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: const RewardLedgerState(),
      );

      expect(outcome.result.earnedGems, 35);
      expect(outcome.result.earnedExp, 25);
      expect(outcome.result.earnedFocusPoints, 25);
    });

    test('목표 변경과 반복 완료로 같은 목표 보너스를 파밍할 수 없다', () {
      final first = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'first',
          cumulativeUserFocusSeconds: 30 * 60,
          goals: [
            GoalRewardInput(
                identity: 'default',
                targetSeconds: 30 * 60,
                focusedSeconds: 30 * 60)
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: const RewardLedgerState(),
      );
      final changed = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'changed',
          cumulativeUserFocusSeconds: 60 * 60,
          goals: [
            GoalRewardInput(
                identity: 'default',
                targetSeconds: 60 * 60,
                focusedSeconds: 60 * 60)
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: first.state,
      );

      expect(first.result.earnedGems, 45); // 30 base + 15 goal
      expect(changed.result.earnedGems, 30); // only newly accrued base
      expect(changed.state.goalBonusClaims, {'2026-09-13|default'});
    });

    test('같은 목표가 입력에 중복되어도 가장 큰 보너스를 한 번만 받는다', () {
      final outcome = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'duplicates',
          cumulativeUserFocusSeconds: 0,
          goals: [
            GoalRewardInput(
              identity: 'same-goal',
              targetSeconds: 15 * 60,
              focusedSeconds: 6 * 60 * 60,
            ),
            GoalRewardInput(
              identity: 'same-goal',
              targetSeconds: 6 * 60 * 60,
              focusedSeconds: 6 * 60 * 60,
            ),
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: const RewardLedgerState(),
      );

      expect(outcome.result.earnedGems, 40);
      expect(outcome.state.goalBonusClaims, {'2026-09-13|same-goal'});
    });

    test('여러 목표의 하루 보너스 합계는 60젬으로 제한된다', () {
      final goals = List.generate(
        3,
        (index) => GoalRewardInput(
          identity: 'group:$index',
          targetSeconds: 6 * 60 * 60,
          focusedSeconds: 6 * 60 * 60,
          attendanceGroupId: '$index',
        ),
      );
      final outcome = RewardEngine.settle(
        input: RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'groups',
          cumulativeUserFocusSeconds: 6 * 60 * 60,
          goals: goals,
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: const RewardLedgerState(),
      );

      expect(outcome.result.earnedGems, 180); // 120 base + 60 bonus cap
      expect(outcome.state.dailyGoalBonusCredits['2026-09-13'], 60);
      expect(outcome.result.newAttendanceGroupIds, ['0', '1', '2']);
    });

    test('같은 정산 ID 재생은 원장을 증가시키지 않는다', () {
      const input = RewardSettlementInput(
        rewardDay: '2026-09-13',
        settlementId: 'same',
        cumulativeUserFocusSeconds: 3600,
        goals: [
          GoalRewardInput(
              identity: 'default', targetSeconds: 3600, focusedSeconds: 3600)
        ],
        legacyLevel: 1,
        legacyExp: 0,
      );
      final first =
          RewardEngine.settle(input: input, state: const RewardLedgerState());
      final replay = RewardEngine.settle(input: input, state: first.state);
      expect(replay.result.isReplay, isTrue);
      expect(replay.state, same(first.state));
    });

    test('v1 원장은 잔액을 건드리지 않고 첫 v2 정산의 소급 젬을 막는다', () {
      final legacy = RewardLedgerState.fromMap({
        'version': 1,
        'totalExp': 30,
        'dailyExpCredits': {'2026-09-13': 30},
        'dailyPointCredits': {'2026-09-13': 30},
        'gemEntitlements': {'2026-09-13|default|m30_60': 25},
      });
      final migrated = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'upgrade',
          cumulativeUserFocusSeconds: 30 * 60,
          goals: [
            GoalRewardInput(
                identity: 'default',
                targetSeconds: 30 * 60,
                focusedSeconds: 30 * 60)
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: legacy,
      );

      expect(migrated.result.earnedGems, 0);
      expect(migrated.state.economyVersion, 2);
      expect(migrated.state.gemEntitlements, legacy.gemEntitlements);
    });

    test('v1 정산 뒤 새로 집중한 시간의 기본 젬 차액은 첫 v2 정산에서 지급한다', () {
      final legacy = RewardLedgerState.fromMap({
        'version': 1,
        'dailyExpCredits': {'2026-09-13': 30},
        'dailyPointCredits': {'2026-09-13': 30},
        'gemEntitlements': {'2026-09-13|default|m30_60': 15},
      });
      final migrated = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'upgrade-after-more-focus',
          cumulativeUserFocusSeconds: 55 * 60,
          goals: [
            GoalRewardInput(
              identity: 'default',
              targetSeconds: 30 * 60,
              focusedSeconds: 55 * 60,
            ),
          ],
          legacyLevel: 1,
          legacyExp: 30,
        ),
        state: legacy,
      );

      expect(migrated.result.earnedGems, 25);
      expect(migrated.state.dailyBaseGemCredits['2026-09-13'], 55);
    });

    test('포인트 기록이 없는 v1 원장은 EXP 기록을 기본 젬 기준선으로 쓴다', () {
      final legacy = RewardLedgerState.fromMap({
        'version': 1,
        'dailyExpCredits': {'2026-09-13': 30},
      });
      final migrated = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'upgrade-exp-fallback',
          cumulativeUserFocusSeconds: 45 * 60,
          goals: [],
          legacyLevel: 1,
          legacyExp: 30,
        ),
        state: legacy,
      );

      expect(migrated.result.earnedGems, 15);
    });

    test('이전 날짜 기록만 있는 v1 사용자의 오늘 첫 집중은 전부 지급한다', () {
      final legacy = RewardLedgerState.fromMap({
        'version': 1,
        'dailyPointCredits': {'2026-09-12': 30},
      });
      final migrated = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-13',
          settlementId: 'first-new-day-session',
          cumulativeUserFocusSeconds: 25 * 60,
          goals: [
            GoalRewardInput(
              identity: 'default',
              targetSeconds: 15 * 60,
              focusedSeconds: 25 * 60,
            ),
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: legacy,
      );

      expect(migrated.result.earnedGems, 35);
    });

    test('누적 EXP 임계값으로 5단계 레벨을 계산한다', () {
      expect(RewardEngine.levelProgress(359).level, 1);
      expect(RewardEngine.levelProgress(360).level, 2);
      expect(RewardEngine.levelProgress(1200).level, 3);
      expect(RewardEngine.levelProgress(3000).level, 4);
      expect(RewardEngine.levelProgress(6000).level, 5);
    });
  });
}
