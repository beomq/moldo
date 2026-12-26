import 'dart:math';

import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/gem_grant_sync.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/garden/garden_engine.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';

/// 산 장식과 테마를 계정에 남기는 일. 서버 함수는 [ItemCall]로 부른다.
typedef ItemCall = Future<dynamic> Function(
    String function, Map<String, dynamic> params);

const pendingPurchasesKey = 'shop_pending_v1';
const keptItemsKey = 'shop_kept_v1';
const unlockedThemesKey = 'unlocked_themes';

/// 서버가 증감을 받는 것을 확인한 기기의 표시.
const progressLedgerKey = 'progress_ledger_v1';

/// 옛 계정에서 가져와 아직 서버에 옮기지 않은 값.
const legacyImportKey = 'legacy_import_v1';

const _ledgerStartKey = 'progress_start_v1';

List<Map<String, String>> _pending(Box<dynamic> box) => [
      for (final entry
          in box.get(pendingPurchasesKey, defaultValue: const []) as List)
        Map<String, String>.from(entry as Map),
    ];

bool _isPurchase(Map<String, String> entry) => entry['itemId'] != null;

/// 번 것을 더한 목록. 잔액을 올리는 쓰기의 맨 앞에 함께 저장해, 쓰기가 끊겨도
/// 보낼 것이 남게 한다. 다시 할 수 있는 일은 같은 [opId]를 줘서 한 번만 보낸다.
List<Map<String, String>> queuedProgress(
  Box<dynamic> box, {
  int gems = 0,
  int exp = 0,
  required String day,
  String? focusDay,
  String? opId,
}) {
  final id = opId ?? '${DateTime.now().microsecondsSinceEpoch}-$day-$gems-$exp';
  return [
    ..._pending(box).where((entry) => entry['opId'] != id),
    {
      'opId': id,
      'gems': '$gems',
      'exp': '$exp',
      'day': day,
      if (focusDay != null) 'focusDay': focusDay,
    },
  ];
}

/// 서버가 증감을 받으면 밀린 것을 순서대로 보내고 서버의 값을 기기에 쓴 뒤
/// true를 돌려준다. 아니면 구매만 보내고 false를 돌려주며, 그때는 부르는 쪽이
/// 값을 그대로 올린다.
Future<bool> syncProgress(Box<dynamic> box, ItemCall call) async {
  if (isServerProfileUnread(box)) return false;
  if (box.get(progressLedgerKey) != true) {
    try {
      await _startLedger(box, call);
    } on SocialException catch (error) {
      if (error.code != 'not_supported') rethrow;
      await box.delete(_ledgerStartKey);
      await flushPurchases(box, call);
      await box.put(
          pendingPurchasesKey, _pending(box).where(_isPurchase).toList());
      return false;
    }
  }
  await _importLegacy(box, call);
  await _sendInOrder(box, call);
  return true;
}

/// 계정의 장부를 시작한다. 기준값은 계정당 처음 온 기기의 것만 쓰고, 그때는
/// 쌓인 증감이 그 값에 이미 들어 있어 버린다. 이미 시작한 계정이면 쌓인 증감을
/// 그대로 보낸다.
Future<void> _startLedger(Box<dynamic> box, ItemCall call) async {
  // 응답을 못 받고 다시 해도 같은 시작이 되도록 보낼 값을 먼저 저장한다.
  var start = box.get(_ledgerStartKey) as Map?;
  if (start == null) {
    start = _baseline(box);
    await box.put(_ledgerStartKey, start);
  }
  final result = await call('start_progress_ledger',
      Map<String, dynamic>.from(start['values'] as Map)) as Map;
  final counted = result['first'] == true
      ? (start['counted'] as List).toSet()
      : const <Object?>{};
  // 표시만 남고 대기열이 그대로면 이미 센 증감을 다시 보내므로 대기열이 먼저다.
  await box.putAll({
    pendingPurchasesKey: _pending(box)
        .where((entry) => !counted.contains(entry['opId']))
        .toList(),
    if (result['first'] == true) uploadedGemGrantsKey: start['grants'] ?? [],
    progressLedgerKey: true,
  });
  await box.delete(_ledgerStartKey);
  await followServer(box, result);
}

/// 저장된 경험치를 지금 눈금으로 읽는다. 누적 경험치가 없는 기록은 예전
/// 눈금이라, 정산할 때와 같이 환산한다.
LevelProgress storedProgress(Box<dynamic> box) {
  final ledger = box.get(RewardLedgerRepository.ledgerKey);
  final total = (ledger is Map ? ledger['totalExp'] as int? : null) ??
      RewardEngine.bootstrapTotalExp(
        box.get(RewardLedgerRepository.levelKey, defaultValue: 1) as int,
        box.get(RewardLedgerRepository.expKey, defaultValue: 0) as int,
      );
  return RewardEngine.levelProgress(total);
}

