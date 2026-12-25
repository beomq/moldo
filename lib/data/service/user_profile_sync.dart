import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/data/service/profile_restore.dart';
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

  final unread = isServerProfileUnread(box);
  final hasLocalEquipment = box.containsKey(
    AvatarShopRepository.equippedItemsKey,
  );
  final serverEquipped = AvatarCatalog.decodeEquipped(
    serverProfile?['equippedAvatarItems'],
  );
  final localEquipped = AvatarCatalog.decodeEquipped(
    box.get(AvatarShopRepository.equippedItemsKey),
  );
  // 서버를 읽기 전에 고른 장식은 남기고, 나머지 칸은 서버 값으로 채운다.
  final equipped = unread
      ? {...serverEquipped, ...localEquipped}
      : hasLocalEquipment
          ? localEquipped
          : serverEquipped;
  final added = unread && serverProfile != null
      ? restoredProgress(box, serverProfile)
      : null;

  final localLevel = added?['garden_level'] ??
      (box.containsKey('garden_level')
          ? box.get('garden_level')
          : serverProfile?['avatarLevel'] ?? serverProfile?['level']);
  final avatarLevel =
      localLevel is num && localLevel >= 1 ? localLevel.toInt() : 1;
  final encodedEquipment = AvatarCatalog.encodeEquipped(equipped);
  final updates = <String, dynamic>{
    'nickname': nickname,
    'garden_level': avatarLevel,
    AvatarShopRepository.equippedItemsKey: encodedEquipment,
  };
  if (added != null) {
    updates.addAll(added);
  } else {
    // 서버를 읽은 적이 있으면 기기 값이 기준이고, 없는 값만 채운다.
    for (final (localKey, serverKey) in const [
      ('moldo_gems', 'gems'),
      ('garden_exp', 'exp'),
      ('current_streak', 'streak'),
      ('last_success_date', 'lastSuccessDate'),
    ]) {
      final value = serverProfile?[serverKey];
      if (value != null && !box.containsKey(localKey)) {
        updates[localKey] = value;
      }
    }
  }
  if ((unread || !hasLocalEquipment) && serverEquipped.isNotEmpty) {
    final rawOwned = box.get(
      AvatarShopRepository.ownedItemsKey,
      defaultValue: const <String>[],
    );
    final owned = rawOwned is Iterable
        ? rawOwned.whereType<String>().toSet()
        : <String>{};
    owned.addAll(serverEquipped.values);
    updates[AvatarShopRepository.ownedItemsKey] = owned.toList(growable: false);
  }

  if (added != null) {
    await commitProfileRestore(box, updates);
  } else {
    await box.putAll(updates);
  }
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
  await rememberServerProfileState(box);
  Map<String, dynamic>? serverProfile;
  try {
    serverProfile = await socialService.getUserProfile(uid);
    if (serverProfile == null) {
      // 프로필 행은 가입할 때 생기므로 그 전에 가입한 계정에는 없을 수 있다.
      // 진행 값은 빼고 행만 만든 뒤 다시 읽는다.
      await socialService.updateUserProfile(
        uid,
        nickname: _nonEmpty(box.get('nickname')) ??
            _nonEmpty(socialNickname) ??
            defaultNickname,
      );
      serverProfile = await socialService.getUserProfile(uid);
    }
    // 비었거나 불완전한 응답은 복원 성공이 아니다.
    if (serverProfile == null ||
        serverProfile['gems'] is! int ||
        serverProfile['exp'] is! int ||
        (serverProfile['level'] ?? serverProfile['avatarLevel']) is! int ||
        serverProfile['streak'] is! int ||
        !serverProfile.containsKey('lastSuccessDate')) {
      throw StateError('서버 프로필이 불완전합니다.');
    }
  } on Object catch (error) {
    debugPrint('[ProfileSync] 서버 프로필 조회 실패: $error');
    rethrow;
  }
  final profile = await resolveUserProfile(
    box: box,
    socialNickname: socialNickname,
    serverProfile: serverProfile,
  );
  try {
    await socialService.syncOwnedItems(uid);
  } on Object catch (error) {
    debugPrint('[ProfileSync] 산 물건 동기화 보류: $error');
  }
  // 오프라인에서 실패한 변경이 남지 않도록 로컬 값을 매번 모두 올린다.
  try {
    await socialService.updateUserProfile(
      uid,
      nickname: box.get('nickname') as String,
      level: box.get('garden_level') as int,
      equippedAvatarItems: AvatarCatalog.encodeEquipped(
        AvatarCatalog.decodeEquipped(
            box.get(AvatarShopRepository.equippedItemsKey)),
      ),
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
