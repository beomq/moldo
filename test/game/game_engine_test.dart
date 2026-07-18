import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/game/game_engine.dart';

void main() {
  group('DistractionSlasherEngine', () {
    test('hit distraction adds 10 points', () {
      final engine = DistractionSlasherEngine();
      engine.onHit(true);
      expect(engine.score, 10);
      expect(engine.lives, 3);
    });

    test('hit focus loses life', () {
      final engine = DistractionSlasherEngine();
      engine.onHit(false);
      expect(engine.lives, 2);
    });

    test('miss distraction loses life', () {
      final engine = DistractionSlasherEngine();
      engine.onMiss(true);
      expect(engine.lives, 2);
    });

    test('miss focus adds 5 points', () {
      final engine = DistractionSlasherEngine();
      engine.onMiss(false);
      expect(engine.score, 5);
      expect(engine.lives, 3);
    });

    test('game over when lives reach 0', () {
      final engine = DistractionSlasherEngine();
      engine.onHit(false); // life 2
      engine.onHit(false); // life 1
      engine.onHit(false); // life 0
      expect(engine.isGameOver, true);
      expect(engine.getLifeText(), '🖤 🖤 🖤');
    });

    test('spawn interval decreases with score', () {
      final engine = DistractionSlasherEngine();
      expect(engine.spawnInterval, closeTo(1.8, 0.01));
      engine.score = 150;
      expect(engine.spawnInterval, closeTo(1.6, 0.01));
      engine.score = 1000;
      expect(engine.spawnInterval, 0.8);
    });
  });

  group('StroopMatcherEngine', () {
    test('correct answer increases score', () {
      final engine = StroopMatcherEngine(random: Random(42));
      engine.nextRound();
      final isSame = engine.isSame;
      final correct = engine.checkAnswer(isSame);
      expect(correct, true);
      expect(engine.score, 10);
    });

    test('wrong answer decreases lives', () {
      final engine = StroopMatcherEngine(random: Random(42));
      engine.nextRound();
      final isSame = engine.isSame;
      final correct = engine.checkAnswer(!isSame);
      expect(correct, false);
      expect(engine.lives, 2);
    });

    test('time limit decreases with score', () {
      final engine = StroopMatcherEngine();
      expect(engine.timeLimit, closeTo(3.0, 0.01));
      engine.score = 30;
      expect(engine.timeLimit, closeTo(2.5, 0.01));
      engine.score = 1000;
      expect(engine.timeLimit, 1.0);
    });

    test('game over after 3 wrong answers', () {
      final engine = StroopMatcherEngine(random: Random(42));
      engine.nextRound();
      engine.checkAnswer(!engine.isSame);
      engine.nextRound();
      engine.checkAnswer(!engine.isSame);
      engine.nextRound();
      engine.checkAnswer(!engine.isSame);
      expect(engine.isGameOver, true);
    });
  });

  group('BreatheSyncEngine', () {
    test('radius ratio at timer=0 is near 0', () {
      final engine = BreatheSyncEngine();
      final ratio = engine.calculateRadiusRatio(0);
      expect(ratio, closeTo(0.0, 0.01));
    });

    test('radius ratio at timer=breathCycle/2 is near 1', () {
      final engine = BreatheSyncEngine();
      final ratio = engine.calculateRadiusRatio(2.0);
      expect(ratio, closeTo(1.0, 0.01));
    });

    test('perfect tap gives 100 points', () {
      final engine = BreatheSyncEngine();
      final result = engine.onTap(1.0);
      expect(result.points, 100);
      expect(result.feedback, '✨ PERFECT ✨');
    });

    test('miss tap gives 20 points', () {
      final engine = BreatheSyncEngine();
      final result = engine.onTap(0.0);
      expect(result.points, 20);
      expect(result.feedback, 'MISS 💨');
    });

    test('game completes after 10 taps', () {
      final engine = BreatheSyncEngine();
      for (int i = 0; i < 9; i++) {
        engine.onTap(1.0);
        expect(engine.isGameOver, false);
      }
      final result = engine.onTap(1.0);
      expect(result.isGameComplete, true);
      expect(engine.isGameOver, true);
      expect(engine.score, 1000);
    });
  });

  group('CardMatchEngine', () {
    test('starts with 16 cards', () {
      final engine = CardMatchEngine(random: Random(123));
      engine.startNewGame();
      expect(engine.cards.length, 16);
    });

    test('select two matching cards succeeds', () {
      final engine = CardMatchEngine(random: Random(123));
      engine.startNewGame();
      // Find two cards with same symbol
      int first = -1, second = -1;
      for (int i = 0; i < engine.cards.length; i++) {
        for (int j = i + 1; j < engine.cards.length; j++) {
          if (engine.cards[i].symbol == engine.cards[j].symbol) {
            first = i;
            second = j;
            break;
          }
        }
        if (first != -1) break;
      }
      expect(engine.canSelect(first), true);
      engine.selectCard(first);
      expect(engine.canSelect(second), true);
      engine.selectCard(second);
      final result = engine.checkMatch();
      expect(result.isMatched, true);
      expect(engine.score, 100);
      expect(engine.cards[first].isMatched, true);
    });

    test('select two non-matching cards fails and reduces lives', () {
      final engine = CardMatchEngine(random: Random(123));
      engine.startNewGame();
      // Find two cards with different symbols
      int first = 0;
      int second = 1;
      if (engine.cards[first].symbol == engine.cards[second].symbol) {
        second = 2;
      }
      engine.selectCard(first);
      engine.selectCard(second);
      final result = engine.checkMatch();
      expect(result.isMatched, false);
      expect(engine.lives, 2);
      expect(engine.cards[first].isFlipped, false);
    });

    test('game clear bonus is calculated correctly', () {
      final engine = CardMatchEngine();
      engine.startNewGame();
      engine.timeRemaining = 10;
      engine.lives = 2;
      expect(engine.calculateClearBonus(), 10 * 5 + 2 * 150);
    });

    test('time out ends game', () {
      final engine = CardMatchEngine();
      engine.startNewGame();
      engine.timeRemaining = 1;
      engine.tick();
      expect(engine.isGameOver, false);
      engine.tick();
      expect(engine.isGameOver, true);
    });

    test('cannot select card when busy', () {
      final engine = CardMatchEngine(random: Random(123));
      engine.startNewGame();
      int first = 0;
      int second = 1;
      if (engine.cards[first].symbol == engine.cards[second].symbol) {
        second = 2;
      }
      engine.selectCard(first);
      engine.selectCard(second);
      expect(engine.isBusy, true);
      expect(engine.canSelect(3), false);
    });
  });
}
