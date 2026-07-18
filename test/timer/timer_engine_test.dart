import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/timer_engine.dart';

void main() {
  group('RewardCalculator', () {
    test('집중 30분 + score 3 → EXP 60, Gems 6', () {
      final result = RewardCalculator.calculate(
        focusMinutes: 30,
        focusScore: 3,
        currentLevel: 1,
        currentExp: 0,
      );
      expect(result.earnedExp, 60);
      expect(result.earnedGems, 6);
      expect(result.newLevel, 1);
      expect(result.newExp, 60);
    });

    test('집중 30분 + score 5 → EXP 90, Gems 16', () {
      final result = RewardCalculator.calculate(
        focusMinutes: 30,
        focusScore: 5,
        currentLevel: 1,
        currentExp: 0,
      );
      expect(result.earnedExp, 90);
      expect(result.earnedGems, 16);
    });

    test('레벨업: EXP 100 → Level 2', () {
      final result = RewardCalculator.calculate(
        focusMinutes: 50,
        focusScore: 5,
        currentLevel: 1,
        currentExp: 50,
      );
      expect(result.newLevel, 2);
    });

    test('0분 집중 → 최소 EXP 5', () {
      final result = RewardCalculator.calculate(
        focusMinutes: 0,
        focusScore: 3,
        currentLevel: 1,
        currentExp: 0,
      );
      expect(result.earnedExp, 5);
    });

    test('daily goal bonus', () {
      final result = RewardCalculator.calculateDailyGoalBonus(
        currentLevel: 1,
        currentExp: 0,
      );
      expect(result.earnedExp, 50);
      expect(result.earnedGems, 20);
      expect(result.newLevel, 1);
      expect(result.newExp, 50);
    });
  });

  group('TimerEngine', () {
    test('getTotalStudyTime 짝수 인덱스 합산', () {
      final list = [
        const Duration(minutes: 10),
        const Duration(minutes: 5),
        const Duration(minutes: 20),
        const Duration(minutes: 3),
      ];
      expect(TimerEngine.getTotalStudyTime(list), const Duration(minutes: 30));
    });

    test('getTotalBreakTime 홀수 인덱스 합산', () {
      final list = [
        const Duration(minutes: 10),
        const Duration(minutes: 5),
        const Duration(minutes: 20),
        const Duration(minutes: 3),
      ];
      expect(TimerEngine.getTotalBreakTime(list), const Duration(minutes: 8));
    });

    test('stringToDuration ↔ durationToString roundtrip', () {
      const input = '01:23:45.678';
      final duration = TimerEngine.stringToDuration(input);
      expect(duration.inHours, 1);
      expect(duration.inMinutes % 60, 23);
      expect(duration.inSeconds % 60, 45);
      expect(duration.inMilliseconds % 1000, 678);
      expect(TimerEngine.durationToString(duration), input);
    });

    test('ceilToWholeSecond는 첫 틱에서 2초가 빠져 보이지 않게 올림한다', () {
      expect(
        TimerEngine.ceilToWholeSecond(
          const Duration(minutes: 24, seconds: 58, milliseconds: 999),
        ),
        const Duration(minutes: 24, seconds: 59),
      );
      expect(
        TimerEngine.ceilToWholeSecond(const Duration(milliseconds: 1)),
        const Duration(seconds: 1),
      );
      expect(
        TimerEngine.ceilToWholeSecond(Duration.zero),
        Duration.zero,
      );
    });

    test('getRandomDuration 범위 내 생성', () {
      const min = Duration(minutes: 2);
      const max = Duration(minutes: 5);
      for (var i = 0; i < 100; i++) {
        final d = TimerEngine.getRandomDuration(min, max);
        expect(d.inSeconds, greaterThanOrEqualTo(min.inSeconds));
        expect(d.inSeconds, lessThanOrEqualTo(max.inSeconds));
      }
    });
  });
}
