import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';

void main() {
  test('Firebase가 초기화되지 않으면 로컬 사용자로 대체한다', () {
    isFirebaseInitialized = false;

    expect(currentFirebaseUser, isNull);
    expect(currentUserUid, 'local_test_user');
    expect(currentUserDisplayName, '몰두 사용자');
    expect(currentUserPhotoUrl, isNull);
  });
}
