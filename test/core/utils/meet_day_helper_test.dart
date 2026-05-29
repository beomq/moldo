import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';

void main() {
  // 2026-05-30 은 토요일(weekday=6), 2026-06-01 은 월요일(weekday=1)
  test('meetDays 비어있으면 항상 true (상시)', () {
    expect(isMeetDayToday([], DateTime(2026, 5, 30)), isTrue);
  });

  test('오늘 요일이 meetDays에 포함되면 true', () {
    expect(isMeetDayToday([1, 3, 5], DateTime(2026, 6, 1)), isTrue); // 월
  });

  test('오늘 요일이 meetDays에 없으면 false', () {
    expect(isMeetDayToday([1, 3, 5], DateTime(2026, 5, 30)), isFalse); // 토
  });
}
