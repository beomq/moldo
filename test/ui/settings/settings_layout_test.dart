import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/ui/settings/settings_screen.dart';
import 'package:moldo/ui/timer/widget/meditation_therapy_widget.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:package_info_plus/package_info_plus.dart';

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
    PackageInfo.setMockInitialValues(
      appName: 'moldo',
      packageName: 'com.beomseok.moldo',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    tempDirectory = Directory.systemTemp.createTempSync('settings-layout-');
    Hive.init(tempDirectory.path);
    // 알림 관리자는 초기화를 한 번만 해서, 테스트의 가짜 시간 밖에서 먼저 해 둔다.
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => true,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.beomseok.moldo/time_zone'),
      (call) async => 'Asia/Seoul',
    );
    await NotificationManager().init();
    // 화면 테스트의 가짜 시간 안에서는 파일 상자가 끝까지 열리지 않아 먼저 연다.
    await Hive.openBox<dynamic>('settings_local_test_user',
        bytes: Uint8List(0));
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
        tester.widget<Text>(find.text('시스템 설정에 따라 자동으로 전환돼요'));

    expect(languageTitle.overflow, isNot(TextOverflow.ellipsis));
    expect(themeDescription.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.takeException(), isNull);
  });

  testWidgets('화면 읽기에서 두 알림 스위치를 이름과 상태로 구별한다', (tester) async {
    final box = Hive.box<dynamic>('settings_local_test_user');
    await box.putAll({
      'realtime_notification_enabled': false,
      'morning_reminder_enabled': true,
    });
    await _pumpLocalized(tester, const SettingsScreen());
    await tester.pumpAndSettle();

    final switches = find.byType(Switch);
    for (final (index, label) in ['실시간 알림', '아침 8시 알림'].indexed) {
      final toggle = switches.at(index);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(toggle),
        isSemantics(
          label: label,
          hasTapAction: true,
          hasToggledState: true,
          isToggled: index == 1,
        ),
      );
    }
  });

  testWidgets('설정에서 현재 언어와 화면 모드의 선택 상태를 읽을 수 있다', (tester) async {
    await _pumpLocalized(tester, const SettingsScreen());
    await tester.pumpAndSettle();

    for (final label in ['한국어', '시스템']) {
      expect(tester.getSemantics(find.text(label)),
          isSemantics(isSelected: true, hasTapAction: true));
    }
    for (final label in ['English', '다크']) {
      expect(tester.getSemantics(find.text(label)),
          isSemantics(isSelected: false, hasSelectedState: true));
    }
  });

  testWidgets('설치된 앱의 버전을 보여 준다', (tester) async {
    await _pumpLocalized(tester, const SettingsScreen());
    await tester.pumpAndSettle();

    expect(find.text('1.2.3 (45)', skipOffstage: false), findsOneWidget);
  });

  testWidgets('좁은 화면에서도 테라피 제목을 자르지 않고 소리 없는 백색소음 탭은 없다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpLocalized(tester, const MeditationTherapyWidget());
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.text('집중력 테라피'));
    expect(title.overflow, isNot(TextOverflow.ellipsis));
    expect(find.text('백색소음 플레이어'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('아침 알림을 끄면 저장하고 예약된 아침 알림을 취소한다', (tester) async {
    final cancelled = <int>[];
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'cancel') {
          cancelled.add((call.arguments as Map)['id'] as int);
        }
        return true;
      },
    );
    final box = Hive.box<dynamic>('settings_local_test_user');

    await _pumpLocalized(tester, const SettingsScreen());
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('morning_reminder_switch'));
    await tester.scrollUntilVisible(toggle, 200,
        scrollable: find.byType(Scrollable).first);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    await tapAndFinish(tester, toggle);

    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(box.get('morning_reminder_enabled'), isFalse);
    expect(cancelled, [500]);
    AppToast.dismiss();
    await tester.pumpAndSettle();
  });

  Future<Finder> openMorningSwitch(
      WidgetTester tester, Future<Object?> Function(MethodCall) handler) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      handler,
    );
    await _pumpLocalized(tester, const SettingsScreen());
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('morning_reminder_switch'));
    await tester.scrollUntilVisible(toggle, 200,
        scrollable: find.byType(Scrollable).first);
    return toggle;
  }

  testWidgets('아침 알림을 다시 켜면 바로 예약한다', (tester) async {
    final box = Hive.box<dynamic>('settings_local_test_user');
    await box.put('morning_reminder_enabled', false);
    final scheduled = <int>[];
    final toggle = await openMorningSwitch(tester, (call) async {
      if (call.method == 'zonedSchedule') {
        scheduled.add((call.arguments as Map)['id'] as int);
      }
      return true;
    });

    await tapAndFinish(tester, toggle);

    expect(scheduled, [500]);
    expect(box.get('morning_reminder_enabled'), isTrue);
  });

  testWidgets('모임 알림을 끄면 종류를 고를 수 없고, 다시 켜면 고른 것이 남아 있다', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final box = Hive.box<dynamic>('settings_local_test_user');
    await openMorningSwitch(tester, (call) async => true);
    Switch toggle(String key) =>
        tester.widget<Switch>(find.byKey(ValueKey(key)));
    final request = GroupNoticeKind.joinRequest.settingKey;

    await tapAndFinish(tester, find.byKey(ValueKey(request)));
    await tapAndFinish(
        tester, find.byKey(const ValueKey(groupNoticesEnabledKey)));
    expect(enabledGroupNotices(box), isEmpty);
    for (final kind in GroupNoticeKind.values) {
      expect(toggle(kind.settingKey).onChanged, isNull);
    }

    await tapAndFinish(
        tester, find.byKey(const ValueKey(groupNoticesEnabledKey)));
    expect(enabledGroupNotices(box),
        {GroupNoticeKind.joinApproved, GroupNoticeKind.meetStart});
    expect(toggle(request).value, isFalse);
  });

  testWidgets('예약 취소에 실패하면 스위치를 되돌리고 알려 준다', (tester) async {
    final box = Hive.box<dynamic>('settings_local_test_user');
    await box.put('morning_reminder_enabled', true);
    final toggle = await openMorningSwitch(tester, (call) async {
      if (call.method == 'cancel') throw PlatformException(code: 'failed');
      return true;
    });

    await tapAndFinish(tester, toggle);

    expect(tester.takeException(), isNull);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(box.get('morning_reminder_enabled'), isTrue);
    expect(find.text('아침 알림 설정을 바꾸지 못했어요'), findsOneWidget);
    AppToast.dismiss();
    await tester.pumpAndSettle();
  });

  testWidgets('휴대폰 알림이 꺼져 있으면 고른 값은 두고 오지 않는다고 알려 준다', (tester) async {
    final box = Hive.box<dynamic>('settings_local_test_user');
    await box.putAll({
      'morning_reminder_enabled': false,
      'notification_permission_prompted': true,
    });
    final toggle = await openMorningSwitch(
        tester, (call) async => call.method != 'areNotificationsEnabled');

    await tapAndFinish(tester, toggle);

    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(box.get('morning_reminder_enabled'), isTrue);
    expect(find.text('휴대폰의 알림이 꺼져 있어 아침 알림이 오지 않아요'), findsOneWidget);
    AppToast.dismiss();
    await tester.pumpAndSettle();
  });

  testWidgets('바꾸는 동안에는 아침 알림 스위치를 다시 누를 수 없다', (tester) async {
    final box = Hive.box<dynamic>('settings_local_test_user');
    await box.put('morning_reminder_enabled', false);
    final held = Completer<bool>();
    final toggle = await openMorningSwitch(tester,
        (call) async => call.method == 'zonedSchedule' ? held.future : true);

    await tapAndFinish(tester, toggle);
    expect(tester.widget<Switch>(toggle).onChanged, isNull);

    held.complete(true);
    await tapAndFinish(tester, find.text('아침 8시 알림'));
    expect(tester.widget<Switch>(toggle).onChanged, isNotNull);
  });

  testWidgets('영어 테마 버튼도 좁은 화면에 맞는다', (tester) async {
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
  });
}

