import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:moldo/main.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:flutter_naver_login/flutter_naver_login.dart';
import 'package:flutter_naver_login/interface/types/naver_login_result.dart';
import 'package:flutter_naver_login/interface/types/naver_login_status.dart';
import 'package:local_auth/local_auth.dart';
import 'package:hive/hive.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/responsive.dart';
import 'package:moldo/ui/widget/app_toast.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    if (!isFirebaseInitialized) {
      return const TabPage();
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
    return const Scaffold(
      backgroundColor: Color(0xFF0F0F1A),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: Colors.cyanAccent,
                strokeWidth: 2.5,
              ),
            ),
            SizedBox(height: 16),
            Text(
              '몰두 리듬을 불러오는 중...',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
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

  // 개발자 콘솔 미등록으로 인한 에러 발생 시 테스트 우회 로그인 제공 다이얼로그
  void _showMockBypassDialog(String providerName, String originalError) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF16162A),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.white10)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.amberAccent),
            const SizedBox(width: 8),
            Text('$providerName 연동 우회 안내',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '실제 소셜 SDK 자격증명(개발자 콘솔 Key)이 등록되지 않아 로그인이 실패했습니다.',
              style:
                  TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(8)),
              child: Text(
                '상세 오류: $originalError',
                style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 11,
                    fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '원활한 앱 화면 및 타이머 테스트를 위해 가상 개발자용 테스트 계정으로 우회하여 진입하시겠습니까?',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('취소', style: TextStyle(color: Colors.grey.shade400)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF5A36), // Sunset Coral
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _isLoading = true);
              // 강제 가상 계정 매핑 로그인 실행
              await _signInWithSocial(
                providerName: providerName,
                socialUid: "${providerName.toLowerCase()}_bypass_user",
                email: "${providerName.toLowerCase()}_bypass@moldo.com",
              );
              if (mounted) setState(() => _isLoading = false);
            },
            child: const Text('우회 로그인 진입',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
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
      /*
      if (kDebugMode) {
        // [디버그 모드 모킹] 구글 개발키 설정 우회용 Mock 로그인
        await _signInWithSocial(
          providerName: "Google",
          socialUid: "google_debug_12345",
          email: "google_debug@moldo.com",
        );
        return;
      }
      */

      final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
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
    } catch (e) {
      // 오류 발생 시 가상 로그인 우회 다이얼로그 호출
      _showMockBypassDialog("Google", e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
      _showMockBypassDialog("Kakao", e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 3. Apple 로그인
  Future<void> _loginWithApple() async {
    setState(() => _isLoading = true);
    try {
      if (kDebugMode) {
        // [디버그 모드 모킹] 애플 로그인 우회용 Mock 로그인
        await _signInWithSocial(
          providerName: "Apple",
          socialUid: "apple_debug_12345",
          email: "apple_debug@moldo.com",
        );
        return;
      }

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
      _showMockBypassDialog("Apple", e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 4. Naver 로그인
  Future<void> _loginWithNaver() async {
    setState(() => _isLoading = true);
    try {
      /*
      if (kDebugMode) {
        // [디버그 모드 모킹] 네이버 로그인 우회용 Mock 로그인
        await _signInWithSocial(
          providerName: "Naver",
          socialUid: "naver_debug_12345",
          email: "naver_debug@moldo.com",
        );
        return;
      }
      */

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
      _showMockBypassDialog("Naver", e.toString());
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
        // 이전에 등록 저장해둔 원본 소셜 식별자로 즉시 다이렉트 로그인 통과!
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

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF16162A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.white10),
        ),
        title: Row(
          children: [
            const Icon(Icons.face_unlock_rounded, color: Color(0xFFFF5A36)),
            const SizedBox(width: 8),
            Text('auth.biometric_prompt_title'.tr(),
                style: TextStyle(
                    color: Colors.white,
                    fontSize: context.rSp(16),
                    fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'auth.biometric_prompt_desc'.tr(),
          style: TextStyle(
              color: Colors.white70, fontSize: context.rSp(13), height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('auth.no'.tr(),
                style: TextStyle(
                    color: Colors.grey.shade400, fontSize: context.rSp(13))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF5A36),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(context);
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
            child: Text('auth.yes'.tr(),
                style: TextStyle(
                    fontWeight: FontWeight.bold, fontSize: context.rSp(13))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Apple 로그인은 iOS 및 macOS 플랫폼(또는 디버그 모드)에서만 노출되도록 분기 처리
    final isAppleAvailable = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        kDebugMode;

    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        children: [
          // 배경 데코용 그라데이션 원형 조형물 (글래스모피즘 극대화)
          Positioned(
            top: -50,
            left: -50,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDarkMode
                    ? const Color(0xFF8E75FF)
                    : const Color(0xFF8E75FF)
                        .withValues(alpha: 0.15), // Electric Lavender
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
                color: isDarkMode
                    ? const Color(0xFFFF5A36).withValues(alpha: 0.5)
                    : const Color(0xFFFF5A36)
                        .withValues(alpha: 0.15), // Neon Sunset Coral
              ),
            ),
          ),

          // 메인 카드 콘텐트
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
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
                          color: const Color(0xFFFF5A36)
                              .withValues(alpha: isDarkMode ? 0.3 : 0.1),
                          blurRadius: 15,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        isDarkMode
                            ? 'assets/splash_dark.png'
                            : 'assets/splash.png',
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: isDarkMode
                                ? const Color(0xFF16162A)
                                : Colors.grey.shade100,
                            child: Icon(Icons.diamond_rounded,
                                size: context.rWidth(60),
                                color: const Color(0xFFFF5A36)),
                          );
                        },
                      ),
                    ),
                  ),
                  SizedBox(height: context.rHeight(20)),
                  RichText(
                    text: TextSpan(
                      style: GoogleFonts.comfortaa(
                        fontSize: context.rSp(28),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                      children: [
                        TextSpan(
                          text: 'mold',
                          style: TextStyle(
                              color:
                                  isDarkMode ? Colors.white : Colors.black87),
                        ),
                        const TextSpan(
                          text: 'o',
                          style: TextStyle(color: Color(0xFFFF5A36)),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: context.rHeight(8)),
                  Text(
                    'auth.subtitle'.tr(),
                    style: TextStyle(
                        fontSize: context.rSp(13),
                        color: isDarkMode
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                        letterSpacing: 0.5),
                  ),
                  SizedBox(height: context.rHeight(36)),

                  // 반투명 글래스모피즘 컨테이너
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(context.rWidth(28)),
                      color: isDarkMode
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.white.withValues(alpha: 0.75),
                      border: Border.all(
                          color: isDarkMode
                              ? Colors.white.withValues(alpha: 0.1)
                              : Colors.black.withValues(alpha: 0.08),
                          width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDarkMode ? 0.3 : 0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    padding: EdgeInsets.all(context.rWidth(24.0)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'auth.easy_start'.tr(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: context.rSp(15),
                              fontWeight: FontWeight.bold,
                              color:
                                  isDarkMode ? Colors.white70 : Colors.black54),
                        ),
                        SizedBox(height: context.rHeight(24)),
                        if (_isLoading)
                          Center(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                  vertical: context.rHeight(40.0)),
                              child: const CircularProgressIndicator(
                                  color: Color(0xFFFF5A36)),
                            ),
                          )
                        else ...[
                          // 0. Face ID 간편 로그인 (로컬 기기 연동 정보가 존재할 때만 최우선 단추로 동적 노출)
                          if (_isBioEnabled) ...[
                            _buildSocialButton(
                              text: 'auth.biometric_btn'.tr(),
                              backupIcon: Icon(
                                  Icons.face_retouching_natural_rounded,
                                  color: Colors.white,
                                  size: context.rWidth(20)),
                              bgColor: const Color(0xFF16162A),
                              textColor: Colors.white,
                              onPressed: _loginWithBiometrics,
                              borderSide: const BorderSide(
                                  color: Color(0xFFFF5A36), width: 1.5),
                            ),
                            SizedBox(height: context.rHeight(16)),
                          ],

                          // 1. Google 로그인 (브랜드 규격)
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
                          ),
                          SizedBox(height: context.rHeight(12)),

                          // 2. Kakao 로그인 (브랜드 규격)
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
                          ),
                          SizedBox(height: context.rHeight(12)),

                          // 3. Naver 로그인 (브랜드 규격)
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
                          ),

                          if (isAppleAvailable) ...[
                            SizedBox(height: context.rHeight(12)),
                            // 4. Apple 로그인 (브랜드 규격)
                            _buildSocialButton(
                              text: 'auth.social_apple'.tr(),
                              backupIcon: Icon(Icons.apple,
                                  color: Colors.white,
                                  size: context.rWidth(20)),
                              bgColor: Colors.black,
                              textColor: Colors.white,
                              onPressed: _loginWithApple,
                              borderSide:
                                  const BorderSide(color: Colors.white24),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: context.rHeight(24)),

                  Text(
                    'auth.debug_bypass_hint'.tr(),
                    style: TextStyle(
                        fontSize: context.rSp(11), color: Colors.grey.shade500),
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
    BorderSide? borderSide,
  }) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: bgColor,
        foregroundColor: textColor,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.rWidth(16))),
        padding: EdgeInsets.symmetric(vertical: context.rHeight(14)),
        elevation: 1,
        side: borderSide,
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (iconPath != null) ...[
            Image.asset(
              iconPath,
              width: context.rWidth(18),
              height: context.rWidth(18),
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => backupIcon,
            ),
          ] else ...[
            backupIcon,
          ],
          SizedBox(width: context.rWidth(12)),
          Text(
            text,
            style: TextStyle(
                fontSize: context.rSp(14),
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2),
          ),
        ],
      ),
    );
  }
}
