import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/auth/auth_gate.dart';
import 'package:moldo/ui/garden/garden_screen.dart';
import 'package:moldo/ui/my_page/my_page_screen.dart';
import 'package:moldo/ui/settings/game/breathe_sync_game.dart';
import 'package:moldo/ui/settings/game/card_match_game.dart';
import 'package:moldo/ui/settings/game/distraction_slasher_game.dart';
import 'package:moldo/ui/settings/game/stroop_matcher_game.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/ui/settings/settings_screen.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/social/widget/group_create_dialog.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:moldo/ui/widget/sega_bottom_nav.dart';

import '../support/app_fonts.dart';
import '../support/app_translations.dart';
import 'timer/timer_fixture.dart';

void main() {
  setUpAll(loadAppFonts);
  tearDown(() => Hive.close());

  testWidgets('English labels and personal text at normal and large type',
      (tester) async {
    final uid = await prepareTimer(tester);
    final box = Hive.box<dynamic>('settings_$uid');
    const nickname = '수민';
    const room = '토요일 독서회';
    const goal = '책 한 권 읽기';
    await box.put('nickname', nickname);
    await box.put('morning_reminder_enabled', false);
    await box.put('notification_permission_prompted', true);
    await Hive.box<dynamic>('weekly_routines_$uid').put(1, {
      'dayOfWeek': 1,
      'title': goal,
      'category': '독서',
      'targetMinutes': 60,
    });
    final service =
        (await tester.runAsync(() async => SocialServiceFactory.create()))!;
    const groupId = 'reading';
    await service.createGroup(MoldoGroup.fromMap({
      'groupId': groupId,
      'groupName': room,
      'category': '독서',
      'creatorUid': uid,
      'members': [uid],
      'targetStudySeconds': 3600,
    }));
    for (final scale in [1.0, 1.6]) {
      final current = ValueNotifier<Widget>(const TabPage());
      addTearDown(current.dispose);
      await tester.pumpWidget(EasyLocalization(
        supportedLocales: const [Locale('ko'), Locale('en')],
        startLocale: const Locale('en'),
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
            home: ValueListenableBuilder<Widget>(
              valueListenable: current,
              builder: (_, page, __) => page,
            ),
          ),
        ),
      ));

      final violations = <String>{};
      Future<void> inspect(String screen, [Widget? page]) async {
        if (page != null) current.value = page;
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final labels = tester
            .widgetList<RichText>(find.byType(RichText))
            .map((w) => w.text.toPlainText())
            .where((label) => label.trim().isNotEmpty);
        expect(labels, isNotEmpty, reason: screen);
        expect(tester.takeException(), isNull, reason: screen);
        debugPrint('$screen at $scale×: ${labels.length} labels');
        for (final label in labels) {
          final ui = label
              .replaceAll(nickname, '')
              .replaceAll(room, '')
              .replaceAll(goal, '');
          if (RegExp('[가-힣ㄱ-ㅎㅏ-ㅣ]').hasMatch(ui)) {
            violations.add('$screen: $label');
          }
        }
      }

      Future<void> open(String text) async {
        final match = find.text(text);
        if (match.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            match,
            180,
            scrollable: find.byType(Scrollable).first,
          );
        }
        final button = match.first;
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await inspect(text);
      }

      Future<void> closeDialog() async {
        Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
        await tester.pumpAndSettle();
      }

      await inspect('Home');
      expect(find.text("Today's Focus"), findsOneWidget);
      await open('Set Goal');
      expect(find.text("Choose today's goal"), findsOneWidget);
      await closeDialog();
      final home = tester.element(find.byType(SegaBottomNav));
      await home.setLocale(const Locale('ko'));
      await tester.pumpAndSettle();
      expect(find.text('목표 선택'), findsOneWidget);
      await home.setLocale(const Locale('en'));
      await inspect('Home after switching back');
      expect(find.text('Set Goal'), findsOneWidget);
      await inspect('Square', const SocialFeedScreen());
      await inspect(
          'New group', Scaffold(body: GroupCreateDialog(onCreated: () {})));
      await inspect(
          'Group',
          GroupDetailBoardScreen(
            groupId: groupId,
            socialService: service,
            myUid: uid,
          ));
      expect(find.text(room), findsOneWidget);
      for (final tab in ['Monster', 'Goals', 'Focus ranks', 'Game ranks']) {
        await open(tab);
      }
      await inspect('Garden', const GardenScreen());
      await open('Gem Shop 💎');
      await closeDialog();
      await open('Style Ore');
      await closeDialog();
      await inspect('My Page', const MyPageScreen());
      expect(find.textContaining(nickname), findsWidgets);
      expect(find.textContaining(goal), findsWidgets);
      await open(goal);
      await closeDialog();
      await inspect('Games', const GameZoneScreen());
      await inspect(
          'Breathing',
          BreatheSyncScreen(
            groupId: groupId,
            myUid: uid,
            onGameComplete: (_) {},
          ));
      await inspect(
          'Cards',
          CardMatchScreen(
            groupId: groupId,
            myUid: uid,
            onGameComplete: (_) {},
          ));
      await inspect(
          'Slasher',
          DistractionSlasherScreen(
            groupId: groupId,
            myUid: uid,
            onGameComplete: (_) {},
          ));
      await inspect(
          'Stroop',
          StroopMatcherScreen(
            groupId: groupId,
            myUid: uid,
            onGameComplete: (_) {},
          ));
      await inspect('Settings', const SettingsScreen());
      if (isMockMode) {
        MockAuthSession.signOut();
        addTearDown(MockAuthSession.reset);
        await inspect('Signed out', const AuthGate());
        expect(find.byKey(const Key('mock-login')), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
      MockAuthSession.reset();
      expect(violations, isEmpty, reason: 'at $scale×');
    }
  });
}
