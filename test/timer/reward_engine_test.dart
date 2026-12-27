import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/reward_engine.dart';

void main() {
  test('저장된 레벨과 EXP를 누적 EXP로 되돌린다', () {
    for (final total in const [
      0,
      100,
      359,
      360,
      1199,
      1200,
      3000,
      5999,
      6000
    ]) {
      final progress = RewardEngine.levelProgress(total);
      expect(
        RewardEngine.totalExpFor(progress.level, progress.exp),
        total,
        reason: '누적 $total',
      );
    }
    expect(RewardEngine.totalExpFor(12, 0), 6000);
  });

  group('RewardEngine 목표 젬', () {
    test('목표 크기 경계마다 올바른 만점 젬을 선택한다', () {
      expect(RewardEngine.bandForTarget(900).fullGems, 20);
      expect(RewardEngine.bandForTarget(1799).fullGems, 20);
      expect(RewardEngine.bandForTarget(1800).fullGems, 50);
      expect(RewardEngine.bandForTarget(3599).fullGems, 50);
      expect(RewardEngine.bandForTarget(3600).fullGems, 100);
      expect(RewardEngine.bandForTarget(10799).fullGems, 100);
      expect(RewardEngine.bandForTarget(10800).fullGems, 150);
      expect(RewardEngine.bandForTarget(21599).fullGems, 150);
      expect(RewardEngine.bandForTarget(21600).fullGems, 200);
      expect(() => RewardEngine.bandForTarget(899), throwsArgumentError);
    });

    test('달성률 곡선을 정수 내림으로 계산하고 150퍼센트에서 제한한다', () {
      const target = 1200;

      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 599,
        ),
        0,
      );
      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 600,
        ),
        6,
      );
      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 900,
        ),
        13,
      );
      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 1200,
        ),
        20,
      );
      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 1500,
        ),
        22,
      );
      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 1800,
        ),
        24,
      );
      expect(
        RewardEngine.gemEntitlement(
          targetSeconds: target,
          focusedSeconds: 3600,
        ),
        24,
      );
    });
  });

  test('보상 보조 원장은 최근 400일만 보존한다', () {
    var state = const RewardLedgerState();
    for (var day = 0; day <= RewardEngine.maxRewardDays; day++) {
      final date = DateTime(2025, 1, 1).add(Duration(days: day));
      final rewardDay = date.toIso8601String().substring(0, 10);
      state = RewardEngine.settle(
        input: RewardSettlementInput(
          rewardDay: rewardDay,
          settlementId: 'settlement-$day',
          cumulativeUserFocusSeconds: 900,
          goals: [
            const GoalRewardInput(
              identity: 'group:g1',
              targetSeconds: 900,
              focusedSeconds: 900,
              attendanceGroupId: 'g1',
            ),
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: state,
      ).state;
    }

    expect(state.dailyExpCredits.length, RewardEngine.maxRewardDays);
    expect(state.dailyPointCredits.length, RewardEngine.maxRewardDays);
    expect(state.gemEntitlements.length, RewardEngine.maxRewardDays);
    expect(state.attendanceClaims.length, RewardEngine.maxRewardDays);
  });

  group('RewardEngine 일일 정산', () {
    const defaultGoal = GoalRewardInput(
      identity: 'default',
      targetSeconds: 3600,
      focusedSeconds: 1800,
    );

    test('누적 분을 EXP와 포인트로 지급하고 EXP는 하루 120으로 제한한다', () {
      final first = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-03',
          settlementId: 'session-1',
          cumulativeUserFocusSeconds: 30 * 60,
          goals: [defaultGoal],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: const RewardLedgerState(),
      );

      expect(first.result.earnedExp, 30);
      expect(first.result.earnedFocusPoints, 30);
      expect(first.result.earnedGems, 30);

      final second = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-03',
          settlementId: 'session-2',
          cumulativeUserFocusSeconds: 150 * 60,
          goals: [
            GoalRewardInput(
              identity: 'default',
              targetSeconds: 3600,
              focusedSeconds: 150 * 60,
            ),
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: first.state,
      );

      expect(second.result.earnedExp, 90);
      expect(second.result.earnedFocusPoints, 120);
      expect(second.result.earnedGems, 90);
      expect(second.result.totalExp, 120);
      expect(second.result.totalFocusPoints, 150);
    });

    test('15분보다 짧은 모임은 젬 없이 출석과 EXP만 남긴다', () {
      RewardSettlementOutcome settle(
        List<GoalRewardInput> goals, {
        RewardLedgerState state = const RewardLedgerState(),
        String id = 'short',
      }) =>
          RewardEngine.settle(
            input: RewardSettlementInput(
              rewardDay: '2026-09-03',
              settlementId: id,
              cumulativeUserFocusSeconds: 1800,
              goals: goals,
              legacyLevel: 1,
              legacyExp: 0,
            ),
            state: state,
          );
      GoalRewardInput group(int target, int focused) => GoalRewardInput(
            identity: 'group:g1',
            targetSeconds: target,
            focusedSeconds: focused,
            attendanceGroupId: 'g1',
          );

      for (final target in const [0, 600]) {
        final first = settle([group(target, 600)]);
        expect(first.result.earnedGems, 0);
        expect(first.state.gemEntitlements, isEmpty);
        expect(first.result.newAttendanceGroupIds, ['g1']);
        expect(first.result.earnedExp, 30);
        expect(first.result.earnedFocusPoints, 30);

        final again =
            settle([group(target, 1200)], state: first.state, id: 'again');
        expect(again.result.newAttendanceGroupIds, isEmpty);

        final together = settle([defaultGoal, group(target, 600)]);
        expect(together.result.earnedGems, 30);
        expect(together.result.newAttendanceGroupIds, ['g1']);
      }
      expect(settle([group(600, 599)]).result.newAttendanceGroupIds, isEmpty);
    });

    test('같은 정산 ID는 원장과 잔액을 다시 증가시키지 않는다', () {
      const input = RewardSettlementInput(
        rewardDay: '2026-09-03',
        settlementId: 'same-session',
        cumulativeUserFocusSeconds: 3600,
        goals: [
          GoalRewardInput(
            identity: 'default',
            targetSeconds: 3600,
            focusedSeconds: 3600,
          ),
        ],
        legacyLevel: 1,
        legacyExp: 0,
      );
      final first = RewardEngine.settle(
        input: input,
        state: const RewardLedgerState(),
      );
      final replay = RewardEngine.settle(input: input, state: first.state);

      expect(replay.result.isReplay, isTrue);
      expect(replay.result.earnedExp, first.result.earnedExp);
      expect(replay.result.earnedGems, first.result.earnedGems);
      expect(replay.result.earnedFocusPoints, first.result.earnedFocusPoints);
      expect(replay.state, same(first.state));
    });

    test('목표별 같은 구간은 최고 지급분만 추가 지급한다', () {
      final half = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-03',
          settlementId: 'half',
          cumulativeUserFocusSeconds: 1800,
          goals: [defaultGoal],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: const RewardLedgerState(),
      );
      final full = RewardEngine.settle(
        input: const RewardSettlementInput(
          rewardDay: '2026-09-03',
          settlementId: 'full',
          cumulativeUserFocusSeconds: 3600,
          goals: [
            GoalRewardInput(
              identity: 'default',
              targetSeconds: 3600,
              focusedSeconds: 3600,
            ),
          ],
          legacyLevel: 1,
          legacyExp: 0,
        ),
        state: half.state,
      );

      expect(half.result.earnedGems, 30);
      expect(full.result.earnedGems, 70);
    });

    test('누적 EXP 임계값으로 5단계 레벨을 계산한다', () {
      expect(RewardEngine.levelProgress(359).level, 1);
      expect(RewardEngine.levelProgress(360).level, 2);
      expect(RewardEngine.levelProgress(1199).level, 2);
      expect(RewardEngine.levelProgress(1200).level, 3);
      expect(RewardEngine.levelProgress(3000).level, 4);
      expect(RewardEngine.levelProgress(6000).level, 5);
    });
  });
}
