import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/apple_sign_in_credential.dart';

void main() {
  test('Apple ID 토큰은 generic OAuth가 아닌 Apple 전용 credential을 사용한다', () {
    final credential = createAppleFirebaseCredential(
      idToken: 'identity-token',
      rawNonce: 'raw-nonce',
      givenName: '범석',
      familyName: '이',
    );

    expect(credential.providerId, 'apple.com');
    expect(credential.signInMethod, 'apple.com');
    expect(credential.idToken, 'identity-token');
    expect(credential.rawNonce, 'raw-nonce');
    expect(credential.accessToken, isNull);
  });
}
