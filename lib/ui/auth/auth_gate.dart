import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:flutter_naver_login/flutter_naver_login.dart';
import 'package:flutter_naver_login/interface/types/naver_login_result.dart';
import 'package:flutter_naver_login/interface/types/naver_login_status.dart';
import 'package:local_auth/local_auth.dart';
import 'package:hive/hive.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/responsive.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (!isFirebaseInitialized) {
      if (isMockMode) {
        return const TabPage();
      }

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
        '885231111892-lfucq2ki00rlda8jbo24r25jp2ig2a2.apps.googleusercontent.com',
  );
  bool _isLoading = false;
  bool _isBioEnabled = false;
  String _lastProvider = '';
  String _lastUid = '';
  String _lastEmail = '';

  @override
  void initState() {
    super.initState();
    _loadBioSettings();
  }

  Future<void> _loadBioSettings() async {
    try {
      final box = await Hive.openBox('moldo_bio_settings');
      setState(() {
        _isBioEnabled = box.get('is_bio_enabled', defaultValue: false);
        _lastProvider = box.get('last_provider', defaultValue: '');
        _lastUid = box.get('last_uid', defaultValue: '');
        _lastEmail = box.get('last_email', defaultValue: '');
      });
    } catch (e) {
      if (kDebugMode) print("생체 연동 정보 로딩 실패: $e");
    }
  }

  void _showErrorSnackBar(String message) {
    AppToast.show(context, message, type: AppToastType.error);
  }

  // 소셜 로그인 처리 성공 후 Firebase 통합 연동 (가상 계정 매핑 및 Credential 연동)
  Future<void> _signInWithSocial({
    required String providerName,
    required String socialUid,
    required String email,
    AuthCredential? credential,
  }) async {
    try {
      if (credential != null) {
        // 구글/애플 등 Firebase 공식 Credential 로그인
        await _auth.signInWithCredential(credential);
      } else {
        // 카카오/네이버 등 가상 계정 매핑 로그인 (이메일 형태로 우회)
        final virtualEmail =
            "${providerName.toLowerCase()}_$socialUid@moldo.login";
        final virtualPassword = "moldo_social_pass_$socialUid";

        try {
          // 기존 유저 로그인 시도
          await _auth.signInWithEmailAndPassword(
            email: virtualEmail,
            password: virtualPassword,
          );
        } on FirebaseAuthException catch (e) {
          if (e.code == 'user-not-found' ||
              e.code == 'invalid-credential' ||
              e.code == 'invalid-email') {
            // 유저가 없거나 크레덴셜이 없으면 회원가입 후 로그인
            await _auth.createUserWithEmailAndPassword(
              email: virtualEmail,
              password: virtualPassword,
            );
          } else {
            rethrow;
          }
        }
      }

      // [핵심 추가] 로그인 성공 직후 생체인증 지원 여부를 확인하고 연동 동의 여부 피드백을 획득합니다.
      if (providerName != "Biometrics" && providerName != "Apple") {
        await _promptBiometricRegistration(
          providerName: providerName,
          socialUid: socialUid,
          email: email,
        );
      }
    } catch (e) {
      _showErrorSnackBar("$providerName 로그인 연동 중 오류가 발생했습니다: $e");
    }
  }

  // 1. Google 로그인
  Future<void> _loginWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final googleSignIn = GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: _googleWebClientId,
      );
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        setState(() => _isLoading = false);
        return; // 사용자 취소
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _signInWithSocial(
        providerName: "Google",
        socialUid: googleUser.id,
        email: googleUser.email,
        credential: credential,
      );
    } on PlatformException catch (e) {
      _showErrorSnackBar(_describeGoogleSignInError(e));
    } on FirebaseAuthException catch (e) {
      _showErrorSnackBar('Google 로그인 실패: ${e.message ?? e.code}');
    } catch (e) {
      _showErrorSnackBar('Google 로그인 실패: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _describeGoogleSignInError(PlatformException e) {
    final message = e.message ?? e.details?.toString() ?? '';
    final code = e.code;
    if (code == 'sign_in_failed' &&
        (message.contains('ApiException: 10') ||
            message.toUpperCase().contains('DEVELOPER_ERROR'))) {
      return 'Google 로그인 설정 오류입니다. Firebase Android 앱에 현재 디버그 SHA-1을 등록한 뒤 google-services.json을 갱신해야 합니다.';
    }
    if (code == 'network_error') {
      return 'Google 로그인 네트워크 연결을 확인해 주세요.';
    }
    return 'Google 로그인 실패: ${e.message ?? e.code}';
  }

  // 2. Kakao 로그인
  Future<void> _loginWithKakao() async {
    setState(() => _isLoading = true);
    try {
      bool isInstalled = await kakao.isKakaoTalkInstalled();
      if (isInstalled) {
        await kakao.UserApi.instance.loginWithKakaoTalk();
      } else {
        await kakao.UserApi.instance.loginWithKakaoAccount();
      }

      kakao.User user = await kakao.UserApi.instance.me();

      await _signInWithSocial(
        providerName: "Kakao",
        socialUid: user.id.toString(),
        email: user.kakaoAccount?.email ?? "",
      );
    } catch (e) {
      _showErrorSnackBar('Kakao 로그인 실패: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 3. Apple 로그인
  Future<void> _loginWithApple() async {
    setState(() => _isLoading = true);
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final AuthCredential firebaseCredential =
          OAuthProvider("apple.com").credential(
        idToken: credential.identityToken,
        rawNonce: null,
      );

      await _signInWithSocial(
        providerName: "Apple",
        socialUid: credential.userIdentifier ?? "apple_user",
        email: credential.email ?? "",
        credential: firebaseCredential,
      );
    } catch (e) {
      _showErrorSnackBar('Apple 로그인 실패: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 4. Naver 로그인
  Future<void> _loginWithNaver() async {
    setState(() => _isLoading = true);
    try {
      final NaverLoginResult result = await FlutterNaverLogin.logIn();
      if (result.status != NaverLoginStatus.loggedIn) {
        setState(() => _isLoading = false);
        return;
      }

      await _signInWithSocial(
        providerName: "Naver",
        socialUid: result.account?.id ?? "naver_user",
        email: result.account?.email ?? "",
      );
    } catch (e) {
      _showErrorSnackBar('Naver 로그인 실패: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 5. 생체인식 (Face ID / Touch ID) 로그인
  Future<void> _loginWithBiometrics() async {
    if (!_isBioEnabled || _lastProvider.isEmpty || _lastUid.isEmpty) {
      _showErrorSnackBar(
          "Face ID 연동 정보가 존재하지 않습니다. 먼저 다른 소셜 수단으로 최초 1회 로그인하여 연동해 주세요.");
      return;
    }

    final LocalAuthentication auth = LocalAuthentication();
    try {
      final bool canAuthenticateWithBiometrics = await auth.canCheckBiometrics;
      final bool canAuthenticate =
          canAuthenticateWithBiometrics || await auth.isDeviceSupported();

      if (!canAuthenticate) {
        _showErrorSnackBar("기기에서 Face ID 또는 생체 인식을 지원하지 않거나 설정되어 있지 않습니다.");
        return;
      }

      final bool didAuthenticate = await auth.authenticate(
        localizedReason: '더 편리하고 안전한 몰두 타이머 이용을 위해 Face ID 생체 인증을 진행합니다.',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );

      if (didAuthenticate) {
        setState(() => _isLoading = true);
        // 이전에 등록 저장핑두 원본 소셜 식별자로 즉시 다이렉트 로그인 통과!
        await _signInWithSocial(
          providerName: _lastProvider,
          socialUid: _lastUid,
          email: _lastEmail,
        );
      }
    } catch (e) {
      _showErrorSnackBar("생체 인식 인증 과정 중 오류가 발생했습니다: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 6. 소셜 로그인 완료 후 Face ID 생체 연동 제안 팝업창 (Yes/No 사용자 명시 동의 획득)
  Future<void> _promptBiometricRegistration({
    required String providerName,
    required String socialUid,
    required String email,
  }) async {
    if (_isBioEnabled &&
        _lastUid == socialUid &&
        _lastProvider == providerName) {
      return; // 이미 등록 연동 완료 상태라면 노출하지 않음
    }

    final LocalAuthentication auth = LocalAuthentication();
    final bool canAuthenticateWithBiometrics = await auth.canCheckBiometrics;
    final bool canAuthenticate =
        canAuthenticateWithBiometrics || await auth.isDeviceSupported();

    if (!canAuthenticate) return; // 기기 생체인식 불능 시 통과

    if (!mounted) return;

    await SegaConfirmDialog.show(
      context: context,
      title: 'auth.biometric_prompt_title'.tr(),
      content: 'auth.biometric_prompt_desc'.tr(),
      confirmText: 'auth.yes'.tr(),
      cancelText: 'auth.no'.tr(),
      onConfirm: () async {
        try {
          final box = await Hive.openBox('moldo_bio_settings');
          await box.put('is_bio_enabled', true);
          await box.put('last_provider', providerName);
          await box.put('last_uid', socialUid);
          await box.put('last_email', email);

          if (mounted) {
            AppToast.show(context, 'auth.biometric_success'.tr(),
                type: AppToastType.success);
            _loadBioSettings(); // 즉시 로컬 상태 갱신
          }
        } catch (e) {
          _showErrorSnackBar("Face ID 연동 설정 저장 중 오류가 발생했습니다: $e");
        }
      },
    );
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
                        TextSpan(text: 'mold', style: TextStyle(color: c.heading)),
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
                        if (_isLoading)
                          Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                  vertical: context.rHeight(40.0)),
                              child: CircularProgressIndicator(
                                  color: c.danger),
                            ),
                          )
                        else ...[
                          // 0. Face ID 간편 로그인
                          if (_isBioEnabled) ...[
                            SegaButton(
                              label: 'auth.biometric_btn'.tr(),
                              variant: SegaButtonVariant.brand,
                              size: SegaButtonSize.lg,
                              fullWidth: true,
                              icon: const Icon(
                                  Icons.face_retouching_natural_rounded),
                              onPressed: _loginWithBiometrics,
                            ),
                            SizedBox(height: context.rHeight(16)),
                          ],

                          // 1. Google 로그인
                          _buildSocialButton(
                            text: 'auth.social_google'.tr(),
                            iconPath: 'assets/google_logo.png',
                            backupIcon: Text('G',
                                style: TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.bold,
                                    fontSize: context.rSp(16))),
                            bgColor: Colors.white,
                            textColor: Colors.black87,
                            onPressed: _loginWithGoogle,
                            c: c,
                          ),
                          SizedBox(height: context.rHeight(12)),

                          // 2. Kakao 로그인
                          _buildSocialButton(
                            text: 'auth.social_kakao'.tr(),
                            iconPath: 'assets/kakao_logo.png',
                            backupIcon: Text('K',
                                style: TextStyle(
                                    color: Colors.black87,
                                    fontWeight: FontWeight.bold,
                                    fontSize: context.rSp(16))),
                            bgColor: const Color(0xFFFEE500),
                            textColor: Colors.black87,
                            onPressed: _loginWithKakao,
                            c: c,
                          ),
                          SizedBox(height: context.rHeight(12)),

                          // 3. Naver 로그인
                          _buildSocialButton(
                            text: 'auth.social_naver'.tr(),
                            iconPath: 'assets/naver_logo.png',
                            backupIcon: Text('N',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: context.rSp(16))),
                            bgColor: const Color(0xFF03C75A),
                            textColor: Colors.white,
                            onPressed: _loginWithNaver,
                            c: c,
                          ),

                          if (isAppleAvailable) ...[
                            SizedBox(height: context.rHeight(12)),
                            // 4. Apple 로그인
                            _buildSocialButton(
                              text: 'auth.social_apple'.tr(),
                              backupIcon: Icon(Icons.apple,
                                  color: Colors.white,
                                  size: context.rWidth(20)),
                              bgColor: Colors.black,
                              textColor: Colors.white,
                              onPressed: _loginWithApple,
                              borderColor: c.borderDefault,
                              c: c,
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: context.rHeight(24)),

                  Text(
                    'auth.debug_bypass_hint'.tr(),
                    style: SegaTextStyles.caption
                        .copyWith(color: c.bodySubtle, fontSize: context.rSp(12)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSocialButton({
    required String text,
    String? iconPath,
    required Widget backupIcon,
    required Color bgColor,
    required Color textColor,
    required VoidCallback onPressed,
    required SegaColorTokens c,
    Color? borderColor,
  }) {
    final shadowColor = c.darkStrong;
    return _SegaSocialButton(
      text: text,
      iconPath: iconPath,
      backupIcon: backupIcon,
      bgColor: bgColor,
      textColor: textColor,
      borderColor: borderColor ?? c.borderDefault,
      shadowColor: shadowColor,
      onPressed: onPressed,
    );
  }
}

/// 소셜 브랜드 컬러를 유지하면서 Sega pill/shadow 스타일을 적용한 로그인 버튼.
class _SegaSocialButton extends StatefulWidget {
  final String text;
  final String? iconPath;
  final Widget backupIcon;
  final Color bgColor;
  final Color textColor;
  final Color borderColor;
  final Color shadowColor;
  final VoidCallback onPressed;

  const _SegaSocialButton({
    required this.text,
    this.iconPath,
    required this.backupIcon,
    required this.bgColor,
    required this.textColor,
    required this.borderColor,
    required this.shadowColor,
    required this.onPressed,
  });

  @override
  State<_SegaSocialButton> createState() => _SegaSocialButtonState();
}

class _SegaSocialButtonState extends State<_SegaSocialButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final fontSize = context.rSp(14);
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.iconPath != null) ...[
          Image.asset(
            widget.iconPath!,
            width: context.rWidth(18),
            height: context.rWidth(18),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => widget.backupIcon,
          ),
        ] else ...[
          widget.backupIcon,
        ],
        SizedBox(width: context.rWidth(12)),
        Text(
          widget.text,
          style: TextStyle(
            fontFamily: 'NeoDunggeunmoPro',
            fontSize: fontSize,
            color: widget.textColor,
            letterSpacing: 0.8,
            height: 1.0,
          ),
        ),
      ],
    );

    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(
        0,
        _pressed ? SegaSpacing.buttonPressOffset : 0,
        0,
      ),
      padding: EdgeInsets.symmetric(vertical: context.rHeight(14)),
      decoration: BoxDecoration(
        color: widget.bgColor,
        borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
        border: Border.all(
          color: widget.borderColor,
          width: SegaSpacing.borderButton,
        ),
      ),
      child: content,
    );

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onPressed();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
          boxShadow: _pressed
              ? null
              : SegaShadows.solid(
                  color: widget.shadowColor,
                  offset: SegaSpacing.buttonPressOffset,
                ),
        ),
        child: body,
      ),
    );
  }
}
