import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/service/social_service.dart';

void main() {
  test('프로필 map 필드는 중첩 병합하지 않고 최상위 필드 전체를 교체한다', () {
    final options = profileSetOptions(<String, dynamic>{
      'nickname': '몰두',
      'equippedAvatarItems': <String, String>{'head': 'head_crown'},
    });

    expect(options.merge, isNull);
    expect(
      options.mergeFields?.map((path) => path.components).toList(),
      <List<String>>[
        <String>['nickname'],
        <String>['equippedAvatarItems'],
      ],
    );
  });
}
