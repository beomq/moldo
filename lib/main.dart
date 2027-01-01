import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/core/sentry_service.dart';
import 'package:moldo/core/supabase_config.dart';
import 'package:moldo/core/text_scale.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/core/theme/theme_mode_service.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/firebase_options.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 휴대폰은 세로로 고정한다. iOS는 iPhone과 iPad의 방향을 Info.plist에서 따로
  // 정하므로, 여기서 부르면 iPad와 펼친 iPhone Duo까지 세로로 묶인다.
  if (defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
  }

  const String sentryDsn = String.fromEnvironment('SENTRY_DSN');
  if (sentryDsn.isNotEmpty) {
    await SentryService.init(dsn: sentryDsn, environment: env);
  }

  await EasyLocalization.ensureInitialized();

  // Kakao SDK 초기화
  kakao.KakaoSdk.init(nativeAppKey: 'c91eb2f10c46cbcc8db6a43086e81850');

  await Hive.initFlutter();
  Hive.registerAdapter(StudyDataAdapter());
  // hive_ce는 Duration을 다른 typeId(20)로 저장한다. 기존 어댑터(1)를 계속 써야
  // 이전 버전의 앱도 같은 기록을 읽을 수 있다.
  Hive.registerAdapter(DurationAdapter(), override: true);

  await ThemeModeService.init();

  try {
    await MyApp.initializeBackend();
  } catch (error) {
    debugPrint('Backend initialization failed: $error');
  }

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('ko'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ko'),
      child: const MyApp(),
    ),
  );

  // 분석과 푸시는 앱 사용에 필요하지 않으므로 화면을 띄운 뒤에 켠다.
  unawaited(_initializeFirebase());
}

Future<void> _initializeFirebase() async {
  if (isMockMode) return;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    isFirebaseInitialized = true;
    unawaited(PushService.instance.start(FirebasePushMessaging()));
    await FirebasePerformance.instance.setPerformanceCollectionEnabled(true);
  } catch (error) {
    debugPrint('Firebase initialization failed: $error');
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  /// 화면을 띄우기 전에 필요한 준비. 네트워크를 기다리는 작업을 넣지 않는다.
  static Future<void> initializeBackend() async {
    const isRelease = bool.fromEnvironment('dart.vm.product');
    appEnvironment.requireSupportedBuild(isRelease: isRelease);

    if (isMockMode) {
      await UserSession.open(currentUserUid);
      return;
    }
    // 저장된 세션을 기기에서 읽을 뿐이라 오프라인에서도 끝난다.
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
      // moldo:// 링크는 홈 위젯도 쓴다. 로그인 복귀는 SocialAuthService가 처리한다.
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    isBackendReady = true;
  }

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _isRetrying = false;
  StreamSubscription<AuthState>? _authSubscription;
  VoidCallback? _mockAuthListener;
  bool _hasPublishedWidgetUser = false;
  String? _publishedWidgetUid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeHomeWidget());
    });
  }

  Future<void> _initializeHomeWidget() async {
    await IosHomeWidgetService.initialize();
    if (isMockMode) {
      void listener() => unawaited(
            _publishWidgetUser(
              MockAuthSession.isSignedIn.value ? 'local_test_user' : null,
              defaultNickname,
            ),
          );

      _mockAuthListener = listener;
      MockAuthSession.isSignedIn.addListener(listener);
      listener();
      return;
    }
    _listenToAuth();
  }

  void _listenToAuth() {
    if (!isBackendReady || _authSubscription != null) return;
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        // 토큰 갱신 때도 이벤트가 오므로 사용자가 바뀐 경우만 반영한다.
        final uid = state.session?.user.id;
        if (_hasPublishedWidgetUser && uid == _publishedWidgetUid) return;
        _hasPublishedWidgetUser = true;
        _publishedWidgetUid = uid;
        unawaited(_publishWidgetUser(uid, currentUserDisplayName));
        unawaited(PushService.instance.sync());
      },
      onError: (Object error) => debugPrint('[Auth] $error'),
    );
  }

  Future<void> _publishWidgetUser(String? uid, String fallbackNickname) =>
      IosHomeWidgetService.setActiveUser(
        uid: uid,
        fallbackNickname: fallbackNickname,
        renderAvatar: true,
      );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      unawaited(IosHomeWidgetService.recordAppForeground());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    if (_mockAuthListener case final listener?) {
      MockAuthSession.isSignedIn.removeListener(listener);
    }
    super.dispose();
  }

  Future<void> _retryInitialization() async {
    if (_isRetrying) return;

    setState(() => _isRetrying = true);
    try {
      await MyApp.initializeBackend();
      _listenToAuth();
    } catch (_) {
      // AuthGate의 재시도 화면이 그대로 남는다.
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeModeService.themeModeNotifier,
      builder: (context, themeMode, child) {
        return MaterialApp(
          title: 'Moldo - 나만의 몰두 리듬',
          themeMode: themeMode,
          // ☀️ 라이트 모드 테마 정의
          theme: SegaAppTheme.light(),
          // 🌙 다크 모드 테마 정의
          darkTheme: SegaAppTheme.dark(),
          localizationsDelegates: context.appLocalizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          debugShowCheckedModeBanner: false,
          builder: (context, child) {
            final brightness = Theme.of(context).brightness;
            final style = SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: brightness == Brightness.dark
                  ? Brightness.light
                  : Brightness.dark,
              statusBarBrightness: brightness,
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: style,
              child: fixedTextScale(child!),
            );
          },
          home: AuthGate(
            onRetry: _isRetrying ? null : _retryInitialization,
          ),
        );
      },
    );
  }
}
