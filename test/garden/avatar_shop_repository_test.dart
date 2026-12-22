import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/admin_access.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> box;
  late AvatarShopRepository repository;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('avatar_shop_test_');
    Hive.init(tempDirectory.path);
    box = await Hive.openBox<dynamic>('settings');
    repository = AvatarShopRepository();
  });

  tearDown(() async {
    await box.close();
    await tempDirectory.delete(recursive: true);
  });

  test('일반 사용자는 장식을 구매하면 젬이 한 번 차감되고 즉시 장착된다', () async {
    await box.put(AvatarShopRepository.gemsKey, 500);

    final result = await repository.purchaseOrEquip(
      box: box,
      itemId: 'head_beanie',
      hasAllAccess: false,
    );

    expect(result.status, AvatarShopActionStatus.purchased);
    expect(result.state.gems, 300);
    expect(result.state.owns('head_beanie'), isTrue);
    expect(
      result.state.equipped[AvatarDecorationSlot.head],
      'head_beanie',
    );

    final replay = await repository.purchaseOrEquip(
      box: box,
      itemId: 'head_beanie',
      hasAllAccess: false,
    );
    expect(replay.status, AvatarShopActionStatus.equipped);
    expect(replay.state.gems, 300);
  });

  test('젬이 부족하면 잔액과 소유 장식을 변경하지 않는다', () async {
    await box.put(AvatarShopRepository.gemsKey, 100);

    final result = await repository.purchaseOrEquip(
      box: box,
      itemId: 'back_wings',
      hasAllAccess: false,
    );

    expect(result.status, AvatarShopActionStatus.insufficientGems);
    expect(result.state.gems, 100);
    expect(result.state.owns('back_wings'), isFalse);
    expect(result.state.equipped, isEmpty);
  });

  test('같은 슬롯은 마지막 장식으로 교체하고 다른 슬롯은 함께 유지한다', () async {
    await box.put(
      AvatarShopRepository.ownedItemsKey,
      <String>['head_beanie', 'head_crown', 'face_glasses'],
    );

    await repository.purchaseOrEquip(
      box: box,
      itemId: 'head_beanie',
      hasAllAccess: false,
    );
    await repository.purchaseOrEquip(
      box: box,
      itemId: 'face_glasses',
      hasAllAccess: false,
    );
    final result = await repository.purchaseOrEquip(
      box: box,
      itemId: 'head_crown',
      hasAllAccess: false,
    );

    expect(
      result.state.equipped[AvatarDecorationSlot.head],
      'head_crown',
    );
    expect(
      result.state.equipped[AvatarDecorationSlot.face],
      'face_glasses',
    );
  });

  test('관리자는 모든 장식을 젬 차감과 구매 없이 장착한다', () async {
    await box.put(AvatarShopRepository.gemsKey, 0);

    final result = await repository.purchaseOrEquip(
      box: box,
      itemId: 'back_wings',
      hasAllAccess: true,
    );

    expect(result.status, AvatarShopActionStatus.equipped);
    expect(result.state.gems, 0);
    expect(result.state.owns('back_wings'), isTrue);
    expect(
      box.get(AvatarShopRepository.ownedItemsKey, defaultValue: <String>[]),
      isEmpty,
    );
    expect(
      result.state.equipped[AvatarDecorationSlot.back],
      'back_wings',
    );
  });

  test('관리자 custom claim은 bool true만 허용한다', () {
    expect(hasAdminAvatarAccess(<String, dynamic>{'admin': true}), isTrue);
    expect(hasAdminAvatarAccess(<String, dynamic>{'admin': false}), isFalse);
    expect(hasAdminAvatarAccess(<String, dynamic>{'admin': 'true'}), isFalse);
    expect(hasAdminAvatarAccess(null), isFalse);
  });

  test('구매 젬 동기화는 성공 확인 전까지 pending 상태로 남는다', () async {
    await box.put(AvatarShopRepository.gemsKey, 500);

    await repository.purchaseOrEquip(
      box: box,
      itemId: 'head_beanie',
      hasAllAccess: false,
    );

    expect(repository.pendingGemSync(box), 300);
    await repository.markGemsSynced(box: box, gems: 300);
    expect(repository.pendingGemSync(box), isNull);
  });

  test('이전 동기화 완료가 더 최신 pending 값을 지우지 않는다', () async {
    await box.put(AvatarShopRepository.gemsKey, 500);
    await repository.purchaseOrEquip(
      box: box,
      itemId: 'head_beanie',
      hasAllAccess: false,
    );
    await repository.purchaseOrEquip(
      box: box,
      itemId: 'neck_bowtie',
      hasAllAccess: false,
    );

    expect(repository.pendingGemSync(box), 100);
    await repository.markGemsSynced(box: box, gems: 300);
    expect(repository.pendingGemSync(box), 100);
  });

  test('젬 동기화 큐는 이전 요청 완료 후 최신 잔액을 전송한다', () async {
    final queue = AvatarGemSyncQueue();
    final firstStarted = Completer<void>();
    final firstRelease = Completer<void>();
    final secondStarted = Completer<void>();
    final secondRelease = Completer<void>();
    final sentGems = <int>[];

    final first = queue.enqueue(300, (gems) {
      sentGems.add(gems);
      firstStarted.complete();
      return firstRelease.future;
    });
    await firstStarted.future;

    final second = queue.enqueue(100, (gems) {
      sentGems.add(gems);
      secondStarted.complete();
      return secondRelease.future;
    });
    expect(sentGems, <int>[300]);

    firstRelease.complete();
    await secondStarted.future;
    expect(sentGems, <int>[300, 100]);

    secondRelease.complete();
    await Future.wait(<Future<void>>[first, second]);
  });

  test('장식 카탈로그는 고유한 14개 항목과 네 슬롯을 제공한다', () {
    expect(AvatarCatalog.items, hasLength(14));
    expect(
      AvatarCatalog.items.map((item) => item.id).toSet(),
      hasLength(14),
    );
    expect(
      AvatarCatalog.items.map((item) => item.slot).toSet(),
      AvatarDecorationSlot.values.toSet(),
    );
  });

  test('저장된 장착 ID는 재시작 후에도 유효한 슬롯만 복원한다', () async {
    await box.put(AvatarShopRepository.equippedItemsKey, <String, String>{
      'head': 'head_crown',
      'face': 'missing_item',
      'unknown_slot': 'neck_scarf',
    });

    expect(repository.readEquipped(box), {
      AvatarDecorationSlot.head: 'head_crown',
    });
  });
}
