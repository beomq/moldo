import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/my_page/my_page_screen.dart';

import '../../support/app_fonts.dart';

void main() {
  const uid = 'local_test_user';

  // 테스트 기본 글꼴은 글자가 더 넓어서, 앱 글꼴을 불러 실제 너비로 잰다.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('360 너비, 글씨 $scale배에서 마이페이지가 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(360, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(StudyDataAdapter());
      }
      final records = await Hive.openBox<StudyData>(uid, bytes: Uint8List(0));
      final settings =
          await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
      await Hive.openBox<dynamic>('weekly_routines_$uid', bytes: Uint8List(0));
      addTearDown(Hive.close);

      // 누적 시간, 연속 일수, 보너스가 모두 긴 문구가 되는 기록.
      final now = DateTime.now();
      String date(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
      for (var i = 399; i >= 0; i--) {
        await records.add(StudyData(
          date: date(DateTime(now.year, now.month, now.day - i)),
          totalStudyTime: '2:44:00.000000',
          targetedStudyTime: '2:00:00.000000',
          totalBreakTime: '0:00:00.000000',
          studyAndBreakTime: const [],
        ));
      }
      await settings.putAll({
        'current_streak': 400,
        'last_success_date': date(now),
        'garden_level': 12,
        'garden_exp': 340,
      });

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
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const MyPageScreen(),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // 숨겨서 크기만 잡는 사본은 빼고 화면에 보이는 글자를 잰다.
      Rect drawn(Finder text) => tester.getRect(text.hitTestable());

      final values = [
        find.textContaining('1093시간'),
        find.text('136.7%'),
        find.text('400일'),
      ].map(drawn).toList();
      expect(values[1].height, closeTo(values[0].height, 0.1));
      expect(values[2].height, closeTo(values[0].height, 0.1));

      final labels = [
        find.text('총 몰입 시간'),
        find.text('평균 달성률'),
        find.text('학습 누적일'),
      ].map(drawn).toList();
      expect(labels[1].top, closeTo(labels[0].top, 0.1));
      expect(labels[2].top, closeTo(labels[0].top, 0.1));

      // 좁으면 줄여 그리지 않고 다음 줄로 내린다.
      final level = tester.getRect(find.textContaining('현재 등급'));
      final days = tester.getRect(find.textContaining('누적 집중일'));
      expect(level.height, greaterThanOrEqualTo(days.height - 0.1));

      // 100시간부터는 분을 뺀다.
      expect(find.text('1093시간').hitTestable(), findsOneWidget);

      // 주 후반에는 오늘 카드가 처음부터 화면에 나오지 않는다.
      final today = find.text('오늘');
      await tester.scrollUntilVisible(
        today,
        100,
        scrollable: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.right,
        ),
      );
      await tester.pumpAndSettle();
      expect(today.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _KoreanFile extends AssetLoader {
  const _KoreanFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/ko.json').readAsStringSync())
          as Map<String, dynamic>;
}
