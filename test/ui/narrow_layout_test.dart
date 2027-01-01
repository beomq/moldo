import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/garden/garden_screen.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';

import '../support/app_fonts.dart';
import '../support/app_translations.dart';
import 'timer/timer_fixture.dart';

void main() {
  setUpAll(loadAppFonts);
  tearDown(() => Hive.close());

  for (final (width, scale) in [(320, 1.0), (320, 1.6), (390, 1.0)]) {
    for (final (name, screen, action) in const [
      ('게임', GameZoneScreen(), '시작'),
      ('정원', GardenScreen(), '젬 상점 💎'),
      ('모임', SocialFeedScreen(), '모임 가입'),
    ]) {
      testWidgets('$width 폭에서 $name의 글씨와 단추가 들어간다 ($scale배)', (tester) async {
        await prepareTimer(tester);
        await tester.runAsync(() async => SocialServiceFactory.create());
        tester.view.physicalSize = Size(width.toDouble(), 700);
        await tester.pumpWidget(EasyLocalization(
          supportedLocales: const [Locale('ko')],
          startLocale: const Locale('ko'),
          saveLocale: false,
          path: 'assets/translations',
          assetLoader: const AppTranslations(),
          child: Builder(
            builder: (context) => MaterialApp(
              locale: context.locale,
              localizationsDelegates: context.appLocalizationDelegates,
              supportedLocales: context.supportedLocales,
              theme: SegaAppTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: screen,
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final button = find.text(action).first;
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        final bounds = tester.getRect(button);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(width));
        if (width == 390) {
          // 줄을 나눌 필요가 없을 때는 기존 카드의 오른쪽 정렬을 유지한다.
          if (screen is GameZoneScreen) {
            final score = tester.getRect(find.text('최고점: 0').first);
            expect(score.right, closeTo(339, 0.5));
          } else if (screen is GardenScreen) {
            expect(bounds.right, closeTo(341, 0.5));
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
