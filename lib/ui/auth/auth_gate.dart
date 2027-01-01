import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/social_auth_service.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/auth/signed_in_home.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/responsive.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

    if (!isBackendReady) {
      return Scaffold(
        key: const Key('backend-bootstrap-blocked'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(SegaSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 48),
                const SizedBox(height: SegaSpacing.md),
                Text(
                  'access.failed'.tr(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: SegaSpacing.sm),
                Text(
                  'access.network'.tr(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: SegaSpacing.lg),
                ElevatedButton(
                  key: const Key('backend-bootstrap-retry'),
                  onPressed: onRetry,
                  child: Text('focus_ui.retry'.tr()),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return const _RemoteAuthGate();
  }
}

/// Supabase 로그인 상태에 따라 로그인 화면과 앱 본문을 바꾼다.
class _RemoteAuthGate extends StatefulWidget {
  const _RemoteAuthGate();

  @override
  State<_RemoteAuthGate> createState() => _RemoteAuthGateState();
}

class _RemoteAuthGateState extends State<_RemoteAuthGate> {
  String? _uid = currentAuthUser?.id;
  late final StreamSubscription<AuthState> _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) => _onUserChanged(state.session?.user.id),
      // 오프라인에서 토큰을 갱신하지 못한 경우 등. 저장된 세션은 유지된다.
      onError: (Object error) => debugPrint('[Auth] $error'),
    );
  }

  void _onUserChanged(String? uid) {
    if (uid == _uid || !mounted) return;
    setState(() => _uid = uid);
    // 이전 사용자의 설정 화면이나 모임방이 위에 남지 않게 한다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_uid) {
        final uid? => SignedInHome(key: ValueKey(uid), uid: uid),
        null => const GlassmorphicLoginScreen(),
      };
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
              Text('access.session'.tr(), style: SegaTextStyles.pixelH3),
              const SizedBox(height: SegaSpacing.sm),
              Text(
                'access.preserved'.tr(),
                style: SegaTextStyles.bodySmall.copyWith(color: c.bodySubtle),
              ),
              const SizedBox(height: SegaSpacing.lg),
              SegaButton(
                key: const Key('mock-login'),
                label: 'access.sign_in'.tr(),
                onPressed: MockAuthSession.signIn,
              ),
            ],
          ),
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
  final _authService = SocialAuthService();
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

  void _showSocialLoginFailure(String providerName) {
    _showErrorSnackBar(
      'access.sign_in_error'.tr(args: [providerName.toString()]),
    );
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

  Future<void> _login(SocialLoginProvider provider, String label) async {
    _beginLogin(provider);
    try {
      await _authService.signIn(provider);
    } on SocialLoginCancelled {
      // 사용자가 직접 닫았으므로 알리지 않는다.
    } on Object catch (error, stackTrace) {
      _reportSocialLoginError(provider.name, error, stackTrace);
      if (mounted) _showSocialLoginFailure(label);
    } finally {
      _finishLogin();
    }
  }

  Future<void> _loginWithGoogle() =>
      _login(SocialLoginProvider.google, 'Google');

  Future<void> _loginWithKakao() =>
      _login(SocialLoginProvider.kakao, 'access.kakao_name'.tr());

  Future<void> _loginWithApple() => _login(SocialLoginProvider.apple, 'Apple');

  Future<void> _loginWithNaver() =>
      _login(SocialLoginProvider.naver, 'access.naver_name'.tr());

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
            label: 'access.google_launch'.tr(),
          ),
        SocialLoginProvider.kakao => (
            color: const Color(0xFFFEE500),
            label: 'access.kakao_launch'.tr(),
          ),
        SocialLoginProvider.naver => (
            color: const Color(0xFF03C75A),
            label: 'access.naver_launch'.tr(),
          ),
        SocialLoginProvider.apple => (
            color: Colors.black,
            label: 'access.apple_launch'.tr(),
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
            semanticsLabel: 'access.google'.tr(),
            icon: Image.asset(
              'assets/social/google_sign_in.png',
              width: 56,
              height: 56,
              fit: BoxFit.contain,
            ),
          ),
        SocialLoginProvider.kakao => _SocialIconPresentation(
            semanticsLabel: 'auth.social_kakao'.tr(),
            icon: const _KakaoTalkMark(),
          ),
        SocialLoginProvider.naver => _SocialIconPresentation(
            semanticsLabel: 'auth.social_naver'.tr(),
            icon: const _NaverSignInMark(),
          ),
        SocialLoginProvider.apple => _SocialIconPresentation(
            semanticsLabel: 'auth.social_apple'.tr(),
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
