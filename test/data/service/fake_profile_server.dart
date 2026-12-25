import 'dart:async';

import 'package:moldo/data/service/social_service.dart';

/// 서버의 프로필 한 줄. update_my_profile처럼 보낸 값만 바꾼다.
final class FakeProfileServer implements SocialService {
  FakeProfileServer([Map<String, dynamic> profile = const {}])
      : profile = {...defaultRow, ...profile};

  /// 막 가입한 계정의 값.
  static const defaultRow = <String, dynamic>{
    'nickname': '몰두 사용자',
    'gems': 0,
    'exp': 0,
    'level': 1,
    'streak': 0,
    'lastSuccessDate': null,
    'equippedAvatarItems': <String, String>{},
  };

  final Map<String, dynamic> profile;
  final updates = <Map<String, dynamic>>[];

  /// 거짓이면 처음 저장할 때까지 프로필 행이 없다.
  bool hasRow = true;
  bool readFails = false;
  bool writeFails = false;

  /// 값이 있으면 완료될 때까지 읽기가 끝나지 않는다.
  Completer<void>? readGate;

  @override
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    await readGate?.future;
    if (readFails) throw StateError('offline');
    if (!hasRow) return null;
    return {...profile, 'avatarLevel': profile['level']};
  }

  @override
  Future<void> updateUserProfile(
    String uid, {
    int? gems,
    int? exp,
    int? level,
    int? streak,
    String? lastSuccessDate,
    String? nickname,
    Map<String, String>? equippedAvatarItems,
  }) async {
    if (writeFails) throw StateError('offline');
    final update = <String, dynamic>{
      if (gems != null) 'gems': gems,
      if (exp != null) 'exp': exp,
      if (level != null) 'level': level,
      if (streak != null) 'streak': streak,
      if (lastSuccessDate != null) 'lastSuccessDate': lastSuccessDate,
      if (nickname != null) 'nickname': nickname,
      if (equippedAvatarItems != null)
        'equippedAvatarItems': equippedAvatarItems,
    };
    hasRow = true;
    updates.add(update);
    profile.addAll(update);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
