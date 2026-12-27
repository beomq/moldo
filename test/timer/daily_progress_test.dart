import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/daily_progress.dart';

void main() {
  DayFocus focus(int minutes, {bool hasGoal = true}) =>
      (focused: Duration(minutes: minutes), hasGoal: hasGoal);

  test('목표가 다른 집중을 어느 순서로 해도 그날의 목표로 센다', () {
    final records = [focus(50), focus(10)];
    for (final ordered in [records, records.reversed]) {
      final progress = DailyProgress.of(ordered, goalSeconds: 3600)!;
      expect(progress.percent, 100);
      expect(progress.goalFocused, const Duration(minutes: 60));
    }
  });

  test('자유 집중은 진행률에 넣지 않고 따로 센다', () {
    final progress = DailyProgress.of(
      [focus(50), focus(40, hasGoal: false)],
      goalSeconds: 3600,
    )!;

    expect(progress.percent, closeTo(83.3, 0.1));
    expect(progress.goalFocused, const Duration(minutes: 50));
    expect(progress.freeFocused, const Duration(minutes: 40));
  });

  test('자유 집중만 한 날은 0%이고, 목표를 넘기면 100%에서 자르지 않는다', () {
    final free =
        DailyProgress.of([focus(40, hasGoal: false)], goalSeconds: 3600)!;
    expect(free.percent, 0);
    expect(free.hasGoalFocus, isFalse);
    expect(DailyProgress.of([focus(90)], goalSeconds: 3600)!.percent, 150);
  });

  test('저장된 목표가 없는 날은 세지 않는다', () {
    expect(DailyProgress.of([focus(60)], goalSeconds: null), isNull);
  });
}
