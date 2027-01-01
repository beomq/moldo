import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/mock_social_service.dart';

void main() {
  test('상세 화면을 본 모임을 해체하면 구독이 끝나고 같은 번호로 다시 만들 수 있다', () async {
    final service = MockSocialService();
    const id = 'dissolve';
    MoldoGroup group(String name) =>
        MoldoGroup.fromMap({'groupId': id, 'groupName': name});
    await service.createGroup(group('처음'));
    final detail = service.getGroupDetailStream(id);
    expect((await detail.first).groupName, '처음');
    final closed = detail.drain<void>();
    await service.deleteGroup(id);
    await closed;
    expect(await service.getGroupDetailStream(id).isEmpty, isTrue);
    final groups = await service.getGroupsStream(category: '전체').first;
    expect(groups.map((g) => g.groupId), isNot(contains(id)));
    await service.createGroup(group('다시'));
    expect((await service.getGroupDetailStream(id).first).groupName, '다시');
    final early = service.getGroupDetailStream(id).drain<void>();
    await service.deleteGroup(id);
    await early;
  });
}
