import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/ui/garden/garden_screen.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';

void main() {
  Future<void> pumpBody(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: SegaAppTheme.dark(),
        home: const AppScaffold(
          title: '제목',
          body: AppPageBody(
            primary: [Text('첫째')],
            secondary: [Text('둘째')],
          ),
        ),
      ),
    );
  }

  testWidgets('접은 Duo에서는 카드를 한 단으로 쌓는다', (tester) async {
    await pumpBody(tester, const Size(466, 678));

    final first = tester.getRect(find.text('첫째'));
    final second = tester.getRect(find.text('둘째'));
    expect(second.top, greaterThan(first.bottom));
    expect(second.left, first.left);
  });

  testWidgets('펼친 Duo처럼 넓으면 두 단으로 나눈다', (tester) async {
    await pumpBody(tester, const Size(951, 669));

    final first = tester.getRect(find.text('첫째'));
    final second = tester.getRect(find.text('둘째'));
    expect(second.top, first.top);
    expect(second.left, greaterThan(first.right));
  });

  for (final (name, size, columns) in [
    ('접은 Duo에서는 목록을 한 줄에 한 장씩', const Size(466, 678), 1),
    ('펼친 Duo에서는 목록을 한 줄에 두 장씩', const Size(951, 669), 2),
  ]) {
    testWidgets('$name 놓는다', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: AppScaffold(
            title: '제목',
            body: AppCardList(
              header: const Text('머리말'),
              itemCount: 3,
              itemBuilder: (_, index) => Text('카드 $index'),
            ),
          ),
        ),
      );

      final cards = [
        for (var i = 0; i < 3; i++) tester.getRect(find.text('카드 $i')),
      ];
      expect(cards[0].top, greaterThan(tester.getRect(find.text('머리말')).top));
      expect(
          cards.where((card) => card.top == cards[0].top), hasLength(columns));
      expect(cards[2].top, greaterThan(cards[0].top));
      expect(cards[2].left, cards[0].left);
    });
  }

  testWidgets('이전 화면이 있을 때만 뒤로 버튼을 보여 준다', (tester) async {
    await pumpBody(tester, const Size(402, 874));
    expect(find.byType(IconButton), findsNothing);

    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(
            builder: (_) => const AppScaffold(title: '다음', body: SizedBox()),
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();

    expect(find.text('다음'), findsNothing);
    expect(find.text('제목'), findsOneWidget);
  });

  testWidgets('탭바와 아이콘 버튼을 눌러도 물결이 퍼지지 않는다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SegaAppTheme.dark(),
        home: DefaultTabController(
          length: 2,
          child: AppScaffold(
            title: '제목',
            actions: [
              IconButton(onPressed: () {}, icon: const Icon(Icons.settings)),
            ],
            bottom: const TabBar(tabs: [Tab(text: '하나'), Tab(text: '둘')]),
            body: const SizedBox(),
          ),
        ),
      ),
    );

    for (final target in [find.text('둘'), find.byIcon(Icons.settings)]) {
      final gesture = await tester.startGesture(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 100));
      final ink = Material.of(tester.element(target)) as RenderObject;
      expect(ink, isNot(paints..circle()));
      await gesture.up();
      await tester.pumpAndSettle();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('정원 제목은 앱바에 한 번만 나온다', (tester) async {
    final directory = Directory.systemTemp.createTempSync('garden-title-');
    Hive.init(directory.path);
    addTearDown(() async {
      await Hive.close();
      directory.deleteSync(recursive: true);
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (call) async => call.method == 'getAll' ? <String, Object>{} : null,
    );

    await tester.runAsync(() async {
      await EasyLocalization.ensureInitialized();
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ko')],
          path: 'assets/translations',
          startLocale: const Locale('ko'),
          child: Builder(
            builder: (context) => MaterialApp(
              theme: SegaAppTheme.dark(),
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.appLocalizationDelegates,
              home: const GardenScreen(),
            ),
          ),
        ),
      );
      for (var i = 0; i < 40 && find.text('보유 젬').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });

    expect(find.text('보유 젬'), findsOneWidget);
    expect(find.textContaining('몰두의 정원'), findsOneWidget);
  });
}
