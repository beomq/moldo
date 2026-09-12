import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/apple_sign_in_credential.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/social_login_profile.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:flutter_naver_login/flutter_naver_login.dart';
import 'package:flutter_naver_login/interface/types/naver_login_status.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/responsive.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

enum SocialLoginProvider { google, kakao, naver, apple }

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (isMockMode) {
      return ValueListenableBuilder<bool>(
        valueListenable: MockAuthSession.isSignedIn,
        builder: (context, isSignedIn, _) {
          return isSignedIn ? const TabPage() : const _MockLoginScreen();
        },
      );
    }

    if (!isFirebaseInitialized) {
      return Scaffold(
        key: const Key('firebase-bootstrap-blocked'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(SegaSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 48),
                const SizedBox(height: SegaSpacing.md),
                const Text(
                  '서비스 연결을 완료하지 못했습니다.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: SegaSpacing.sm),
                const Text(
                  '네트워크 연결을 확인한 뒤 다시 시도해 주세요.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: SegaSpacing.lg),
                ElevatedButton(
                  key: const Key('firebase-bootstrap-retry'),
                  onPressed: onRetry,
                  child: const Text('다시 시도'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final cachedUser = FirebaseAuth.instance.currentUser;
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: cachedUser,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return const TabPage();
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AuthGateLoadingScreen();
        }

        return const GlassmorphicLoginScreen();
      },
    );
  }
}

class _MockLoginScreen extends StatelessWidget {
  const _MockLoginScreen();

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.neutralPrimary,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(SegaSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('테스트 세션', style: SegaTextStyles.pixelH3),
              const SizedBox(height: SegaSpacing.sm),
              Text(
                '저장된 테스트 데이터는 유지됩니다.',
                style: SegaTextStyles.bodySmall.copyWith(color: c.bodySubtle),
              ),
              const SizedBox(height: SegaSpacing.lg),
              const SegaButton(
                key: Key('mock-login'),
                label: '테스트 데이터로 로그인',
                onPressed: MockAuthSession.signIn,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthGateLoadingScreen extends StatelessWidget {
  const _AuthGateLoadingScreen();

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.neutralPrimary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: c.tertiaryBrand,
                strokeWidth: 2.5,
              ),
            ),
            const SizedBox(height: SegaSpacing.sm),
            Text(
              '몰두 리듬을 불러오는 중...',
              style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
            ),
          ],
        ),
      ),
    );
  }
}

class GlassmorphicLoginScreen extends StatefulWidget {
  const GlassmorphicLoginScreen({super.key});

  @override
  State<GlassmorphicLoginScreen> createState() =>
      _GlassmorphicLoginScreenState();
}

