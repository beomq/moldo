import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';

void main() {
  test('서버가 초기화되지 않으면 로컬 사용자로 대체한다', () {
    isBackendReady = false;

    expect(currentAuthUser, isNull);
    expect(currentUserUid, 'local_test_user');
    expect(currentUserDisplayName, '몰두 사용자');
  });
}