/// 알림 초기화를 가짜 시간 밖에서 했기 때문에, 그 뒤를 잇는 작업은 실제 이벤트
/// 루프가 돌아야 진행된다.
Future<void> tapAndFinish(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }
  await tester.pumpAndSettle();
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
          localizationsDelegates: context.appLocalizationDelegates,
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
      'settings_copy': {'ko': isEnglish ? 'Korean' : '한국어'},
      'main': {
        'app_language_label':
            isEnglish ? 'App Language' : '앱 표시 언어 / App Language',
        'app_language_desc': isEnglish ? 'Set to English' : '한국어로 설정됨',
        'logout': isEnglish ? 'Log out' : '로그아웃',
        'unregister': isEnglish ? 'Delete account' : '회원 탈퇴',
        'logout_confirm': isEnglish ? 'Do you want to log out?' : '로그아웃할까요?',
        'unregister_confirm': isEnglish ? 'Delete your account?' : '탈퇴할까요?',
      },
      'settings': {
        'title': isEnglish ? 'Settings' : '설정',
        'general_settings': isEnglish ? 'General Settings' : '일반 설정',
        'morning_reminder_failed': '아침 알림 설정을 바꾸지 못했어요',
        'morning_reminder_blocked': '휴대폰의 알림이 꺼져 있어 아침 알림이 오지 않아요',
        'morning_reminder_label': '아침 8시 알림',
        'account_settings': isEnglish ? 'Account Settings' : '계정 설정',
        'theme_label': isEnglish ? 'Theme' : '화면 모드',
        'theme_desc': isEnglish
            ? 'Follows the system appearance by default'
            : '시스템 설정에 따라 자동으로 전환돼요',
        'theme_system': isEnglish ? 'System' : '시스템',
        'theme_light': isEnglish ? 'Light' : '라이트',
        'theme_dark': isEnglish ? 'Dark' : '다크',
        'live_notification_label': isEnglish ? 'Live notification' : '실시간 알림',
        'live_notification_desc': isEnglish
            ? 'Shows the remaining time while the app is in the background'
            : '백그라운드에서 남은 시간을 실시간으로 알려드려요',
        'app_version': isEnglish ? 'App Version' : '앱 버전',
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