class _GlassmorphicLoginScreenState extends State<GlassmorphicLoginScreen> {
  final _auth = FirebaseAuth.instance;
  static const String _googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '885231111892-lfucq2ki00rlda8jbfbfor8atn2qglmr.apps.googleusercontent.com',
  );
  SocialLoginProvider? _activeProvider;

  void _beginLogin(SocialLoginProvider provider) {
    setState(() => _activeProvider = provider);
  }

  void _finishLogin() {
    if (mounted) {
      setState(() => _activeProvider = null);
    }
  }

  void _showErrorSnackBar(String message) {
    AppToast.show(context, message, type: AppToastType.error);
  }

  // 소셜 로그인 처리 성공 후 Firebase 통합 연동
  Future<void> _signInWithSocial({
    required String providerName,
    required String socialUid,
    required String email,
    SocialLoginProfile profile = const SocialLoginProfile(),
    AuthCredential? credential,
  }) async {
    UserCredential result;
    if (credential != null) {
      result = await _auth.signInWithCredential(credential);
    } else {
      final virtualEmail =
          "${providerName.toLowerCase()}_$socialUid@moldo.login";
      final virtualPassword = "moldo_social_pass_$socialUid";
      try {
        result = await _auth.signInWithEmailAndPassword(
          email: virtualEmail,
          password: virtualPassword,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' ||
            e.code == 'invalid-credential' ||
            e.code == 'invalid-email') {
          result = await _auth.createUserWithEmailAndPassword(
            email: virtualEmail,
            password: virtualPassword,
          );
        } else {
          rethrow;
        }
      }
    }

    final user = result.user;
    if (user != null) {
      await synchronizeUserProfile(
        user: user,
        socialNickname: profile.displayName,
      );
    }
  }

  void _showSocialLoginFailure(String providerName) {
    _showErrorSnackBar(
      '$providerName 로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.',
    );
  }

  /// Apple 로그인 재생 공격을 막기 위한 일회용 난수.
  String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }

  /// 소셜 로그인 실패 원인을 Sentry와 콘솔에 남긴다.
  void _reportSocialLoginError(
    String providerName,
    Object error,
    StackTrace stackTrace,
  ) {
    debugPrint('[$providerName] 소셜 로그인 실패: $error');
    unawaited(
      Sentry.captureException(
        error,
        stackTrace: stackTrace,
        withScope: (scope) =>
            scope.setTag('social_login_provider', providerName),
      ),
    );
  }

  // 1. Google 로그인
  Future<void> _loginWithGoogle() async {
    _beginLogin(SocialLoginProvider.google);
    try {
      final googleSignIn = GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: _googleWebClientId,
      );
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _signInWithSocial(
        providerName: 'Google',
        socialUid: googleUser.id,
        email: googleUser.email,
        credential: credential,
      );
    } on PlatformException catch (e, stackTrace) {
      _reportSocialLoginError('Google', e, stackTrace);
      _showErrorSnackBar(_describeGoogleSignInError(e));
    } catch (e, stackTrace) {
      _reportSocialLoginError('Google', e, stackTrace);
      _showSocialLoginFailure('Google');
    } finally {
      _finishLogin();
    }
  }

  String _describeGoogleSignInError(PlatformException e) {
    if (e.code == 'network_error') {
      return 'Google 로그인에 실패했습니다. 네트워크 연결을 확인해 주세요.';
    }
    return 'Google 로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.';
  }

  // 2. Kakao 로그인
  Future<void> _loginWithKakao() async {
    _beginLogin(SocialLoginProvider.kakao);
    try {
      final isInstalled = await kakao.isKakaoTalkInstalled();
      if (isInstalled) {
        await kakao.UserApi.instance.loginWithKakaoTalk();
      } else {
        await kakao.UserApi.instance.loginWithKakaoAccount();
      }

      final user = await kakao.UserApi.instance.me();
      await _signInWithSocial(
        providerName: 'Kakao',
        socialUid: user.id.toString(),
        email: user.kakaoAccount?.email ?? '',
        profile: SocialLoginProfile(
          displayName: user.kakaoAccount?.profile?.nickname,
          photoUrl: user.kakaoAccount?.profile?.profileImageUrl,
        ),
      );
    } catch (e, stackTrace) {
      _reportSocialLoginError('Kakao', e, stackTrace);
      _showSocialLoginFailure('카카오');
    } finally {
      _finishLogin();
    }
  }

  // 3. Apple 로그인
  Future<void> _loginWithApple() async {
    _beginLogin(SocialLoginProvider.apple);
    try {
      final rawNonce = _generateNonce();
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );

      final identityToken = credential.identityToken;
      if (identityToken == null) {
        throw FirebaseAuthException(
          code: 'missing-identity-token',
          message: 'Apple에서 ID 토큰을 받지 못했습니다.',
        );
      }
      final firebaseCredential = createAppleFirebaseCredential(
        idToken: identityToken,
        rawNonce: rawNonce,
        givenName: credential.givenName,
        familyName: credential.familyName,
      );

      await _signInWithSocial(
        providerName: 'Apple',
        socialUid: credential.userIdentifier ?? 'apple_user',
        email: credential.email ?? '',
        profile: SocialLoginProfile(
          displayName: [
            credential.givenName,
            credential.familyName,
          ].whereType<String>().join(' '),
        ),
        credential: firebaseCredential,
      );
    } on FirebaseAuthException catch (e, stackTrace) {
      _reportSocialLoginError('Apple', e, stackTrace);
      _showErrorSnackBar('Apple 로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.');
    } catch (e, stackTrace) {
      _reportSocialLoginError('Apple', e, stackTrace);
      _showSocialLoginFailure('Apple');
    } finally {
      _finishLogin();
    }
  }

  // 4. Naver 로그인
  Future<void> _loginWithNaver() async {
    _beginLogin(SocialLoginProvider.naver);
    try {
      final result = await FlutterNaverLogin.logIn();
      if (result.status != NaverLoginStatus.loggedIn) {
        return;
      }

      await _signInWithSocial(
        providerName: 'Naver',
        socialUid: result.account?.id ?? 'naver_user',
        email: result.account?.email ?? '',
        profile: SocialLoginProfile(
          displayName: result.account?.nickname ?? result.account?.name,
          photoUrl: result.account?.profileImage,
        ),
      );
    } catch (e, stackTrace) {
      _reportSocialLoginError('Naver', e, stackTrace);
      _showSocialLoginFailure('네이버');
    } finally {
      _finishLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Apple 로그인은 Android에서 동작하지 않으므로 Apple 플랫폼에서만 노출한다.
    final isAppleAvailable = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;

    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final splashBackground = isDark ? const Color(0xFF0D0517) : Colors.white;

    return Scaffold(
      backgroundColor: splashBackground,
      body: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: SegaSpacing.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: context.rWidth(192),
                    width: context.rWidth(192),
                    child: Image.asset(
                      isDark ? 'assets/splash_dark.png' : 'assets/splash.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  SizedBox(height: context.rHeight(8)),
                  Text.rich(
                    TextSpan(
                      style: SegaTextStyles.pixelH2.copyWith(
                        fontSize: context.rSp(36),
                      ),
                      children: [
                        TextSpan(
                            text: 'mold', style: TextStyle(color: c.heading)),
                        TextSpan(text: 'o', style: TextStyle(color: c.danger)),
                      ],
                    ),
                  ),
                  SizedBox(height: context.rHeight(8)),
                  Text(
                    'auth.subtitle'.tr(),
                    style: SegaTextStyles.bodySmall.copyWith(
                      fontSize: context.rSp(14),
                      color: c.bodySubtle,
                    ),
                  ),
                  SizedBox(height: context.rHeight(32)),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      children: [
                        Text(
                          'auth.easy_start'.tr(),
                          textAlign: TextAlign.center,
                          style: SegaTextStyles.bodySmall.copyWith(
                            color: c.heading,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: context.rHeight(20)),
                        if (_activeProvider case final provider?)
                          SocialLoginProgress(provider: provider)
                        else
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: SegaSpacing.md,
                            runSpacing: SegaSpacing.md,
                            children: [
                              SocialLoginIconButton(
                                provider: SocialLoginProvider.google,
                                onPressed: _loginWithGoogle,
                              ),
                              SocialLoginIconButton(
                                provider: SocialLoginProvider.kakao,
                                onPressed: _loginWithKakao,
                              ),
                              SocialLoginIconButton(
                                provider: SocialLoginProvider.naver,
                                onPressed: _loginWithNaver,
                              ),
                              if (isAppleAvailable)
                                SocialLoginIconButton(
                                  provider: SocialLoginProvider.apple,
                                  onPressed: _loginWithApple,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SocialLoginProgress extends StatelessWidget {
  const SocialLoginProgress({super.key, required this.provider});

  final SocialLoginProvider provider;

  ({Color color, String label}) get _presentation => switch (provider) {
        SocialLoginProvider.google => (
            color: const Color(0xFF4285F4),
            label: 'Google 계정 선택 창을 여는 중...',
          ),
        SocialLoginProvider.kakao => (
            color: const Color(0xFFFEE500),
            label: '카카오 인증을 여는 중...',
          ),
        SocialLoginProvider.naver => (
            color: const Color(0xFF03C75A),
            label: '네이버 인증을 여는 중...',
          ),
        SocialLoginProvider.apple => (
            color: Colors.black,
            label: 'Apple ID 인증을 여는 중...',
          ),
      };

  @override
  Widget build(BuildContext context) {
    final presentation = _presentation;
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Semantics(
      key: Key('social-login-progress-${provider.name}'),
      label: presentation.label,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: context.rHeight(40.0)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: context.rWidth(28),
              height: context.rWidth(28),
              child: CircularProgressIndicator(
                color: presentation.color,
                strokeWidth: SegaSpacing.borderDefault,
              ),
            ),
            SizedBox(height: context.rHeight(16)),
            Text(
              presentation.label,
              textAlign: TextAlign.center,
              style: SegaTextStyles.bodySmall.copyWith(color: c.bodySubtle),
            ),
          ],
        ),
      ),
    );
  }
}

class SocialLoginIconButton extends StatelessWidget {
  const SocialLoginIconButton({
    super.key,
    required this.provider,
    required this.onPressed,
  });

  final SocialLoginProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final presentation = _presentation(context);

    return Semantics(
      button: true,
      label: presentation.semanticsLabel,
      child: SizedBox(
        width: 56,
        height: 56,
        child: Material(
          color: Colors.transparent,
          child: InkResponse(
            key: Key('social-login-icon-${provider.name}'),
            onTap: onPressed,
            radius: 28,
            containedInkWell: true,
            borderRadius: BorderRadius.circular(6),
            child: Center(child: presentation.icon),
          ),
        ),
      ),
    );
  }

  _SocialIconPresentation _presentation(BuildContext context) =>
      switch (provider) {
        SocialLoginProvider.google => _SocialIconPresentation(
            semanticsLabel: 'Google 로그인',
            icon: Image.asset(
              'assets/social/google_sign_in.png',
              width: 56,
              height: 56,
              fit: BoxFit.contain,
            ),
          ),
        SocialLoginProvider.kakao => const _SocialIconPresentation(
            semanticsLabel: '카카오 로그인',
            icon: _KakaoTalkMark(),
          ),
        SocialLoginProvider.naver => const _SocialIconPresentation(
            semanticsLabel: '네이버 로그인',
            icon: _NaverSignInMark(),
          ),
        SocialLoginProvider.apple => _SocialIconPresentation(
            semanticsLabel: 'Apple로 로그인',
            icon: ClipOval(
              child: Image.asset(
                Theme.of(context).brightness == Brightness.dark
                    ? 'assets/social/apple_sign_in.png'
                    : 'assets/social/apple_sign_in_dark.png',
                width: 56,
                height: 56,
                fit: BoxFit.cover,
              ),
            ),
          ),
      };
}

class _SocialIconPresentation {
  const _SocialIconPresentation({
    required this.semanticsLabel,
    required this.icon,
  });

  final String semanticsLabel;
  final Widget icon;
}

class _KakaoTalkMark extends StatelessWidget {
  const _KakaoTalkMark();

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: 56,
        height: 56,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            minWidth: 228,
            maxWidth: 228,
            minHeight: 56,
            maxHeight: 56,
            child: Image.asset(
              'assets/social/kakao_sign_in.png',
              width: 228,
              height: 56,
              fit: BoxFit.fitHeight,
            ),
          ),
        ),
      ),
    );
  }
}

class _NaverSignInMark extends StatelessWidget {
  const _NaverSignInMark();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/social/naver_sign_in.png',
      width: 56,
      height: 56,
    );
  }
}
