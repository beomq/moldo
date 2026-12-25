import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/timer/reward_ledger.dart';
import 'package:moldo/timer/reward_engine.dart';

import 'fake_profile_server.dart';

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

    expect(box.containsKey('nickname'), isFalse);
    expect(box.containsKey('garden_level'), isFalse);
    expect(isServerProfileUnread(box), isTrue);
    expect(service.updateCalls, 0);
  });

  Future<void> sync(FakeProfileServer server) => synchronizeUserProfileData(
        box: box,
        uid: 'user-1',
        socialNickname: null,
        socialService: server,
      );

  group('서버 프로필을 읽었는지 기억하기', () {
    test('새로 로그인한 기기는 아직 읽지 않은 상태다', () async {
      await rememberServerProfileState(box);
      expect(isServerProfileUnread(box), isTrue);
    });

    test('이전 버전이 서버를 읽었던 설치는 이후에도 읽은 상태로 남는다', () async {
      await box.putAll({
        'nickname': '가온',
        AvatarShopRepository.equippedItemsKey: <String, String>{},
      });
      await rememberServerProfileState(box);
      await box.put('profile_sync_outbox_v1', {'gems': 1});
      await rememberServerProfileState(box);
      expect(isServerProfileUnread(box), isFalse);
    });

    test('이전 버전의 잔액은 다시 더하지 않고 업데이트 뒤 번 몫만 더한다', () async {
      await box.putAll({
        'moldo_gems': 20,
        'last_success_date': '2026-12-24',
      });
      await rememberServerProfileState(box);
      expect(isServerProfileUnread(box), isTrue);
      await box.put('moldo_gems', 35);
      await sync(FakeProfileServer(const {'gems': 20}));
      expect(box.get('moldo_gems'), 35);
    });

    test('예전 눈금으로 저장한 기존 기기는 다음 정산에서 한 번만 환산한다', () async {
      await box.putAll({
        'nickname': '가온',
        AvatarShopRepository.equippedItemsKey: <String, String>{},
        'garden_level': 1,
        'garden_exp': 50,
      });
      await sync(FakeProfileServer());
      final result = await RewardLedgerRepository().settle(
        box: box,
        input: const RewardSettlementInput(
          settlementId: 'upgrade',
          rewardDay: '2026-12-25',
          cumulativeUserFocusSeconds: 60,
          goals: [],
          legacyLevel: 1,
          legacyExp: 50,
        ),
      );
      expect(result.totalExp, 181);
    });

    test('닉네임만 바꾼 새 기기는 읽은 것으로 보지 않는다', () async {
      await box.put('nickname', '새 이름');
      await rememberServerProfileState(box);
      expect(isServerProfileUnread(box), isTrue);
    });
  });

  group('처음 읽은 서버 프로필에 더하기', () {
    setUp(() async {
      await rememberServerProfileState(box);
    });

    test('더하고 표시하는 사이에 꺼져도 한 번만 더한다', () async {
      await box.put('moldo_gems', 20);
      await expectLater(
        resolveUserProfile(
          box: _DyingBox(box),
          serverProfile: const {'gems': 1000, 'level': 2, 'exp': 100},
        ),
        throwsStateError,
      );
      expect(box.get('moldo_gems'), 1020);
      expect(isServerProfileUnread(box), isTrue);
      await box.close();
      box = await Hive.openBox<dynamic>('settings');
      await rememberServerProfileState(box);
      expect(isServerProfileUnread(box), isFalse);
      expect((box.get('reward_ledger_v1') as Map)['totalExp'], 460);
      await sync(FakeProfileServer(const {'gems': 1000}));
      expect(box.get('moldo_gems'), 1020);
    });

    test('프로필 행이 없는 계정은 행만 먼저 만들고 번 것을 올린다', () async {
      await box.put('moldo_gems', 20);
      final server = FakeProfileServer()..hasRow = false;
      await sync(server);

      expect(server.updates.first.keys, ['nickname']);
      expect(server.profile['gems'], 20);
      expect(isServerProfileUnread(box), isFalse);
    });

    test('행을 만든 뒤에도 비어 있으면 진행 값을 보내지 않는다', () async {
      final service = _ProfileService();
      await expectLater(
        synchronizeUserProfileData(
          box: box,
          uid: 'user-1',
          socialNickname: null,
          socialService: service,
        ),
        throwsStateError,
      );
      expect(service.updateCalls, 1);
      expect(isServerProfileUnread(box), isTrue);
    });

    test('올리지 못해도 다음 동기화가 다시 더하지 않고 올린다', () async {
      await box.put('moldo_gems', 20);
      final server = FakeProfileServer(const {'gems': 1000})..writeFails = true;
      await sync(server);
      server.writeFails = false;
      await sync(server);
      await sync(server);

      expect(box.get('moldo_gems'), 1020);
      expect(server.profile['gems'], 1020);
    });

    test('레벨 경계를 넘으면 다음 레벨로 올라간다', () async {
      await box.putAll({'garden_level': 1, 'garden_exp': 25});
      await sync(FakeProfileServer(const {'level': 1, 'exp': 350}));
      expect((box.get('garden_level'), box.get('garden_exp')), (2, 15));
    });

    test('단계를 넘은 서버 레벨은 낮추지 않는다', () async {
      await box.putAll({'garden_level': 1, 'garden_exp': 25});
      final server = FakeProfileServer(const {'level': 12, 'exp': 0});
      await sync(server);
      expect((box.get('garden_level'), box.get('garden_exp')), (12, 0));
      expect(server.profile['level'], 12);
    });

    test('먼저 고른 장식은 남기고 서버의 다른 장식도 되살린다', () async {
      await box.putAll({
        AvatarShopRepository.equippedItemsKey: {'head': 'head_beanie'},
        AvatarShopRepository.ownedItemsKey: ['head_beanie'],
      });
      await sync(FakeProfileServer(const {
        'equippedAvatarItems': {'head': 'head_crown', 'neck': 'neck_scarf'},
      }));

      final shop = AvatarShopRepository().readState(box, hasAllAccess: false);
      expect(shop.equipped, {
        AvatarDecorationSlot.head: 'head_beanie',
        AvatarDecorationSlot.neck: 'neck_scarf',
      });
      expect(shop.owns('head_crown'), isTrue);
    });

    test('연속 기록이 끊겼으면 나중 기록만 남긴다', () async {
      await box.putAll({
        'current_streak': 1,
        'last_success_date': '2026-12-25',
      });
      await sync(FakeProfileServer(const {
        'streak': 10,
        'lastSuccessDate': '2026-12-20',
      }));
      expect(
        (box.get('current_streak'), box.get('last_success_date')),
        (1, '2026-12-25'),
      );
    });

    test('가져온 이전 기록은 누계이므로 더하지 않고 큰 쪽을 남긴다', () async {
      await box.putAll({
        'moldo_gems': 120,
        'garden_level': 2,
        'garden_exp': 200,
      });
      await box.put(serverProfileUnreadKey, profileRestoreBaseline(box));
      final server = FakeProfileServer(const {'gems': 80});
      await sync(server);

      // 예전 눈금의 EXP는 그대로 두었다가 다음 세션에서 환산한다.
      expect(box.get('moldo_gems'), 120);
      expect((box.get('garden_level'), box.get('garden_exp')), (2, 200));
      expect(box.get('reward_ledger_v1'), isNull);
      expect(server.profile['gems'], 120);
    });

    test('가져온 기록보다 서버가 앞서면 서버 값을 남긴다', () async {
      await box.putAll({
        'moldo_gems': 120,
        'garden_level': 2,
        'garden_exp': 200,
      });
      await box.put(serverProfileUnreadKey, profileRestoreBaseline(box));
      await box.putAll({
        'moldo_gems': 140,
        'reward_ledger_v1': {'totalExp': 1057},
      });
      final server = FakeProfileServer(const {
        'gems': 900,
        'level': 3,
        'exp': 40,
      });
      await sync(server);

      expect(box.get('moldo_gems'), 920);
      expect((box.get('garden_level'), box.get('garden_exp')), (3, 65));
      expect(
        (box.get('reward_ledger_v1') as Map)['totalExp'],
        RewardEngine.totalExpFor(3, 65),
      );
      expect((server.profile['level'], server.profile['exp']), (3, 65));
    });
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

/// Hive의 키별 프레임 중 잔액까지만 디스크에 남은 상황.
final class _DyingBox implements Box<dynamic> {
  _DyingBox(this._box);

  final Box<dynamic> _box;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _box.get(key, defaultValue: defaultValue);

  @override
  bool containsKey(dynamic key) => _box.containsKey(key);

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async {
    for (final entry in entries.entries) {
      await _box.put(entry.key, entry.value);
      if (entry.key == 'moldo_gems') throw StateError('killed');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
