import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/item_sync.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/garden/garden_engine.dart';

void main() {
  late Box<dynamic> box;
  var opened = 0;

  setUp(() async {
    box = await Hive.openBox<dynamic>('items_${opened++}', bytes: Uint8List(0));
    await box.put(AvatarShopRepository.gemsKey, 1000);
  });

  Future<void> buy(String itemId) => AvatarShopRepository()
      .purchaseOrEquip(box: box, itemId: itemId, hasAllAccess: false);

  Future<void> earnAndBuyOffline(List<String> itemIds) async {
    // 서버 100, 기기는 오프라인에서 500을 벌어 600.
    await box.put(AvatarShopRepository.gemsKey, 600);
    for (final itemId in itemIds) {
      await buy(itemId);
    }
  }

  test('오프라인에서 번 젬으로 산 것은 젬을 잃지 않고 계정에 남는다', () async {
    final server = _Server(gems: 100);
    await earnAndBuyOffline(['head_beanie']);

    await flushPurchases(box, server.call);

    expect(box.get(AvatarShopRepository.gemsKey), 400);
    expect(server.gems, 400);
    expect(server.items, {'head_beanie'});
    expect(box.get(pendingPurchasesKey), isEmpty);
  });

  test('구매의 응답을 잃고 다시 보내도 젬은 한 번만 빠진다', () async {
    final server = _Server(gems: 100)..loseNextResponse = true;
    await earnAndBuyOffline(['head_beanie']);

    await expectLater(flushPurchases(box, server.call), throwsException);
    await flushPurchases(box, server.call);

    expect(box.get(AvatarShopRepository.gemsKey), 400);
    expect(server.gems, 400);
    expect(server.attempts, hasLength(2));
    expect(server.attempts.toSet(), hasLength(1));
  });

  test('밀린 구매가 둘이면 산 순서대로 보내고 잔액이 맞는다', () async {
    final server = _Server(gems: 100);
    await earnAndBuyOffline(['head_beanie', 'face_blush']);

    await flushPurchases(box, server.call);

    expect(server.bought, ['head_beanie', 'face_blush']);
    expect((box.get(AvatarShopRepository.gemsKey), server.gems), (300, 300));
  });

  test('로그인할 때의 길에서도 번 젬을 잃지 않는다', () async {
    final server = _Server(gems: 100);
    await earnAndBuyOffline(['head_beanie']);

    await restoreOwnedItems(box, server.call);

    expect((box.get(AvatarShopRepository.gemsKey), server.gems), (400, 400));
    expect(server.items, {'head_beanie'});
  });

  test('서버 기록을 읽기 전에는 서버의 젬을 건드리지 않고 줄에 둔다', () async {
    final server = _Server(gems: 900);
    await box.put(serverProfileUnreadKey, <String, int>{});
    await buy('head_beanie');

    await flushPurchases(box, server.call);

    expect(server.gems, 900);
    expect(box.get(pendingPurchasesKey), hasLength(1));
  });

  test('다른 기기가 그사이 써서 모자라면 산 물건은 두고 서버의 잔액을 따른다', () async {
    final server = _Server(gems: 1000)..spentElsewhere = 20;
    await buy('head_beanie');

    expect(await flushPurchases(box, server.call), 20);

    expect(box.get(AvatarShopRepository.gemsKey), 20);
    expect(box.get(AvatarShopRepository.ownedItemsKey), ['head_beanie']);
    expect(box.get(pendingPurchasesKey), isEmpty);
  });

  test('함수가 아직 없는 서버에서 산 것은 다음에 keep_items로 올라간다', () async {
    final server = _Server()..supported = false;
    await buy('head_beanie');
    await restoreOwnedItems(box, server.call);
    expect(box.get(AvatarShopRepository.gemsKey), 800);
    expect(box.get(keptItemsKey), isNull);

    server.supported = true;
    await restoreOwnedItems(box, server.call);

    expect(server.kept.single, ['head_beanie']);
    expect(server.bought, isEmpty);
  });

  test('가진 것을 한 번만 올리고, 다른 기기의 것은 합쳐서 돌려받는다', () async {
    final server = _Server()..items = {'head_crown', 'forest'};
    await box.put(AvatarShopRepository.ownedItemsKey, ['face_blush']);
    await box.put('unlocked_themes', ['default', 'cyber']);

    await restoreOwnedItems(box, server.call);

    expect(server.kept.single, ['face_blush', 'cyber']);
    expect(box.get(AvatarShopRepository.ownedItemsKey),
        unorderedEquals(['face_blush', 'head_crown']));
    expect(box.get('unlocked_themes'),
        unorderedEquals(['default', 'cyber', 'forest']));
    expect(box.get(AvatarShopRepository.gemsKey), 1000);

    await restoreOwnedItems(box, server.call);
    expect(server.kept.last, isEmpty);
  });

  test('서버의 값 목록은 앱의 목록과 같다', () {
    final sql = File('supabase/migrations/20261226010000_owned_items.sql')
        .readAsStringSync();
    final seeded = {
      for (final match in RegExp(r"\('([a-z_]+)', (\d+)\)").allMatches(sql))
        match[1]!: int.parse(match[2]!),
    };

    expect(seeded, {
      for (final item in AvatarCatalog.items) item.id: item.price,
      for (final theme in GardenEngine.themePrices.entries)
        if (theme.value > 0) theme.key: theme.value,
    });
  });
}

/// 젬, 가진 물건, 처리한 op_id를 서버 함수처럼 지키는 가짜.
class _Server {
  _Server({this.gems = 1000});

  int gems;
  bool supported = true;
  bool loseNextResponse = false;
  int? spentElsewhere;
  Set<String> items = {};
  final _done = <String>{};
  final attempts = <String>[];
  final bought = <String>[];
  final kept = <List<String>>[];

  Future<dynamic> call(String function, Map<String, dynamic> params) async {
    if (function == 'update_my_profile') {
      gems = (params['p_updates'] as Map)['gems'] as int;
      return null;
    }
    if (!supported) throw const SocialException('not_supported', '');
    if (function == 'buy_item') {
      final opId = params['p_op_id'] as String;
      final itemId = params['p_item_id'] as String;
      attempts.add(opId);
      if (spentElsewhere case final left?) gems = left;
      var status = 'bought';
      if (!_done.contains(opId) && !items.contains(itemId)) {
        final price = AvatarCatalog.find(itemId)!.price;
        if (gems < price) {
          status = 'insufficient_gems';
        } else {
          gems -= price;
          items.add(itemId);
          bought.add(itemId);
          _done.add(opId);
        }
      }
      if (loseNextResponse) {
        loseNextResponse = false;
        throw const SocialException('network', '');
      }
      return {'status': status, 'gems': gems, 'items': items.toList()};
    }
    final sent = List<String>.from(params['p_items'] as List);
    kept.add(sent);
    items.addAll(sent);
    return items.toList()..sort();
  }
}
