import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/mock_auth_session.dart';

void main() {
  setUp(MockAuthSession.reset);

  test('로그아웃 후 테스트 데이터 변경 없이 다시 로그인할 수 있다', () {
    expect(MockAuthSession.isSignedIn.value, isTrue);

    MockAuthSession.signOut();
    expect(MockAuthSession.isSignedIn.value, isFalse);

    MockAuthSession.signIn();
    expect(MockAuthSession.isSignedIn.value, isTrue);
  });
}
