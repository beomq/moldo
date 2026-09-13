import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/ui/settings/settings_screen.dart';
import 'package:moldo/ui/timer/widget/meditation_therapy_widget.dart';

void main() {
  late Directory tempDirectory;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (methodCall) async =>
          methodCall.method == 'getAll' ? <String, Object>{} : null,
    );
    await EasyLocalization.ensureInitialized();
    tempDirectory = Directory.systemTemp.createTempSync('settings-layout-');
    Hive.init(tempDirectory.path);
  });

  tearDownAll(() async {
    await Hive.close();
    tempDirectory.deleteSync(recursive: true);
  });

  testWidgets('좁은 화면에서도 언어와 화면 모드 설명을 자르지 않는다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpLocalized(tester, const SettingsScreen());
    await tester.pumpAndSettle();

    final languageTitle =
        tester.widget<Text>(find.text('앱 표시 언어 / App Language'));
    final themeDescription =
        tester.widget<Text>(find.text('시스템 설정에 따라 자동으로 전환됩니다'));

    expect(languageTitle.overflow, isNot(TextOverflow.ellipsis));
    expect(themeDescription.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.takeException(), isNull);
  });

  testWidgets('좁은 화면에서도 테라피 제목과 사운드 이름을 자르지 않는다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpLocalized(tester, const MeditationTherapyWidget());
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text('집중력 테라피'));
    expect(title.overflow, isNot(TextOverflow.ellipsis));

    await tester.tap(find.text('백색소음 플레이어'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(ListView), const Offset(-180, 0));
    await tester.pump(const Duration(milliseconds: 300));

    final singingBowl = tester.widget<Text>(find.text('싱잉볼 명상'));
    expect(singingBowl.maxLines, isNot(1));
    expect(singingBowl.overflow, isNot(TextOverflow.ellipsis));
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('싱잉볼 명상'))
          .didExceedMaxLines,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('영어 테마 버튼과 테라피 사운드 이름도 좁은 화면에 맞는다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpLocalized(
      tester,
      const SettingsScreen(),
      locale: const Locale('en'),
    );
    await tester.pumpAndSettle();

    for (final label in ['System', 'Light', 'Dark']) {
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(label))
            .didExceedMaxLines,
        isFalse,
      );
    }
    expect(tester.takeException(), isNull);

    await _pumpLocalized(
      tester,
      const MeditationTherapyWidget(),
      locale: const Locale('en'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ambient Sounds'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.drag(find.byType(ListView), const Offset(-180, 0));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Singing Bowl'))
          .didExceedMaxLines,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpLocalized(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('ko'),
}) {
  return tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('ko'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ko'),
      startLocale: locale,
      assetLoader: const _TestAssetLoader(),
      child: Builder(
        builder: (context) => MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          home: Scaffold(
            body: TickerMode(enabled: false, child: child),
          ),
        ),
      ),
    ),
  );
}

class _TestAssetLoader extends AssetLoader {
  const _TestAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) {
    final isEnglish = locale.languageCode == 'en';
    return Future.value({
      'main': {
        'app_language_label':
            isEnglish ? 'App Language' : '앱 표시 언어 / App Language',
        'app_language_desc': isEnglish ? 'Set to English' : '한국어로 설정됨',
        'logout': isEnglish ? 'Log out' : '로그아웃',
        'unregister': isEnglish ? 'Delete account' : '회원 탈퇴',
        'logout_confirm': isEnglish ? 'Do you want to log out?' : '로그아웃하시겠습니까?',
        'unregister_confirm': isEnglish ? 'Delete your account?' : '탈퇴하시겠습니까?',
      },
      'settings': {
        'title': isEnglish ? 'Settings' : '설정',
        'general_settings': isEnglish ? 'General Settings' : '일반 설정',
        'account_settings': isEnglish ? 'Account Settings' : '계정 설정',
        'theme_label': isEnglish ? 'Theme' : '화면 모드',
        'theme_desc': isEnglish
            ? 'Follows the system appearance by default'
            : '시스템 설정에 따라 자동으로 전환됩니다',
        'theme_system': isEnglish ? 'System' : '시스템',
        'theme_light': isEnglish ? 'Light' : '라이트',
        'theme_dark': isEnglish ? 'Dark' : '다크',
        'live_notification_label': isEnglish ? 'Live notification' : '실시간 알림',
        'live_notification_desc': isEnglish
            ? 'Shows the remaining time while the app is in the background'
            : '백그라운드에서 남은 시간을 실시간으로 알려드려요',
        'live_notification_denied': isEnglish
            ? 'Notification permission was denied.'
            : '알림 권한이 거부되었습니다.',
        'live_activity_disabled': isEnglish
            ? 'Live Activities are disabled. Enable them for Moldo in system settings.'
            : '실시간 현황이 꺼져 있습니다. 기기 설정에서 몰두의 실시간 현황을 켜 주세요.',
        'live_activity_unsupported': isEnglish
            ? 'Live Activities are not available on this device.'
            : '이 기기에서는 실시간 현황을 사용할 수 없습니다.',
        'live_notification_enabled':
            isEnglish ? 'Live notification enabled.' : '실시간 알림이 켜졌습니다.',
        'live_notification_disabled':
            isEnglish ? 'Live notification disabled.' : '실시간 알림이 꺼졌습니다.',
        'app_version': isEnglish ? 'App Version' : '앱 버전',
        'app_version_val': '1.0.0',
      },
      'therapy': {
        'title': isEnglish ? 'Focus Therapy' : '집중력 테라피',
        'breath_guide': isEnglish ? 'Box Breathing' : '상자 호흡 명상',
        'sound_guide': isEnglish ? 'Ambient Sounds' : '백색소음 플레이어',
        'breath_tip': isEnglish ? 'Focus on your breathing.' : '호흡에 집중해 보세요.',
        'breath_stop': isEnglish ? 'Pause' : '멈춤',
        'breath_start': isEnglish ? 'Start' : '시작',
        'sound_rain': isEnglish ? 'Rain' : '빗소리',
        'sound_forest': isEnglish ? 'Forest Night' : '숲속 바람',
        'sound_cafe': isEnglish ? 'Cozy Cafe' : '카페 소음',
        'sound_singing_bowl': isEnglish ? 'Singing Bowl' : '싱잉볼 명상',
        'sound_ocean': isEnglish ? 'Ocean Waves' : '파도 소리',
        'sound_stopped': isEnglish ? 'Playback Stopped' : '재생 중인 사운드 없음',
        'sound_stopped_desc': isEnglish
            ? 'Choose an ambient sound to support your focus.'
            : '원하는 백색소음을 선택하여 집중력을 높이세요.',
      },
    });
  }
}
