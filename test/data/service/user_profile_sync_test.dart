import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> box;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('profile_sync_test_');
    Hive.init(tempDirectory.path);
    box = await Hive.openBox<dynamic>('settings');
  });

  tearDown(() async {
    await box.close();
    await tempDirectory.delete(recursive: true);
  });

  test('로컬 닉네임과 장착 캐릭터는 소셜 재로그인 및 서버 값보다 우선한다', () async {
    await box.put('nickname', '내 닉네임');
    await box.put(AvatarShopRepository.equippedItemsKey, {
      'head': 'head_crown',
    });
    await box.put('garden_level', 4);

    final profile = await resolveUserProfile(
      box: box,
      socialNickname: '카카오 이름',
      serverProfile: const {
        'nickname': '서버 이름',
        'avatarLevel': 2,
        'equippedAvatarItems': {'face': 'face_glasses'},
      },
    );

    expect(profile.nickname, '내 닉네임');
    expect(profile.avatarLevel, 4);
    expect(profile.equippedAvatarItems, {'head': 'head_crown'});
  });

  test('로컬 선택이 없으면 서버 프로필을 Hive에 복원한다', () async {
    final profile = await resolveUserProfile(
      box: box,
      socialNickname: '소셜 이름',
      serverProfile: const {
        'nickname': '서버 닉네임',
        'avatarLevel': 3,
        'equippedAvatarItems': {'neck': 'neck_scarf'},
      },
    );

    expect(profile.nickname, '서버 닉네임');
    expect(profile.avatarLevel, 3);
    expect(profile.equippedAvatarItems, {'neck': 'neck_scarf'});
    expect(box.get('nickname'), '서버 닉네임');
    expect(box.get(AvatarShopRepository.equippedItemsKey), {
      'neck': 'neck_scarf',
    });
  });

  test('새 기기에서는 서버의 젬과 경험치를 복원하고 기존 기기의 값은 지킨다', () async {
    const server = {'gems': 80, 'exp': 300, 'streak': 4, 'nickname': '서버'};
    await box.put('moldo_gems', 5);

    await resolveUserProfile(box: box, serverProfile: server);

    expect(box.get('moldo_gems'), 5);
    expect(box.get('garden_exp'), 300);
    expect(box.get('current_streak'), 4);
  });

  test('서버에 기본 닉네임만 있으면 소셜 이름을 쓴다', () async {
    final profile = await resolveUserProfile(
      box: box,
      socialNickname: '애플 이름',
      serverProfile: const {'nickname': '몰두 사용자'},
    );
    expect(profile.nickname, '애플 이름');
  });

  test('진행 레벨은 캐릭터 에셋의 최대 단계보다 높아도 보존한다', () async {
    await box.put('garden_level', 12);

    final profile = await resolveUserProfile(box: box);

    expect(profile.avatarLevel, 12);
    expect(box.get('garden_level'), 12);
  });

  test('서버에서 복원한 장식은 소유 목록에도 복원되어 상점과 프로필이 일치한다', () async {
    await resolveUserProfile(
      box: box,
      serverProfile: const {
        'equippedAvatarItems': {'head': 'head_crown'},
      },
    );

    final shopState = AvatarShopRepository().readState(
      box,
      hasAllAccess: false,
    );
    expect(shopState.owns('head_crown'), isTrue);
    expect(shopState.equipped, {
      AvatarDecorationSlot.head: 'head_crown',
    });
  });

  test('서버 조회 실패는 새 로컬 기본값이나 서버 업데이트를 만들지 않는다', () async {
    final service = _ProfileService(readError: StateError('offline'));

    await expectLater(
      synchronizeUserProfileData(
        box: box,
        uid: 'user-1',
        socialNickname: null,
        socialService: service,
      ),
      throwsStateError,
    );

    expect(box.keys, isEmpty);
    expect(service.updateCalls, 0);
  });

  test('서버와 소셜 이름이 없거나 캐릭터 ID가 잘못되면 기본 원석을 사용한다', () async {
    final profile = await resolveUserProfile(
      box: box,
      socialNickname: '  ',
      serverProfile: const {
        'equippedAvatarItems': {'head': 'missing'},
      },
    );

    expect(profile.nickname, '몰두 사용자');
    expect(profile.avatarLevel, 1);
    expect(profile.equippedAvatarItems, isEmpty);
  });
}

final class _ProfileService implements SocialService {
  _ProfileService({this.readError});

  final Object? readError;
  int updateCalls = 0;

  @override
  Future<Map<String, dynamic>?> getUserProfile(String uid) async {
    if (readError case final error?) throw error;
    return null;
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
    updateCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
