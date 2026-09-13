import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> box;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('moldo_reward_test_');
    Hive.init(tempDirectory.path);
    box = await Hive.openBox<dynamic>('settings');
    await box.put('moldo_gems', 10);
    await box.put('garden_level', 1);
    await box.put('garden_exp', 0);
  });

  tearDown(() async {
    await box.close();
    await tempDirectory.delete(recursive: true);
  });

  test('정산 결과를 원장과 기존 잔액 키에 한 번만 반영한다', () async {
    const input = RewardSettlementInput(
      rewardDay: '2026-09-03',
      settlementId: 'session-1',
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

    final first = await rewardLedgerRepository.settle(box: box, input: input);
    final replay = await rewardLedgerRepository.settle(box: box, input: input);

    expect(first.earnedExp, 60);
    expect(first.earnedGems, 80);
    expect(first.earnedFocusPoints, 60);
    expect(box.get('moldo_gems'), 90);
    expect(box.get('garden_exp'), 60);
    expect(box.get('garden_level'), 1);
    expect(box.get('moldo_points'), 60);
    expect(box.get(RewardLedgerRepository.ledgerKey), isA<Map>());
    expect(replay.isReplay, isTrue);
    expect(box.get('moldo_gems'), 90);
    expect(box.get('moldo_points'), 60);
  });

  test('v1 이전은 기존 잔액과 영수증을 보존하고 새 집중 차액만 더한다', () async {
    await box.put('moldo_gems', 100);
    await box.put(RewardLedgerRepository.ledgerKey, {
      'version': 1,
      'dailyExpCredits': {'2026-09-03': 30},
      'dailyPointCredits': {'2026-09-03': 30},
      'settlements': {
        'legacy-session': {
          'earnedExp': 30,
          'earnedGems': 15,
          'earnedFocusPoints': 30,
          'totalExp': 30,
          'totalFocusPoints': 30,
          'newLevel': 1,
          'newExp': 30,
        },
      },
    });

    final result = await rewardLedgerRepository.settle(
      box: box,
      input: const RewardSettlementInput(
        rewardDay: '2026-09-03',
        settlementId: 'first-v2-session',
        cumulativeUserFocusSeconds: 55 * 60,
        goals: [],
        legacyLevel: 1,
        legacyExp: 30,
      ),
    );
    final ledger = Map<dynamic, dynamic>.from(
      box.get(RewardLedgerRepository.ledgerKey) as Map,
    );
    final settlements =
        Map<dynamic, dynamic>.from(ledger['settlements'] as Map);

    expect(result.earnedGems, 25);
    expect(box.get('moldo_gems'), 125);
    expect(
        settlements.keys, containsAll(['legacy-session', 'first-v2-session']));
  });

  test('같은 날 후속 정산은 증가한 권리만 반영한다', () async {
    final first = await rewardLedgerRepository.settle(
      box: box,
      input: const RewardSettlementInput(
        rewardDay: '2026-09-03',
        settlementId: 'session-1',
        cumulativeUserFocusSeconds: 1800,
        goals: [
          GoalRewardInput(
            identity: 'default',
            targetSeconds: 3600,
            focusedSeconds: 1800,
          ),
        ],
        legacyLevel: 1,
        legacyExp: 0,
      ),
    );
    final second = await rewardLedgerRepository.settle(
      box: box,
      input: const RewardSettlementInput(
        rewardDay: '2026-09-03',
        settlementId: 'session-2',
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
    );

    expect(first.earnedGems, 30);
    expect(second.earnedGems, 50);
    expect(second.earnedExp, 30);
    expect(second.earnedFocusPoints, 30);
    expect(box.get('moldo_gems'), 90);
    expect(box.get('moldo_points'), 60);
  });
}
