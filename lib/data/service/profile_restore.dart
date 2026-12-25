import 'dart:math';

import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';
import 'package:moldo/timer/streak.dart';

// 사용자별 설정에 첫 조회 전의 기준값을 두고, 복원이 끝나면 false로 바꾼다.
const serverProfileUnreadKey = 'server_profile_unread_v1';
const _restoreJournal = 'profile_restore_journal_v1';

bool isServerProfileUnread(Box<dynamic> box) =>
    box.get(serverProfileUnreadKey) is Map;

/// 이전 설치나 가져온 기록은 이미 서버에 들어 있을 수 있는 누계다.
Map<String, int> profileRestoreBaseline(Box<dynamic> box) => {
      'gems': box.get(RewardLedgerRepository.gemsKey, defaultValue: 0) as int,
      'totalExp': (box.get(RewardLedgerRepository.ledgerKey)
              as Map?)?['totalExp'] as int? ??
          RewardEngine.bootstrapTotalExp(
            box.get(RewardLedgerRepository.levelKey, defaultValue: 1) as int,
            box.get(RewardLedgerRepository.expKey, defaultValue: 0) as int,
          ),
    };

/// 본문이 진행 값을 쓰기 전에 한 번만 기준을 정한다.
Future<void> rememberServerProfileState(Box<dynamic> box) async {
  final journal = box.get(_restoreJournal);
  if (journal is Map) {
    if (isServerProfileUnread(box)) {
      await box.putAll({...journal, serverProfileUnreadKey: false});
    }
    await box.delete(_restoreJournal);
  }
  if (box.containsKey(serverProfileUnreadKey)) return;
  // 이전 버전이 서버를 읽고 함께 저장하던 키. 대기열이 비었다는 것만으로는
  // 읽기를 확인할 수 없다 (정산과 대기열 저장 사이에 종료될 수 있다).
  final wasRead = box.containsKey('nickname') &&
      box.containsKey(AvatarShopRepository.equippedItemsKey);
  await box.put(
      serverProfileUnreadKey, wasRead ? false : profileRestoreBaseline(box));
}

/// putAll도 디스크에는 키별 프레임으로 남는다. 첫 프레임에 절대값을 남겨
/// 마지막 표시 전에 꺼지면 다음 실행에서 덧셈 없이 그대로 다시 쓴다.
Future<void> commitProfileRestore(
    Box<dynamic> box, Map<String, dynamic> updates) async {
  await box.putAll({
    _restoreJournal: updates,
    ...updates,
    serverProfileUnreadKey: false,
  });
  await box.delete(_restoreJournal);
}

Map<String, dynamic> restoredProgress(
    Box<dynamic> box, Map<String, dynamic> server) {
  final baseline = box.get(serverProfileUnreadKey) as Map;
  final localGems =
      box.get(RewardLedgerRepository.gemsKey, defaultValue: 0) as int;
  final streak = mergeStreak(
    (
      count: server['streak'] as int? ?? 0,
      lastDay: server['lastSuccessDate'] as String?
    ),
    (
      count: box.get('current_streak', defaultValue: 0) as int,
      lastDay: box.get('last_success_date') as String?
    ),
  );
  final updates = <String, dynamic>{
    RewardLedgerRepository.gemsKey: localGems +
        max(0, (server['gems'] as int? ?? 0) - (baseline['gems'] as int)),
    'current_streak': streak.count,
    if (streak.lastDay != null) 'last_success_date': streak.lastDay,
  };

  final level = (server['avatarLevel'] ?? server['level']) as int? ?? 1;
  final exp = server['exp'] as int? ?? 0;
  final serverTotal = RewardEngine.totalExpFor(level, exp);
  final initialTotal = baseline['totalExp'] as int;
  // 이전 설치의 눈금은 기존 정산 코드가 다음 세션에서 한 번만 환산한다.
  if (initialTotal > 0 &&
      initialTotal >= serverTotal &&
      (box.get(RewardLedgerRepository.levelKey, defaultValue: 1) as int) >=
          level) {
    return updates;
  }
  final ledger = box.get(RewardLedgerRepository.ledgerKey) as Map?;
  final localTotal = ledger?['totalExp'] as int? ??
      RewardEngine.totalExpFor(
        box.get(RewardLedgerRepository.levelKey, defaultValue: 1) as int,
        box.get(RewardLedgerRepository.expKey, defaultValue: 0) as int,
      );
  final earned = max(0, localTotal - initialTotal);
  final total = serverTotal + earned;
  final progress = earned == 0 || level >= 5
      ? LevelProgress(level: level, exp: exp)
      : RewardEngine.levelProgress(total);
  return {
    ...updates,
    RewardLedgerRepository.levelKey: progress.level,
    RewardLedgerRepository.expKey: progress.exp,
    // 일별 적립 한도, 정산 영수증은 그대로 두고 누적 EXP만 맞춘다.
    RewardLedgerRepository.ledgerKey: {...?ledger, 'totalExp': total},
  };
}
