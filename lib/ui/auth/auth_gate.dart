import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:moldo/ui/auth/biometric_enrollment_gate.dart';
import 'package:moldo/ui/auth/biometric_lock_gate.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:flutter_naver_login/flutter_naver_login.dart';
import 'package:flutter_naver_login/interface/types/naver_login_status.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/responsive.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';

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
          return isSignedIn
              ? BiometricEnrollmentGate(
                  child: BiometricLockGate(child: const TabPage()),
                )
              : const _MockLoginScreen();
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
          return BiometricEnrollmentGate(
            child: BiometricLockGate(child: const TabPage()),
          );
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
    AuthCredential? credential,
  }) async {
    if (credential != null) {
      await _auth.signInWithCredential(credential);
      return;
    }

    final virtualEmail = "${providerName.toLowerCase()}_$socialUid@moldo.login";
    final virtualPassword = "moldo_social_pass_$socialUid";
    try {
      await _auth.signInWithEmailAndPassword(
        email: virtualEmail,
        password: virtualPassword,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' ||
          e.code == 'invalid-credential' ||
          e.code == 'invalid-email') {
        await _auth.createUserWithEmailAndPassword(
          email: virtualEmail,
          password: virtualPassword,
        );
      } else {
        rethrow;
      }
    }
  }

  void _showSocialLoginFailure(String providerName) {
    _showErrorSnackBar(
      '$providerName 로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.',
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
    } on PlatformException catch (e) {
      _showErrorSnackBar(_describeGoogleSignInError(e));
    } catch (_) {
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
      );
    } catch (_) {
      _showSocialLoginFailure('카카오');
    } finally {
      _finishLogin();
    }
  }

  // 3. Apple 로그인
  Future<void> _loginWithApple() async {
    _beginLogin(SocialLoginProvider.apple);
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final firebaseCredential =
          OAuthProvider('apple.com').credential(
        idToken: credential.identityToken,
        rawNonce: null,
      );

      await _signInWithSocial(
        providerName: 'Apple',
        socialUid: credential.userIdentifier ?? 'apple_user',
        email: credential.email ?? '',
        credential: firebaseCredential,
      );
    } catch (_) {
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
      );
    } catch (_) {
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

    return Scaffold(
      backgroundColor: c.neutralPrimary,
      body: Stack(
        children: [
          // 배경 데코용 브랜드 원형 조형물
          Positioned(
            top: -50,
            left: -50,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.brand.withValues(alpha: 0.4),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            right: -50,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.danger.withValues(alpha: 0.35),
              ),
            ),
          ),

          // 메인 카드 콘텐트
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: SegaSpacing.sm),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // 상단 로고 이미지 에셋
                  Container(
                    height: context.rWidth(120),
                    width: context.rWidth(120),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: c.danger.withValues(alpha: 0.25),
                          blurRadius: 15,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        Theme.of(context).brightness == Brightness.dark
                            ? 'assets/splash_dark.png'
                            : 'assets/splash.png',
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: c.neutralPrimaryMedium,
                            child: Icon(Icons.diamond_rounded,
                                size: context.rWidth(60), color: c.danger),
                          );
                        },
                      ),
                    ),
                  ),
                  SizedBox(height: context.rHeight(20)),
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
                  SizedBox(height: context.rHeight(36)),

                  SegaCard(
                    backgroundColor: c.neutralPrimaryMedium,
                    padding: EdgeInsets.all(context.rWidth(24.0)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'auth.easy_start'.tr(),
                          textAlign: TextAlign.center,
                          style: SegaTextStyles.bodySmall.copyWith(
                            color: c.heading,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: context.rHeight(24)),
                        if (_activeProvider case final provider?)
                          SocialLoginProgress(provider: provider)
                        else ...[
                          // Google 로그인
                          _SegaSocialButton(
                            provider: SocialLoginProvider.google,
                            onPressed: _loginWithGoogle,
                          ),
                          SizedBox(height: context.rHeight(12)),

                          _SegaSocialButton(
                            provider: SocialLoginProvider.kakao,
                            onPressed: _loginWithKakao,
                          ),
                          SizedBox(height: context.rHeight(12)),

                          _SegaSocialButton(
                            provider: SocialLoginProvider.naver,
                            onPressed: _loginWithNaver,
                          ),

                          if (isAppleAvailable) ...[
                            SizedBox(height: context.rHeight(12)),
                            OfficialAppleSignInButton(
                              onPressed: _loginWithApple,
                            ),
                          ],
                        ],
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

class _SegaSocialButton extends StatefulWidget {
  const _SegaSocialButton({
    required this.provider,
    required this.onPressed,
  }) : assert(provider != SocialLoginProvider.apple);

  final SocialLoginProvider provider;
  final VoidCallback onPressed;

  @override
  State<_SegaSocialButton> createState() => _SegaSocialButtonState();
}

class _SegaSocialButtonState extends State<_SegaSocialButton> {
  @override
  Widget build(BuildContext context) {
    return _OfficialSocialLoginButton(
      provider: widget.provider,
      onPressed: widget.onPressed,
    );
  }
}

class _OfficialSocialLoginButton extends StatelessWidget {
  const _OfficialSocialLoginButton({
    required this.provider,
    required this.onPressed,
  });

  final SocialLoginProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final presentation = switch (provider) {
      SocialLoginProvider.google => _SocialButtonPresentation(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1F1F1F),
          borderColor: const Color(0xFF747775),
          label: 'Google로 로그인',
          icon: Image.asset(
            'assets/logos/google_light.png',
            package: 'flutter_signin_button',
            width: 18,
            height: 18,
          ),
        ),
      SocialLoginProvider.kakao => _SocialButtonPresentation(
          backgroundColor: const Color(0xFFFEE500),
          foregroundColor: const Color(0xFF191919),
          borderColor: const Color(0xFFFEE500),
          label: '카카오 로그인',
          icon: SvgPicture.asset(
            'assets/images/logo_light.svg',
            package: 'kakao_flutter_sdk_user',
            width: 28,
            height: 18,
            colorFilter: const ColorFilter.mode(
              Color(0xFF191919),
              BlendMode.srcIn,
            ),
          ),
        ),
      SocialLoginProvider.naver => const _SocialButtonPresentation(
          backgroundColor: Color(0xFF03C75A),
          foregroundColor: Colors.white,
          borderColor: Color(0xFF03C75A),
          label: '네이버 로그인',
          icon: Text(
            'N',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
        ),
      SocialLoginProvider.apple => throw StateError('Apple uses native button'),
    };

    return SizedBox(
      key: Key('social-login-button-${provider.name}'),
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: presentation.backgroundColor,
          foregroundColor: presentation.foregroundColor,
          side: BorderSide(color: presentation.borderColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(width: 28, child: Center(child: presentation.icon)),
            const SizedBox(width: 12),
            Text(
              presentation.label,
              style: GoogleFonts.roboto(
                color: presentation.foregroundColor,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OfficialAppleSignInButton extends StatelessWidget {
  const OfficialAppleSignInButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('social-login-button-apple'),
      width: double.infinity,
      height: 44,
      child: SignInWithAppleButton(
        onPressed: onPressed,
        style: SignInWithAppleButtonStyle.black,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
    );
  }
}

class _SocialButtonPresentation {
  const _SocialButtonPresentation({
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    required this.label,
    required this.icon,
  });

  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final String label;
  final Widget icon;
}
