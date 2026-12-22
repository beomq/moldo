import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:moldo/core/provider_link_service.dart';
import 'package:moldo/core/supabase_config.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum SocialLoginProvider { google, kakao, naver, apple }

/// 사용자가 로그인 창을 직접 닫았을 때. 오류로 알리지 않는다.
class SocialLoginCancelled implements Exception {
  const SocialLoginCancelled();
}

/// 소셜 로그인으로 Supabase 세션을 만든다.
///
/// 구글, 카카오, 애플은 제공자가 서명한 ID 토큰을 서버가 검증하고, 네이버는
/// Supabase에 등록한 사용자 지정 OIDC 제공자로 웹 로그인한다. 앱이 비밀번호를
/// 만들거나 보관하지 않는다.
class SocialAuthService {
  SocialAuthService({GoTrueClient? auth, ProviderLinkService? links})
      : _injectedAuth = auth,
        _links = links ?? ProviderLinkService();

  static const naverProvider = OAuthProvider('custom:naver');
  static const _googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '885231111892-lfucq2ki00rlda8jbfbfor8atn2qglmr.apps.googleusercontent.com',
  );

  // GoogleSignIn.initialize는 앱 실행 중 한 번만 호출할 수 있다.
  static final String _googleNonce = generateNonce();
  static Future<void>? _googleInitialization;

  static String? _pendingDisplayName;

  /// 애플은 첫 로그인 때 앱에만 이름을 준다. 프로필 동기화가 한 번 가져간다.
  static String? takePendingDisplayName() {
    final name = _pendingDisplayName;
    _pendingDisplayName = null;
    return name;
  }

  final GoTrueClient? _injectedAuth;
  final ProviderLinkService _links;
  GoTrueClient get _auth => _injectedAuth ?? Supabase.instance.client.auth;

  Future<void> signIn(SocialLoginProvider provider) => switch (provider) {
        SocialLoginProvider.google => _signInWithGoogle(),
        SocialLoginProvider.kakao => _signInWithKakao(),
        SocialLoginProvider.naver => _signInWithNaver(),
        SocialLoginProvider.apple => _signInWithApple(),
      };

  Future<void> _signInWithGoogle() async {
    final google = GoogleSignIn.instance;
    try {
      await (_googleInitialization ??= google.initialize(
        serverClientId: _googleWebClientId,
        nonce: hashNonce(_googleNonce),
      ));
    } on Object {
      _googleInitialization = null;
      rethrow;
    }
    final GoogleSignInAccount account;
    try {
      account =
          await google.authenticate(scopeHint: const ['email', 'profile']);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const SocialLoginCancelled();
      }
      rethrow;
    }
    await _exchange(
      OAuthProvider.google,
      account.authentication.idToken,
      nonce: _googleNonce,
    );
  }

  Future<void> _signInWithKakao() async {
    final nonce = generateNonce();
    final hashed = hashNonce(nonce);
    kakao.OAuthToken token;
    try {
      if (await kakao.isKakaoTalkInstalled()) {
        try {
          token =
              await kakao.UserApi.instance.loginWithKakaoTalk(nonce: hashed);
        } on Object catch (error) {
          if (_isKakaoCancel(error)) rethrow;
          // 카카오톡에 로그인돼 있지 않은 경우 등은 계정 로그인으로 이어 간다.
          token =
              await kakao.UserApi.instance.loginWithKakaoAccount(nonce: hashed);
        }
      } else {
        token =
            await kakao.UserApi.instance.loginWithKakaoAccount(nonce: hashed);
      }
    } on Object catch (error) {
      if (_isKakaoCancel(error)) throw const SocialLoginCancelled();
      rethrow;
    }
    await _exchange(OAuthProvider.kakao, token.idToken, nonce: nonce);
  }

  bool _isKakaoCancel(Object error) =>
      (error is PlatformException && error.code == 'CANCELED') ||
      (error is kakao.KakaoAuthException &&
          error.error == kakao.AuthErrorCause.accessDenied) ||
      (error is kakao.KakaoClientException &&
          error.reason == kakao.ClientErrorCause.cancelled);

  Future<void> _signInWithApple() async {
    final nonce = generateNonce();
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashNonce(nonce),
      );
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) {
        throw const SocialLoginCancelled();
      }
      rethrow;
    }
    final name = [credential.givenName, credential.familyName]
        .whereType<String>()
        .join(' ')
        .trim();
    _pendingDisplayName = name.isEmpty ? null : name;
    await _exchange(OAuthProvider.apple, credential.identityToken,
        nonce: nonce);
    // 로그인은 끝났으므로 기다리지 않는다.
    unawaited(_links.remember('apple', credential.authorizationCode));
  }

  Future<void> _signInWithNaver() async {
    final request = await _auth.getOAuthSignInUrl(
      provider: naverProvider,
      redirectTo: SupabaseConfig.callbackUrl,
    );
    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(
        url: request.url.toString(),
        callbackUrlScheme: SupabaseConfig.callbackScheme,
      );
    } on PlatformException catch (error) {
      if (error.code == 'CANCELED') throw const SocialLoginCancelled();
      rethrow;
    }
    final callback = Uri.parse(result);
    if (callback.queryParameters['error'] == 'access_denied') {
      throw const SocialLoginCancelled();
    }
    final response = await _auth.getSessionFromUrl(callback);
    unawaited(
      _links.remember('naver', response.session.providerRefreshToken),
    );
  }

  Future<void> _exchange(
    OAuthProvider provider,
    String? idToken, {
    required String nonce,
  }) async {
    if (idToken == null) {
      // 카카오는 개발자 콘솔에서 OpenID Connect를 켜야 ID 토큰을 준다.
      throw AuthException('${provider.name} ID 토큰을 받지 못했습니다.');
    }
    await _auth.signInWithIdToken(
      provider: provider,
      idToken: idToken,
      nonce: nonce,
    );
  }

  /// 토큰 재사용을 막는 일회용 난수. 제공자에는 해시를, 서버에는 원본을 보낸다.
  static String generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }

  static String hashNonce(String nonce) =>
      sha256.convert(utf8.encode(nonce)).toString();
}