/// 지금 기기의 값. 아직 보내지 않은 구매는 서버가 따로 빼므로 그 값을 되돌려
/// 더하고, 쌓인 증감은 이 값에 든 것으로 적어 둔다.
Map<String, dynamic> _baseline(Box<dynamic> box) {
  final pending = _pending(box);
  var gems = box.get(AvatarShopRepository.gemsKey, defaultValue: 0) as int;
  for (final entry in pending) {
    if (_isPurchase(entry)) gems += _price(entry['itemId']!);
  }
  final progress = storedProgress(box);
  return {
    // 이 값에 이미 든 서버 지급.
    'grants': [...box.get(appliedGemGrantsKey) as Iterable? ?? const []],
    'counted': [
      for (final entry in pending)
        if (!_isPurchase(entry)) entry['opId'],
    ],
    'values': {
      'p_op_id': '${DateTime.now().microsecondsSinceEpoch}-start',
      'p_gems': gems,
      'p_exp': progress.exp,
      'p_level': progress.level,
      'p_streak': box.get('current_streak') as int?,
      'p_last_day': box.get('last_success_date') as String?,
    },
  };
}

Future<void> _importLegacy(Box<dynamic> box, ItemCall call) async {
  final legacy = box.get(legacyImportKey);
  if (legacy is! Map) return;
  await call('import_legacy_progress', {
    'p_gems': legacy['gems'],
    'p_exp': legacy['exp'],
    'p_level': legacy['level'],
    'p_streak': legacy['streak'],
    'p_last_day': legacy['lastSuccessDate'],
  });
  // 두 번째 옮기기의 답은 처음 때의 값이라, 지금 값은 따로 읽는다.
  await followServer(box, await call('get_my_profile', {}) as Map);
  await box.delete(legacyImportKey);
}

Future<void> _sendInOrder(Box<dynamic> box, ItemCall call) async {
  while (_pending(box).isNotEmpty) {
    final next = _pending(box).first;
    Map<dynamic, dynamic>? result;
    try {
      result = await (_isPurchase(next)
          ? call('buy_item', {
              'p_op_id': next['opId'],
              'p_item_id': next['itemId'],
            })
          : call('apply_progress', {
              'p_op_id': next['opId'],
              'p_gems': int.parse(next['gems']!),
              'p_exp': int.parse(next['exp']!),
              'p_earned_day': next['day'],
              'p_focus_day': next['focusDay'],
            })) as Map;
    } on SocialException catch (error) {
      if (error.code != 'unknown_item') rethrow;
    }
    await box.put(
      pendingPurchasesKey,
      _pending(box).where((entry) => entry['opId'] != next['opId']).toList(),
    );
    if (result != null) await followServer(box, result);
  }
}

/// 서버가 돌려준 값에 아직 보내지 않은 증감을 더해 기기에 쓴다.
Future<void> followServer(
    Box<dynamic> box, Map<dynamic, dynamic> server) async {
  var waitingGems = 0;
  var waitingExp = 0;
  for (final entry in _pending(box)) {
    if (_isPurchase(entry)) {
      waitingGems -= _price(entry['itemId']!);
    } else {
      waitingGems += int.parse(entry['gems']!);
      waitingExp += int.parse(entry['exp']!);
    }
  }
  final updates = <String, dynamic>{};
  if (server['gems'] case final int gems) {
    updates[AvatarShopRepository.gemsKey] = max(0, gems + waitingGems);
  }
  if (server['exp'] case final int exp) {
    final total =
        RewardEngine.totalExpFor(server['level'] as int, exp) + waitingExp;
    final progress = RewardEngine.levelProgress(total);
    updates[RewardLedgerRepository.levelKey] = progress.level;
    updates[RewardLedgerRepository.expKey] = progress.exp;
    // 장부가 없던 기기도 누적을 적어야 다음 정산이 예전 눈금으로 읽지 않는다.
    final ledger = box.get(RewardLedgerRepository.ledgerKey) as Map?;
    updates[RewardLedgerRepository.ledgerKey] = {
      ...?ledger,
      // 서버는 최고 레벨 위의 누적은 모른다.
      'totalExp': progress.level == 5
          ? max(total, ledger?['totalExp'] as int? ?? 0)
          : total,
    };
  }
  if (server['streak'] case final int streak when streak > 0) {
    updates['current_streak'] = streak;
    updates['last_success_date'] = server['lastSuccessDate'];
  }
  await box.putAll(updates);
}

/// 아직 서버에 보내지 못한 구매에 [itemId]를 더한 목록. 젬을 빼는 쓰기와 함께
/// 저장한다.
List<Map<String, String>> queuedPurchases(Box<dynamic> box, String itemId) => [
      ..._pending(box),
      {
        'opId': '${DateTime.now().microsecondsSinceEpoch}-$itemId',
        'itemId': itemId,
      },
    ];

