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
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';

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

  Future<void> earn(int earned) => box.putAll({
        AvatarShopRepository.gemsKey:
            (box.get(AvatarShopRepository.gemsKey) as int) + earned,
        pendingPurchasesKey:
            queuedProgress(box, gems: earned, exp: 10, day: '2026-12-26'),
      });

  group('서버가 증감을 받으면', () {
    late _Server server;

    setUp(() async {
      server = _Server(gems: 100)..ledger = true;
      await box.put(progressLedgerKey, true);
      await box.put(AvatarShopRepository.gemsKey, 100);
    });

    test('다른 기기에서 번 것을 덮지 않고 번 만큼 더한다', () async {
      await earn(50);
      server.gems = 900; // 그사이 다른 기기가 벌었다

      expect(await syncProgress(box, server.call), isTrue);

      expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (950, 950));
    });

    test('응답을 잃고 다시 보내도 한 번만 더한다', () async {
      await earn(50);
      server.loseNextResponse = true;

      await expectLater(syncProgress(box, server.call), throwsException);
      await syncProgress(box, server.call);

      expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (150, 150));
    });

    test('번 것과 산 것을 일어난 순서대로 보낸다', () async {
      await earn(500);
      await buy('head_beanie');
      await earn(5);

      await syncProgress(box, server.call);

      expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (405, 405));
      expect(server.items, {'head_beanie'});
    });

    test('최고 레벨에서 더 모은 누적 경험치는 서버 값으로 줄이지 않는다', () async {
      await box.put(RewardLedgerRepository.ledgerKey, {'totalExp': 9000});
      server.level = 5;
      await earn(50);

      await syncProgress(box, server.call);

      final ledger = box.get(RewardLedgerRepository.ledgerKey) as Map;
      expect(ledger['totalExp'], 9000);
    });

    test('보내는 동안 못 간 것은 기기의 잔액에 남는다', () async {
      await earn(50);
      server.offline = true;

      await expectLater(syncProgress(box, server.call), throwsException);

      expect(box.get(AvatarShopRepository.gemsKey), 150);
      expect(box.get(pendingPurchasesKey), hasLength(1));
    });
  });

  test('처음 장부로 넘어갈 때는 지금 값을 한 번 올리고 쌓인 증감은 다시 보내지 않는다', () async {
    final server = _Server(gems: 100)..ledger = true;
    await box.put(AvatarShopRepository.gemsKey, 100);
    await earn(50);

    await syncProgress(box, server.call);
    await syncProgress(box, server.call);

    expect(server.gems, 150);
    expect(server.progress, isEmpty);
    expect(box.get(progressLedgerKey), isTrue);
  });

  test('이미 장부를 쓰는 계정에 둘째 기기가 붙으면 옛 값을 올리지 않고 새로 번 것만 보낸다', () async {
    final server = _Server(gems: 600)
      ..ledger = true
      ..startedBy = 'other-device';
    await box.put(AvatarShopRepository.gemsKey, 500);
    await earn(30);

    await syncProgress(box, server.call);

    expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (630, 630));
  });

  test('장부로 넘어가는 동안 번 것은 한 번만 더한다', () async {
    final server = _Server(gems: 100)..ledger = true;
    await box.put(AvatarShopRepository.gemsKey, 100);
    server.whileStarting = () => earn(50);

    await syncProgress(box, server.call);

    expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (150, 150));
  });

  test('장부 시작의 응답을 잃고 다시 해도 쌓인 증감을 두 번 더하지 않는다', () async {
    final server = _Server(gems: 100)..ledger = true;
    await box.put(AvatarShopRepository.gemsKey, 100);
    await earn(50);
    var lost = true;
    server.whileStarting = () async {
      if (lost) {
        lost = false;
        throw const SocialException('network', '');
      }
    };

    await expectLater(syncProgress(box, server.call), throwsException);
    await syncProgress(box, server.call);

    expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (150, 150));
    expect(server.progress, isEmpty);
  });

  test('옛 눈금의 경험치는 앱의 환산을 거쳐 올린다', () async {
    final server = _Server(gems: 100)..ledger = true;
    await box.putAll({'garden_level': 2, 'garden_exp': 200});

    await syncProgress(box, server.call);

    // 옛 2레벨 200/250은 지금 눈금으로 누적 1032, 2레벨 672다.
    expect((server.level, server.exp), (2, 672));
  });

  test('젬 부족 답을 받아도 보내는 동안 번 젬은 남는다', () async {
    final server = _Server(gems: 1000)..spentElsewhere = 20;
    await buy('head_beanie');
    server.whileBuying = () => box.put(AvatarShopRepository.gemsKey,
        (box.get(AvatarShopRepository.gemsKey) as int) + 30);

    await flushPurchases(box, server.call);

    expect(box.get(AvatarShopRepository.gemsKey), 50);
  });

  test('장부가 없던 기기도 서버를 따를 때 누적 경험치를 함께 적는다', () async {
    final server = _Server(gems: 100)
      ..ledger = true
      ..level = 2
      ..exp = 200;
    await box.put(progressLedgerKey, true);
    await earn(0);

    await syncProgress(box, server.call);

    final ledger = box.get(RewardLedgerRepository.ledgerKey) as Map?;
    expect(ledger?['totalExp'], 360 + 210);
  });

  group('쓰는 도중 앱이 꺼졌다가 다시 켜져도', () {
    late Directory dir;
    late File file;
    late _Server server;

    Future<Box<dynamic>> open() =>
        Hive.openBox<dynamic>('torn', path: dir.path);

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('torn_');
      file = File('${dir.path}/torn.hive');
      server = _Server(gems: 100)..ledger = true;
    });

    tearDown(() async {
      await Hive.box<dynamic>('torn').close();
      await dir.delete(recursive: true);
    });

    // [act]가 남긴 파일을 [from]부터 모든 길이로 잘라, 다시 켠 뒤를 확인한다.
    Future<void> everyCut(
      Future<void> Function(Box<dynamic> box) act,
      Future<void> Function(Box<dynamic> box, int cut) restart, {
      int Function()? from,
    }) async {
      var box = await open();
      await box.close();
      final start = file.lengthSync();
      final before = server.snapshot();
      box = await open();
      await act(box);
      await box.close();
      final written = file.readAsBytesSync();
      final after = server.snapshot();
      for (var cut = from?.call() ?? start; cut <= written.length; cut++) {
        // 서버에 닿은 요청이 있었을 수 있는 경우는 그 상태에서 다시 시작한다.
        server.restore(from == null ? before : after);
        file.writeAsBytesSync(written.sublist(0, cut));
        box = await open();
        await restart(box, cut);
        await box.close();
      }
      await open();
    }

    test('장부로 처음 넘어가며 쌓인 증감을 두 번 더하지 않는다', () async {
      final box = await open();
      await box.put(AvatarShopRepository.gemsKey, 100);
      await box.putAll({
        AvatarShopRepository.gemsKey: 102,
        pendingPurchasesKey:
            queuedProgress(box, gems: 2, exp: 0, day: '2026-12-26'),
      });
      await box.close();
      var sent = 0;
      server.whileStarting = () async => sent = file.lengthSync();

      await everyCut(
        (box) => syncProgress(box, server.call),
        (box, cut) async {
          await syncProgress(box, server.call);
          expect(
              (server.gems, box.get(AvatarShopRepository.gemsKey)), (102, 102),
              reason: '$cut바이트');
        },
        from: () => sent,
      );
    });

    test('정산한 보상은 한 번 보낸다', () async {
      const input = RewardSettlementInput(
        rewardDay: '2026-12-26',
        settlementId: 'session-1',
        cumulativeUserFocusSeconds: 3600,
        goals: [
          GoalRewardInput(
              identity: 'default', targetSeconds: 3600, focusedSeconds: 3600),
        ],
        legacyLevel: 1,
        legacyExp: 0,
      );
      final box = await open();
      await box
          .putAll({progressLedgerKey: true, AvatarShopRepository.gemsKey: 100});
      await box.close();
      Future<void> settle(Box<dynamic> box) =>
          RewardLedgerRepository().settle(box: box, input: input);

      await everyCut(settle, (box, cut) async {
        await settle(box); // 복구한 세션이 같은 정산을 다시 한다.
        await syncProgress(box, server.call);
        expect((server.gems, box.get(AvatarShopRepository.gemsKey)), (200, 200),
            reason: '$cut바이트');
      });
    });

    test('산 물건이 기기에 남았다면 서버에서도 젬이 빠진다', () async {
      final box = await open();
      await box.putAll(
          {progressLedgerKey: true, AvatarShopRepository.gemsKey: 1000});
      await box.close();
      server.gems = 1000;

      await everyCut(
        (box) => AvatarShopRepository().purchaseOrEquip(
            box: box, itemId: 'head_beanie', hasAllAccess: false),
        (box, cut) async {
          await syncProgress(box, server.call);
          final owned = box.get(AvatarShopRepository.ownedItemsKey) as List?;
          if (owned?.contains('head_beanie') ?? false) {
            expect(server.gems, 800, reason: '$cut바이트');
          }
        },
      );
    });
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

  bool ledger = false;
  bool offline = false;
  int exp = 0;
  int level = 1;
  final progress = <String>{};
  String? startedBy;
  Future<void> Function()? whileStarting;
  Future<void> Function()? whileBuying;

  Object snapshot() =>
      (gems, exp, level, startedBy, {...progress}, {..._done}, {...items});

  void restore(Object saved) {
    final (g, e, l, started, ops, done, owned) = saved as (
      int,
      int,
      int,
      String?,
      Set<String>,
      Set<String>,
      Set<String>
    );
    gems = g;
    exp = e;
    level = l;
    startedBy = started;
    progress
      ..clear()
      ..addAll(ops);
    _done
      ..clear()
      ..addAll(done);
    items = {...owned};
  }

  Map<String, dynamic> get profile =>
      {'gems': gems, 'exp': exp, 'level': level, 'streak': 0};

  Future<dynamic> call(String function, Map<String, dynamic> params) async {
    if (offline) throw const SocialException('network', '');
    if (function == 'start_progress_ledger') {
      if (!ledger) throw const SocialException('not_supported', '');
      final opId = params['p_op_id'] as String;
      if (startedBy == null) {
        startedBy = opId;
        gems = params['p_gems'] as int;
        level = params['p_level'] as int;
        exp = params['p_exp'] as int;
      }
      await whileStarting?.call();
      return {...profile, 'first': startedBy == opId};
    }
    if (function == 'apply_progress') {
      if (progress.add(params['p_op_id'] as String)) {
        gems += params['p_gems'] as int;
        exp += params['p_exp'] as int;
      }
      if (loseNextResponse) {
        loseNextResponse = false;
        throw const SocialException('network', '');
      }
      return profile;
    }
    if (function == 'update_my_profile') {
      gems = (params['p_updates'] as Map)['gems'] as int;
      return null;
    }
    if (!supported) throw const SocialException('not_supported', '');
    if (function == 'buy_item') {
      final opId = params['p_op_id'] as String;
      final itemId = params['p_item_id'] as String;
      attempts.add(opId);
      await whileBuying?.call();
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
