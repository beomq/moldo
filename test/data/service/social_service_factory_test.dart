import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/data/service/social_service.dart';

void main() {
  test('서버 미초기화 환경에서는 Mock 서비스를 재사용한다', () {
    isBackendReady = false;

    final first = SocialServiceFactory.create();
    final second = SocialServiceFactory.create();

    expect(first, same(second));
  });

  test('같은 정산 ID의 보스 공격은 한 번만 반영한다', () async {
    isBackendReady = false;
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
