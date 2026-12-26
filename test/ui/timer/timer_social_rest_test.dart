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
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/timer/timer_screen.dart';

void main() {
  testWidgets('휴식으로 넘어가면 모임에 휴식 중, 다시 집중하면 집중 중으로 알린다', (tester) async {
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
    // 모의 모임 서비스는 만들 때 반복 타이머를 걸어서, 가짜 시간 밖에서 만든다.
    final service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;
    var shared = '';
    DateTime? startedAt;
    final watch = service.getGroupMembersStatusStream([uid]).listen((mates) {
      if (mates.isEmpty) return;
      shared = mates.single.timerState;
      startedAt = mates.single.currentSessionStartTime;
    });
    addTearDown(watch.cancel);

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
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await settle();
    }

    await settle();
    await tap('바로 시작');
    if (find.text('알림 없이 시작').evaluate().isNotEmpty) await tap('알림 없이 시작');
    expect(shared, 'focusing');

    await tap('중단');
    await tap('휴식하기');
    expect(shared, 'breaking');

    // 휴식 3분째에 앱이 다시 깨어난 것처럼, 저장된 시각을 앞당겨 다시 연다.
    final app = tester.widget(find.byType(EasyLocalization));
    await tester.pumpWidget(const SizedBox());
    await settle();
    final box = Hive.box<dynamic>('settings_$uid');
    final saved =
        Map<dynamic, dynamic>.from(box.get('active_timer_session_v1') as Map);
    final timer = Map<dynamic, dynamic>.from(saved['timer'] as Map);
    for (final key in ['savedAt', 'deadline']) {
      timer[key] = DateTime.parse(timer[key] as String)
          .subtract(const Duration(minutes: 3))
          .toIso8601String();
    }
    await box.put('active_timer_session_v1', {...saved, 'timer': timer});
    startedAt = null;
    await tester.pumpWidget(app);
    await settle();

    expect(shared, 'breaking');
    expect(DateTime.now().difference(startedAt!).inSeconds,
        greaterThanOrEqualTo(170));

    await tap('중단');
    await tap('집중 다시 시작');
    expect(shared, 'focusing');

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
