import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/item_sync.dart';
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

  test('오프라인에서 산 것은 줄에 남아 같은 op_id로 순서대로 다시 간다', () async {
    final server = _Server();
    await buy('head_beanie');
    await buy('face_blush');

    server.offline = true;
    await expectLater(flushPurchases(box, server.call), throwsException);
    server.offline = false;
    await flushPurchases(box, server.call);

    expect(server.bought.map((call) => call.$2), ['head_beanie', 'face_blush']);
    expect(server.attempts.first, server.attempts[1]);
    expect(box.get(pendingPurchasesKey), isEmpty);
  });

  test('서버의 젬이 모자라면 산 물건은 두고 서버의 잔액을 따른다', () async {
    final server = _Server(insufficientWith: 20);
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

class _Server {
  _Server({this.insufficientWith});

  final int? insufficientWith;
  bool offline = false;
  bool supported = true;
  Set<String> items = {};
  final attempts = <String>[];
  final bought = <(String, String)>[];
  final kept = <List<String>>[];

  Future<dynamic> call(String function, Map<String, dynamic> params) async {
    if (!supported) throw const SocialException('not_supported', '');
    if (function == 'buy_item') {
      attempts.add(params['p_op_id'] as String);
      if (offline) throw const SocialException('network', '');
      if (insufficientWith case final gems?) {
        return {'status': 'insufficient_gems', 'gems': gems, 'items': []};
      }
      bought.add((params['p_op_id'] as String, params['p_item_id'] as String));
      return {'status': 'bought', 'gems': 0, 'items': []};
    }
    final sent = List<String>.from(params['p_items'] as List);
    kept.add(sent);
    items.addAll(sent);
    return items.toList()..sort();
  }
}
