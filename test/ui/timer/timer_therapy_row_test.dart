import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/timer/timer_screen.dart';

void main() {
  const uid = 'local_test_user';

  testWidgets('집중력 테라피 줄의 열기는 설명과 떨어져 있다', (tester) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    for (final name in [
      'dexterous.com/flutter/local_notifications',
      'plugins.flutter.io/shared_preferences',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(name),
        (call) async => call.method == 'getAll' ? <String, Object>{} : true,
      );
    }
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter(), override: true);
    }
    await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
    await Hive.openBox<StudyData>(uid, bytes: Uint8List(0));
    await Hive.openBox<dynamic>('weekly_routines_$uid', bytes: Uint8List(0));
    // 모의 모임 서비스는 만들 때 반복 타이머를 걸어서, 가짜 시간 밖에서 만든다.
    await tester.runAsync(() async => SocialServiceFactory.create());

    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('ko')],
      path: 'assets/translations',
      startLocale: const Locale('ko'),
      assetLoader: const _KoreanFile(),
      child: Builder(
        builder: (context) => MaterialApp(
          theme: SegaAppTheme.light(),
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.appLocalizationDelegates,
          home: TimerScreen(
            totalStudyTime: Duration.zero,
            minBreakTime: Duration.zero,
            maxBreakTime: Duration.zero,
            presetType: 'study',
            onMyPage: () {},
            onGarden: () {},
            onStudyStart: (_, __, ___, ____) {},
          ),
        ),
      ),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final tip = tester.getRect(find.textContaining('Box Breathing'));
    final open = tester.getRect(find.text('열기'));
    expect(open.left - tip.right, greaterThanOrEqualTo(12));

    // 화면을 내리고, 화면이 걸어 둔 타이머가 끝나게 둔다.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}

class _KoreanFile extends AssetLoader {
  const _KoreanFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/ko.json').readAsStringSync())
          as Map<String, dynamic>;
}
