import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/streak.dart';

void main() {
  const nine = (count: 9, lastDay: '2026-12-20');

  test('하루를 거르기 전까지 연속 일수를 보여 준다', () {
    expect(visibleStreak(nine, today: '2026-12-20'), 9);
    expect(visibleStreak(nine, today: '2026-12-21'), 9);
    expect(visibleStreak(nine, today: '2026-12-22'), 0);
    expect(visibleStreak((count: 0, lastDay: null), today: '2026-12-22'), 0);
  });

  test('다음 날이면 늘고, 거르면 1부터, 같은 날이면 그대로다', () {
    expect(extendStreak(nine, day: '2026-12-21'),
        (count: 10, lastDay: '2026-12-21'));
    expect(extendStreak(nine, day: '2026-12-22'),
        (count: 1, lastDay: '2026-12-22'));
    expect(extendStreak(nine, day: '2026-12-20'), nine);
    expect(extendStreak((count: 0, lastDay: null), day: '2026-12-22'),
        (count: 1, lastDay: '2026-12-22'));
  });

  test('두 기록이 겹치거나 이어지면 한 구간으로 합친다', () {
    const expected = (count: 11, lastDay: '2026-12-21');
    const nextDay = (count: 1, lastDay: '2026-12-21');
    expect(mergeStreak(nine, nextDay), (count: 10, lastDay: '2026-12-21'));
    expect(mergeStreak(nextDay, nine), (count: 10, lastDay: '2026-12-21'));
    expect(mergeStreak(nine, (count: 3, lastDay: '2026-12-21')), (
      count: 10,
      lastDay: '2026-12-21',
    ));
    expect(mergeStreak((count: 10, lastDay: '2026-12-20'), nextDay), expected);
    expect(mergeStreak(nine, nine), nine);
    expect(mergeStreak(nine, (count: 2, lastDay: '2026-12-18')), nine);
  });

  test('하루 넘게 떨어진 기록은 나중 것만 남고, 빈 기록은 상대를 남긴다', () {
    const later = (count: 2, lastDay: '2026-12-25');
    expect(mergeStreak(nine, later), later);
    expect(mergeStreak(later, nine), later);
    expect(mergeStreak(nine, (count: 0, lastDay: null)), nine);
    expect(mergeStreak((count: 0, lastDay: null), nine), nine);
  });

  test('늦게 정산한 예전 세션은 이미 이어진 기록을 되돌리지 않는다', () {
    expect(extendStreak(nine, day: '2026-12-19'), nine);
  });
}