/// 밀린 구매를 산 순서대로 보낸다. 같은 구매는 같은 op_id로 다시 보내서 젬이
/// 두 번 빠지지 않는다.
///
/// 오프라인에서 번 젬은 아직 서버에 없으므로, 기기의 젬에 밀린 구매의 값을
/// 더해 먼저 올리고 구매를 보낸 뒤 기기의 젬을 다시 올린다. 보낸 구매는 그
/// 마지막 올리기까지 끝나야 줄에서 빼서, 중간에 끊기면 처음부터 다시 한다.
///
/// 그래도 서버의 젬이 모자라면(다른 기기가 그사이 쓴 때) 산 물건은 그대로
/// 두고 서버의 잔액을 저장해 돌려준다.
Future<int?> flushPurchases(Box<dynamic> box, ItemCall call) async {
  // 서버 기록을 읽기 전의 젬은 기기에서 번 몫뿐이라 서버에 덮어쓰지 않는다.
  if (isServerProfileUnread(box) || box.get(progressLedgerKey) == true) {
    return null;
  }
  List<Map<String, String>> waiting() =>
      _pending(box).where(_isPurchase).toList();
  int gems() => box.get(AvatarShopRepository.gemsKey, defaultValue: 0) as int;
  Future<void> upload(int value) => call('update_my_profile', {
        'p_updates': {'gems': value},
      });
  Future<void> remove(Set<String?> opIds) => box.put(
        pendingPurchasesKey,
        _pending(box).where((entry) => !opIds.contains(entry['opId'])).toList(),
      );

  int? serverGems;
  while (waiting().isNotEmpty) {
    final batch = waiting();
    var held = gems();
    await upload(
        batch.fold(gems(), (total, entry) => total + _price(entry['itemId']!)));
    final sent = <String?>{};
    for (final next in batch) {
      Map<dynamic, dynamic>? result;
      try {
        result = await call('buy_item', {
          'p_op_id': next['opId'],
          'p_item_id': next['itemId'],
        }) as Map;
      } on SocialException catch (error) {
        if (error.code == 'not_supported') {
          // 함수가 없는 서버에서는 기기에만 두고, 다음에 keep_items로 올린다.
          await upload(gems());
          await remove({for (final entry in waiting()) entry['opId']});
          return serverGems;
        }
        // 서버가 모르는 물건은 다시 보내도 같아서 줄에서 뺀다.
        if (error.code != 'unknown_item') rethrow;
      }
      if (result?['status'] == 'insufficient_gems') {
        serverGems = result!['gems'] as int;
        // 보내는 동안 번 젬은 서버가 아직 모른다.
        final earned = max(0, gems() - held);
        held = serverGems;
        await box.put(AvatarShopRepository.gemsKey, serverGems + earned);
        await remove({next['opId']});
      } else {
        sent.add(next['opId']);
      }
    }
    await upload(gems());
    await remove(sent);
  }
  return serverGems;
}

int _price(String itemId) =>
    AvatarCatalog.find(itemId)?.price ?? GardenEngine.themePrice(itemId);

/// 계정에 남은 물건을 기기의 것과 합친다. 기기의 것은 지우지 않는다.
///
/// 기기에서 가진 목록은 이 기능 전에 산 것을 위해 한 번만 올린다.
Future<void> restoreOwnedItems(Box<dynamic> box, ItemCall call) async {
  await flushPurchases(box, call);
  List<String> strings(String key) =>
      (box.get(key, defaultValue: const []) as Iterable)
          .whereType<String>()
          .toList();

  final kept = box.get(keptItemsKey) == true;
  final List<dynamic> items;
  try {
    final waiting = {for (final entry in _pending(box)) entry['itemId']};
    items = await call('keep_items', {
      'p_items': [
        if (!kept)
          for (final id in [
            ...strings(AvatarShopRepository.ownedItemsKey),
            ...strings(unlockedThemesKey),
          ])
            if (id != 'default' && !waiting.contains(id)) id,
      ],
    }) as List;
  } on SocialException catch (error) {
    if (error.code == 'not_supported') return;
    rethrow;
  }

  final restored = items.cast<String>();
  final themes = strings(unlockedThemesKey);
  await box.putAll({
    keptItemsKey: true,
    AvatarShopRepository.ownedItemsKey: {
      ...strings(AvatarShopRepository.ownedItemsKey),
      ...restored.where((id) => AvatarCatalog.find(id) != null),
    }.toList(),
    unlockedThemesKey: {
      if (themes.isEmpty) 'default',
      ...themes,
      ...restored.where(GardenEngine.themePrices.containsKey),
    }.toList(),
  });
}
