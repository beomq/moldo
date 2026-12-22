import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/current_user.dart';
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
  // 이름을 받지 못한 채 가입하면 서버에는 기본 닉네임이 저장돼 있다.
  final storedNickname = _nonEmpty(serverProfile?['nickname']);
  final serverNickname =
      storedNickname == defaultNickname ? null : storedNickname;
  final nickname = localNickname ??
      serverNickname ??
      _nonEmpty(socialNickname) ??
      defaultNickname;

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
  // 새 기기에서 로그인하면 서버에 저장된 진행 상황을 이어받는다.
  for (final (localKey, serverKey) in const [
    ('moldo_gems', 'gems'),
    ('garden_exp', 'exp'),
    ('current_streak', 'streak'),
    ('last_success_date', 'lastSuccessDate'),
  ]) {
    final value = serverProfile?[serverKey];
    if (value != null && !box.containsKey(localKey)) updates[localKey] = value;
  }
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
  required String uid,
  String? socialNickname,
  SocialService? socialService,
}) async {
  final box = await Hive.openBox<dynamic>('settings_$uid');
  return synchronizeUserProfileData(
    box: box,
    uid: uid,
    socialNickname: socialNickname,
    socialService: socialService ?? SocialServiceFactory.create(),
  );
}

@visibleForTesting
Future<ResolvedUserProfile> synchronizeUserProfileData({
  required Box<dynamic> box,
  required String uid,
  required String? socialNickname,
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
  // 오프라인에서 실패한 변경이 남지 않도록 로컬 값을 매번 모두 올린다.
  try {
    await socialService.updateUserProfile(
      uid,
      nickname: profile.nickname,
      level: profile.avatarLevel,
      equippedAvatarItems: profile.equippedAvatarItems,
      gems: box.get('moldo_gems') as int?,
      exp: box.get('garden_exp') as int?,
      streak: box.get('current_streak') as int?,
      lastSuccessDate: box.get('last_success_date') as String?,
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
