import 'dart:collection';

import 'package:hive/hive.dart';
import 'package:moldo/garden/avatar_catalog.dart';

enum AvatarShopActionStatus {
  purchased,
  equipped,
  unequipped,
  insufficientGems,
}

final class AvatarShopState {
  AvatarShopState({
    required this.gems,
    required Set<String> ownedItemIds,
    required Map<AvatarDecorationSlot, String> equipped,
    required this.hasAllAccess,
  })  : ownedItemIds = UnmodifiableSetView(ownedItemIds),
        equipped = UnmodifiableMapView(equipped);

  final int gems;
  final Set<String> ownedItemIds;
  final Map<AvatarDecorationSlot, String> equipped;
  final bool hasAllAccess;

  bool owns(String itemId) => hasAllAccess || ownedItemIds.contains(itemId);
}

final class AvatarShopActionResult {
  const AvatarShopActionResult({
    required this.status,
    required this.state,
  });

  final AvatarShopActionStatus status;
  final AvatarShopState state;
}

typedef AvatarGemSync = Future<void> Function(int gems);

final class AvatarGemSyncQueue {
  Future<void> _tail = Future<void>.value();

  Future<void> enqueue(int gems, AvatarGemSync sync) {
    final next = _tail.then((_) => sync(gems));
    _tail = next.then<void>((_) {}, onError: (_, __) {});
    return next;
  }
}

final class AvatarShopRepository {
  static const gemsKey = 'moldo_gems';
  static const ownedItemsKey = 'avatar_owned_items_v1';
  static const equippedItemsKey = 'avatar_equipped_items_v1';
  static const pendingGemSyncKey = 'avatar_pending_gem_sync_v1';

  Future<void> _tail = Future.value();

  AvatarShopState readState(
    Box<dynamic> box, {
    required bool hasAllAccess,
  }) {
    final rawOwned = box.get(ownedItemsKey, defaultValue: const <String>[]);
    final owned = rawOwned is Iterable
        ? rawOwned
            .whereType<String>()
            .where((id) => AvatarCatalog.find(id) != null)
            .toSet()
        : <String>{};
    final equipped = <AvatarDecorationSlot, String>{};
    final rawEquipped = box.get(
      equippedItemsKey,
      defaultValue: const <String, String>{},
    );
    if (rawEquipped is Map) {
      for (final entry in rawEquipped.entries) {
        if (entry.key is! String || entry.value is! String) continue;
        final slot = AvatarDecorationSlot.values
            .where((candidate) => candidate.storageKey == entry.key)
            .firstOrNull;
        final item = AvatarCatalog.find(entry.value as String);
        if (slot == null ||
            item == null ||
            item.slot != slot ||
            !hasAllAccess && !owned.contains(item.id)) {
          continue;
        }
        equipped[slot] = item.id;
      }
    }
    return AvatarShopState(
      gems: box.get(gemsKey, defaultValue: 0) as int,
      ownedItemIds: owned,
      equipped: equipped,
      hasAllAccess: hasAllAccess,
    );
  }

  Future<AvatarShopActionResult> purchaseOrEquip({
    required Box<dynamic> box,
    required String itemId,
    required bool hasAllAccess,
  }) {
    return _serialize(
      () => _purchaseOrEquip(
        box: box,
        itemId: itemId,
        hasAllAccess: hasAllAccess,
      ),
    );
  }

  Future<AvatarShopActionResult> unequip({
    required Box<dynamic> box,
    required AvatarDecorationSlot slot,
    required bool hasAllAccess,
  }) {
    return _serialize(() async {
      final state = readState(box, hasAllAccess: hasAllAccess);
      final equipped = Map<AvatarDecorationSlot, String>.from(state.equipped)
        ..remove(slot);
      await box.put(equippedItemsKey, _encodeEquipped(equipped));
      return AvatarShopActionResult(
        status: AvatarShopActionStatus.unequipped,
        state: readState(box, hasAllAccess: hasAllAccess),
      );
    });
  }

  int? pendingGemSync(Box<dynamic> box) {
    final value = box.get(pendingGemSyncKey);
    return value is int ? value : null;
  }

  Future<void> markGemsSynced({
    required Box<dynamic> box,
    required int gems,
  }) async {
    if (pendingGemSync(box) == gems) {
      await box.delete(pendingGemSyncKey);
    }
  }

  Future<AvatarShopActionResult> _purchaseOrEquip({
    required Box<dynamic> box,
    required String itemId,
    required bool hasAllAccess,
  }) async {
    final item = AvatarCatalog.find(itemId);
    if (item == null) {
      throw ArgumentError.value(itemId, 'itemId', 'Unknown avatar item');
    }
    final state = readState(box, hasAllAccess: hasAllAccess);
    final isOwned = state.owns(item.id);
    if (!isOwned && state.gems < item.price) {
      return AvatarShopActionResult(
        status: AvatarShopActionStatus.insufficientGems,
        state: state,
      );
    }

    final owned = Set<String>.from(state.ownedItemIds);
    var gems = state.gems;
    var status = AvatarShopActionStatus.equipped;
    if (!isOwned) {
      owned.add(item.id);
      gems -= item.price;
      status = AvatarShopActionStatus.purchased;
    }
    final equipped = Map<AvatarDecorationSlot, String>.from(state.equipped)
      ..[item.slot] = item.id;
    final updates = <String, dynamic>{
      gemsKey: gems,
      ownedItemsKey: owned.toList(growable: false),
      equippedItemsKey: _encodeEquipped(equipped),
    };
    if (status == AvatarShopActionStatus.purchased) {
      updates[pendingGemSyncKey] = gems;
    }
    await box.putAll(updates);
    return AvatarShopActionResult(
      status: status,
      state: readState(box, hasAllAccess: hasAllAccess),
    );
  }

  Future<AvatarShopActionResult> _serialize(
    Future<AvatarShopActionResult> Function() operation,
  ) {
    late AvatarShopActionResult result;
    final next = _tail.then((_) async {
      result = await operation();
    });
    _tail = next.then<void>((_) {}, onError: (_, __) {});
    return next.then((_) => result);
  }

  Map<String, String> _encodeEquipped(
    Map<AvatarDecorationSlot, String> equipped,
  ) =>
      {
        for (final entry in equipped.entries) entry.key.storageKey: entry.value,
      };
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
