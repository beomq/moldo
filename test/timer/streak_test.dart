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

  test('늦게 정산한 예전 세션은 이미 이어진 기록을 되돌리지 않는다', () {
    expect(extendStreak(nine, day: '2026-12-19'), nine);
  });
}
