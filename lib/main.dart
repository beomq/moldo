import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/core/theme/theme_mode_service.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/firebase_options.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/sentry_service.dart';
import 'package:moldo/core/text_scale.dart';

late final Box<StudyData> datas;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 타이머 레이아웃은 세로 화면을 기준으로 만들어졌다.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);

  const String sentryDsn = String.fromEnvironment('SENTRY_DSN');
  if (sentryDsn.isNotEmpty) {
    await SentryService.init(
      dsn: sentryDsn,
      environment: env,
      release: 'moldo@1.0.6+9',
    );
  }

  await EasyLocalization.ensureInitialized();

  // Kakao SDK 초기화
  kakao.KakaoSdk.init(nativeAppKey: 'c91eb2f10c46cbcc8db6a43086e81850');

  await Hive.initFlutter();
  Hive.registerAdapter(StudyDataAdapter());
  Hive.registerAdapter(DurationAdapter());

  await ThemeModeService.init();

  try {
    await MyApp.initializeFirebase();
  } catch (_) {
    isFirebaseInitialized = false;
    debugPrint('Firebase initialization failed.');
  }

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('ko'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ko'),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const String name = 'Awesome Notifications - Example App';
  static const Color mainColor = Colors.deepPurple;

  const MyApp({super.key});

  static Future<void> initializeFirebase() async {
    const isRelease = bool.fromEnvironment('dart.vm.product');
    appEnvironment.requireSupportedBuild(isRelease: isRelease);

    if (!appEnvironment.usesFirebase) {
      isFirebaseInitialized = false;
      await _openUserBoxes(null);
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      isFirebaseInitialized = true;
      await FirebasePerformance.instance.setPerformanceCollectionEnabled(true);
      await _openUserBoxes(FirebaseAuth.instance.currentUser);
    } catch (_) {
      isFirebaseInitialized = false;
      rethrow;
    }
  }

  static Future<void> _openUserBoxes(User? user) async {
    final userUid = user?.uid ?? 'local_test_user';
    datas = await Hive.openBox<StudyData>(userUid);
    await Hive.openBox('moldo_bio_settings');
    if (user != null) {
      try {
        await synchronizeUserProfile(user: user);
      } on Object catch (error) {
        debugPrint('[ProfileSync] 시작 프로필 동기화 실패: $error');
      }
    }
  }

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _isRetryingFirebase = false;
  StreamSubscription<User?>? _authSubscription;
  VoidCallback? _mockAuthListener;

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
              '몰두 사용자',
            ),
          );

      _mockAuthListener = listener;
      MockAuthSession.isSignedIn.addListener(listener);
      listener();
      return;
    }
    _listenToFirebaseAuth();
  }

  void _listenToFirebaseAuth() {
    if (!isFirebaseInitialized || _authSubscription != null) return;
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
          (user) => unawaited(
            _publishWidgetUser(user?.uid, user?.displayName ?? '몰두 사용자'),
          ),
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

  Future<void> _retryFirebaseInitialization() async {
    if (_isRetryingFirebase) {
      return;
    }

    setState(() => _isRetryingFirebase = true);
    try {
      await MyApp.initializeFirebase();
      _listenToFirebaseAuth();
    } catch (_) {
      // AuthGate remains on the blocking retry surface.
    } finally {
      if (mounted) {
        setState(() => _isRetryingFirebase = false);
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
          localizationsDelegates: context.localizationDelegates,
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
            onRetry: _isRetryingFirebase ? null : _retryFirebaseInitialization,
          ),
        );
      },
    );
  }
}
