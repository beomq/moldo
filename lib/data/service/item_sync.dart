import 'dart:math';

import 'package:hive_ce/hive_ce.dart';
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

List<Map<String, String>> _pending(Box<dynamic> box) => [
      for (final entry
          in box.get(pendingPurchasesKey, defaultValue: const []) as List)
        Map<String, String>.from(entry as Map),
    ];

bool _isPurchase(Map<String, String> entry) => entry['itemId'] != null;

/// 번 것을 더한 목록. 잔액을 올리는 쓰기와 함께 저장한다.
List<Map<String, String>> queuedProgress(
  Box<dynamic> box, {
  int gems = 0,
  int exp = 0,
  required String day,
  String? focusDay,
}) =>
    [
      ..._pending(box),
      {
        'opId': '${DateTime.now().microsecondsSinceEpoch}-$day-$gems-$exp',
        'gems': '$gems',
        'exp': '$exp',
        'day': day,
        if (focusDay != null) 'focusDay': focusDay,
      },
    ];

/// 서버가 증감을 받으면 밀린 것을 순서대로 보내고 서버의 값을 기기에 쓴 뒤
/// true를 돌려준다. 아니면 구매만 보내고 false를 돌려주며, 그때는 부르는 쪽이
/// 값을 그대로 올린다.
Future<bool> syncProgress(Box<dynamic> box, ItemCall call) async {
  if (isServerProfileUnread(box)) return false;
  if (box.get(progressLedgerKey) != true) {
    try {
      await call('ack_and_apply_grants', {'p_ids': <int>[]});
    } on SocialException catch (error) {
      if (error.code != 'not_supported') rethrow;
      await flushPurchases(box, call);
      await box.put(
          pendingPurchasesKey, _pending(box).where(_isPurchase).toList());
      return false;
    }
    await _switchToLedger(box, call);
    return true;
  }
  await _importLegacy(box, call);
  await _sendInOrder(box, call);
  return true;
}

/// 장부로 처음 넘어갈 때 한 번, 지금까지의 값을 올려 둔다. 쌓인 증감은 그 값에
/// 이미 들어 있다.
Future<void> _switchToLedger(Box<dynamic> box, ItemCall call) async {
  final counted = {
    for (final entry in _pending(box))
      if (!_isPurchase(entry)) entry['opId'],
  };
  await flushPurchases(box, call);
  await call('update_my_profile', {
    'p_updates': {
      for (final (local, server) in const [
        (AvatarShopRepository.gemsKey, 'gems'),
        (RewardLedgerRepository.expKey, 'exp'),
        (RewardLedgerRepository.levelKey, 'level'),
        ('current_streak', 'streak'),
        ('last_success_date', 'lastSuccessDate'),
      ])
        if (box.get(local) != null) server: box.get(local),
    },
  });
  await box.putAll({
    progressLedgerKey: true,
    pendingPurchasesKey: _pending(box)
        .where((entry) => !counted.contains(entry['opId']))
        .toList(),
  });
  await _importLegacy(box, call);
}

Future<void> _importLegacy(Box<dynamic> box, ItemCall call) async {
  final legacy = box.get(legacyImportKey);
  if (legacy is! Map) return;
  final result = await call('import_legacy_progress', {
    'p_gems': legacy['gems'],
    'p_exp': legacy['exp'],
    'p_level': legacy['level'],
    'p_streak': legacy['streak'],
    'p_last_day': legacy['lastSuccessDate'],
  }) as Map;
  await followServer(box, result);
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
    final ledger = box.get(RewardLedgerRepository.ledgerKey);
    if (ledger is Map) {
      updates[RewardLedgerRepository.ledgerKey] = {
        ...ledger,
        'totalExp': total,
      };
    }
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
        await box.put(AvatarShopRepository.gemsKey, serverGems);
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
