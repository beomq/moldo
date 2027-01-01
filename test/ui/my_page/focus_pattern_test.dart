import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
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

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
  });

  for (final language in ['ko', 'en']) {
    testWidgets('320 너비에서 집중과 휴식의 평균이 넘치지 않는다 ($language)', (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(StudyDataAdapter());
      }
      final records = await Hive.openBox<StudyData>(uid, bytes: Uint8List(0));
      await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
      await Hive.openBox<dynamic>('weekly_routines_$uid', bytes: Uint8List(0));
      addTearDown(Hive.close);
      for (final day in ['2026-12-20', '2026-12-21']) {
        await records.add(StudyData(
          date: day,
          totalStudyTime: '0:50:00.000000',
          targetedStudyTime: '1:00:00.000000',
          totalBreakTime: '0:10:00.000000',
          studyAndBreakTime: const [],
        ));
      }

      await tester.pumpWidget(EasyLocalization(
        supportedLocales: const [Locale('ko'), Locale('en')],
        path: 'assets/translations',
        startLocale: Locale(language),
        saveLocale: false,
        assetLoader: const _TranslationFiles(),
        child: Builder(
          builder: (context) => MaterialApp(
            theme: SegaAppTheme.light(),
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.appLocalizationDelegates,
            home: const MyPageScreen(),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      await Scrollable.ensureVisible(
        tester.element(find.byIcon(Icons.auto_awesome, skipOffstage: false)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('20.0%'), findsOneWidget);
      expect(find.textContaining('1:0.20'), findsOneWidget);
    });
  }
}

class _TranslationFiles extends AssetLoader {
  const _TranslationFiles();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}
