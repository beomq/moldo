import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/ui/settings/game/breathe_sync_game.dart';
import 'package:moldo/ui/settings/game/card_match_game.dart';
import 'package:moldo/ui/settings/game/distraction_slasher_game.dart';
import 'package:moldo/ui/settings/game/stroop_matcher_game.dart';

import '../../support/localized_widget.dart';

const _foldedDuo = Size(466, 678);
const _unfoldedDuo = Size(951, 669);
const _sizes = [Size(360, 640), Size(402, 874), _foldedDuo, _unfoldedDuo];

void _resize(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = size.width < 400
        ? const FakeViewPadding(top: 24)
        : const FakeViewPadding(top: 82, bottom: 21);
}

Future<void> _pump(WidgetTester tester, Size size, Widget game) async {
  _resize(tester, size);
  addTearDown(tester.view.reset);
  await tester.pumpKorean(MaterialApp(theme: SegaAppTheme.dark(), home: game));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

T _game<T extends Game>(WidgetTester tester) =>
    tester.widget<GameWidget<T>>(find.byType(GameWidget<T>)).game!;

void main() {
  // 글자 폭을 실제와 같게 잰다.
  setUpAll(() async {
    final font = FontLoader('NeoDunggeunmoPro')
      ..addFont(rootBundle.load('assets/fonts/NeoDunggeunmoPro-Regular.ttf'));
    await font.load();
  });

  for (final size in _sizes) {
    final name = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('짝맞추기 카드 16장이 한 화면에 모두 보인다 ($name)', (tester) async {
      await _pump(
        tester,
        size,
        CardMatchScreen(groupId: 'g', myUid: 'me', onGameComplete: (_) {}),
      );

      final cards = find.descendant(
        of: find.byType(GridView),
        matching: find.byType(GestureDetector),
      );
      expect(cards, findsNWidgets(16));
      final board = tester.getRect(find.byType(GridView));
      for (var i = 0; i < 16; i++) {
        final card = tester.getRect(cards.at(i));
        expect(card.bottom, lessThanOrEqualTo(board.bottom + 0.01));
        expect(card.shortestSide, greaterThan(40));
      }
      expect(
        board.bottom,
        lessThan(tester.getRect(find.textContaining('카드를 찾아')).top),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('잡념 브레이커 안내 문구가 화면을 넘지 않는다 ($name)', (tester) async {
      await _pump(
        tester,
        size,
        DistractionSlasherScreen(
          groupId: 'g',
          myUid: 'me',
          onGameComplete: (_) {},
        ),
      );

      expect(
        tester.getRect(find.textContaining('통과시키기')).right,
        lessThan(size.width),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('호흡 플로우의 글자가 서로 겹치지 않는다 ($name)', (tester) async {
      await _pump(
        tester,
        size,
        BreatheSyncScreen(groupId: 'g', myUid: 'me', onGameComplete: (_) {}),
      );

      final guide = tester.getRect(find.textContaining('바깥 점선에 딱'));
      final score = tester.getRect(find.textContaining('호흡 점수'));
      final count = tester.getRect(find.textContaining('남은 횟수'));
      final hint = tester.getRect(find.textContaining('점선에 닿았을 때'));
      final sphere = _game<BreatheSyncGame>(tester).guide;
      final board = tester.getRect(find.byType(GameWidget<BreatheSyncGame>));

      expect(score.top, greaterThan(guide.bottom));
      expect(count.left, greaterThan(score.right));
      expect(
        hint.top,
        greaterThan(board.top + sphere.position.y + sphere.radius),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('게임 중에 Duo를 접어도 점수와 단어가 화면 안에 남는다', (tester) async {
    await _pump(
      tester,
      _unfoldedDuo,
      DistractionSlasherScreen(
        groupId: 'g',
        myUid: 'me',
        onGameComplete: (_) {},
      ),
    );
    final game = _game<DistractionSlasherGame>(tester);
    final word = FallWordComponent(
      text: '유튜브',
      isDistraction: true,
      speed: 0,
      position: Vector2(800, 140),
      onMiss: () {},
      onHit: () {},
    );
    game.add(word);
    await tester.pump(const Duration(milliseconds: 50));

    _resize(tester, _foldedDuo);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(_game<DistractionSlasherGame>(tester), same(game));
    expect(game.lifeText.x, _foldedDuo.width - 20);
    expect(word.x + word.width, lessThanOrEqualTo(_foldedDuo.width));
  });

  testWidgets('게임 중에 Duo를 접으면 스트루프 단어와 시간 막대도 폭을 맞춘다', (tester) async {
    await _pump(
      tester,
      _unfoldedDuo,
      StroopMatcherScreen(groupId: 'g', myUid: 'me', onGameComplete: (_) {}),
    );
    final game = _game<StroopMatcherGame>(tester);

    _resize(tester, _foldedDuo);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(game.wordComponent.x, _foldedDuo.width / 2);
    expect(game.timerBar.width, _foldedDuo.width - 80);
  });
}
