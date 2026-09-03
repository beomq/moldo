import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/data/service/social_service.dart';

void main() {
  test('Firebase 미초기화 환경에서는 Mock 서비스를 재사용한다', () {
    isFirebaseInitialized = false;

    final first = SocialServiceFactory.create();
    final second = SocialServiceFactory.create();

    expect(first, same(second));
  });

  test('같은 정산 ID의 보스 공격은 한 번만 반영한다', () async {
    isFirebaseInitialized = false;
    final service = SocialServiceFactory.create();
    final group = (await service.getGroupsStream(category: '전체').first).first;
    final before = group.bossCurrentHp;

    await service.attackBoss(
      group.groupId,
      1,
      'local_test_user',
      settlementId: 'same-settlement',
    );
    await service.attackBoss(
      group.groupId,
      1,
      'local_test_user',
      settlementId: 'same-settlement',
    );

    final after =
        (await service.getGroupDetailStream(group.groupId).first).bossCurrentHp;
    expect(after, before - 1);
  });
}
