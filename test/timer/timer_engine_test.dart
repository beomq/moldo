import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/timer_engine.dart';

void main() {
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

    test('여섯 자리 소수 초를 그대로 읽고 짧은 옛 형식도 지원한다', () {
      expect(TimerEngine.stringToDuration('0:00:00.000001'),
          const Duration(microseconds: 1));
      for (final input in ['0:14:59.500000', '14:59.500', '899.500']) {
        expect(TimerEngine.stringToDuration(input),
            const Duration(minutes: 14, seconds: 59, milliseconds: 500));
      }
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
        TimerEngine.ceilToWholeSecond(const Duration(microseconds: 1)),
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
