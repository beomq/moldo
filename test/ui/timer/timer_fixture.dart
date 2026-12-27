import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/timer/timer_screen.dart';

Future<String> prepareTimer(WidgetTester tester) async {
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
  final uid = currentUserUid;
  if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
  if (!Hive.isAdapterRegistered(1)) {
    Hive.registerAdapter(DurationAdapter(), override: true);
  }
  await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
  await Hive.openBox<StudyData>(uid, bytes: Uint8List(0));
  await Hive.openBox<dynamic>('weekly_routines_$uid', bytes: Uint8List(0));
  await UserSession.open(uid);
  return uid;
}

Future<void> showTimer(WidgetTester tester) async {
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
}

class _KoreanFile extends AssetLoader {
  const _KoreanFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/ko.json').readAsStringSync())
          as Map<String, dynamic>;
}
