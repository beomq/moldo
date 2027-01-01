import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';

import 'app_translations.dart';

extension LocalizedWidget on WidgetTester {
  /// MaterialApp만 쓰는 단독 화면 검사에도 실제 앱의 한국어 문구를 불러온다.
  Future<void> pumpKorean(Widget child) async {
    await pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('ko')],
      startLocale: const Locale('ko'),
      saveLocale: false,
      path: 'assets/translations',
      assetLoader: const AppTranslations(),
      child: Builder(
        builder: (context) => Localizations(
          locale: context.locale,
          delegates: context.appLocalizationDelegates,
          child: child,
        ),
      ),
    ));
    await pump();
  }
}
