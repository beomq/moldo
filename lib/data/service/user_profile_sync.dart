import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';

final class ResolvedUserProfile {
  const ResolvedUserProfile({
    required this.nickname,
    required this.avatarLevel,
    required this.equippedAvatarItems,
  });

  final String nickname;
  final int avatarLevel;
  final Map<String, String> equippedAvatarItems;
}

Future<ResolvedUserProfile> resolveUserProfile({
  required Box<dynamic> box,
  String? socialNickname,
  Map<String, dynamic>? serverProfile,
}) async {
  final localNickname = _nonEmpty(box.get('nickname'));
  final serverNickname = _nonEmpty(serverProfile?['nickname']);
  final nickname =
      localNickname ?? serverNickname ?? _nonEmpty(socialNickname) ?? '몰두 사용자';

  final hasLocalEquipment = box.containsKey(
    AvatarShopRepository.equippedItemsKey,
  );
  final equipped = AvatarCatalog.decodeEquipped(
    hasLocalEquipment
        ? box.get(AvatarShopRepository.equippedItemsKey)
        : serverProfile?['equippedAvatarItems'],
  );

  final localLevel = box.containsKey('garden_level')
      ? box.get('garden_level')
      : serverProfile?['avatarLevel'] ?? serverProfile?['level'];
  final avatarLevel =
      localLevel is num && localLevel >= 1 ? localLevel.toInt() : 1;
  final encodedEquipment = AvatarCatalog.encodeEquipped(equipped);
  final updates = <String, dynamic>{
    'nickname': nickname,
    'garden_level': avatarLevel,
    AvatarShopRepository.equippedItemsKey: encodedEquipment,
  };
  if (!hasLocalEquipment && equipped.isNotEmpty) {
    final rawOwned = box.get(
      AvatarShopRepository.ownedItemsKey,
      defaultValue: const <String>[],
    );
    final owned = rawOwned is Iterable
        ? rawOwned.whereType<String>().toSet()
        : <String>{};
    owned.addAll(equipped.values);
    updates[AvatarShopRepository.ownedItemsKey] = owned.toList(growable: false);
  }

  await box.putAll(updates);
  return ResolvedUserProfile(
    nickname: nickname,
    avatarLevel: avatarLevel,
    equippedAvatarItems: encodedEquipment,
  );
}

Future<ResolvedUserProfile> synchronizeUserProfile({
  required User user,
  String? socialNickname,
  SocialService? socialService,
}) async {
  final box = await Hive.openBox<dynamic>('settings_${user.uid}');
  return synchronizeUserProfileData(
    box: box,
    uid: user.uid,
    socialNickname: socialNickname ?? user.displayName,
    currentDisplayName: user.displayName,
    updateDisplayName: user.updateDisplayName,
    socialService: socialService ?? SocialServiceFactory.create(),
  );
}

@visibleForTesting
Future<ResolvedUserProfile> synchronizeUserProfileData({
  required Box<dynamic> box,
  required String uid,
  required String? socialNickname,
  required String? currentDisplayName,
  required Future<void> Function(String?) updateDisplayName,
  required SocialService socialService,
}) async {
  late final Map<String, dynamic>? serverProfile;
  try {
    serverProfile = await socialService.getUserProfile(uid);
  } on Object catch (error) {
    debugPrint('[ProfileSync] 서버 프로필 조회 실패: $error');
    rethrow;
  }
  final profile = await resolveUserProfile(
    box: box,
    socialNickname: socialNickname,
    serverProfile: serverProfile,
  );
  if (currentDisplayName != profile.nickname) {
    await updateDisplayName(profile.nickname);
  }
  try {
    await socialService.updateUserProfile(
      uid,
      nickname: profile.nickname,
      level: profile.avatarLevel,
      equippedAvatarItems: profile.equippedAvatarItems,
    );
  } on Object catch (error) {
    debugPrint('[ProfileSync] 서버 프로필 반영 보류: $error');
  }
  return profile;
}

String? _nonEmpty(dynamic value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
