import 'package:firebase_auth/firebase_auth.dart';

OAuthCredential createAppleFirebaseCredential({
  required String idToken,
  required String rawNonce,
  String? givenName,
  String? familyName,
}) {
  return AppleAuthProvider.credentialWithIDToken(
    idToken,
    rawNonce,
    AppleFullPersonName(
      givenName: givenName,
      familyName: familyName,
    ),
  );
}
