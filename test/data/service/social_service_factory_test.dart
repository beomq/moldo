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
}
