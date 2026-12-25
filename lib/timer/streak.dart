/// 연속 기록 규칙. 날짜는 모두 yyyy-MM-dd 형식이다.
library;

import 'dart:math';

typedef Streak = ({int count, String? lastDay});

/// 오늘 화면에 보여 줄 연속 일수. 하루를 통째로 거르면 0이다.
///
/// 읽기만 하고 저장된 값을 지우지 않는다. 어제 시작한 세션이 자정을 넘겨
/// 끝나면 어제 기록으로 이어질 수 있기 때문이다.
int visibleStreak(Streak streak, {required String today}) {
  final lastDay = streak.lastDay;
  if (lastDay == null) return streak.count;
  return _daysBetween(lastDay, today) > 1 ? 0 : streak.count;
}

/// [day]의 집중을 반영한 연속 기록.
Streak extendStreak(Streak streak, {required String day}) {
  final lastDay = streak.lastDay;
  if (lastDay == null) return (count: 1, lastDay: day);
  final gap = _daysBetween(lastDay, day);
  // 같은 날이거나 이미 반영한 날보다 이전이면 그대로 둔다.
  if (gap <= 0) return streak;
  return (count: gap == 1 ? streak.count + 1 : 1, lastDay: day);
}

/// 같은 사람의 두 연속 기록을 합친다. 날짜가 겹치거나 이어지면 한 구간으로 세고,
/// 하루 넘게 떨어져 있으면 나중 기록만 남긴다.
Streak mergeStreak(Streak a, Streak b) {
  final aDay = a.lastDay;
  final bDay = b.lastDay;
  if (bDay == null) return a;
  if (aDay == null) return b;
  final bIsLater = _daysBetween(aDay, bDay) >= 0;
  final later = bIsLater ? b : a;
  final earlier = bIsLater ? a : b;
  final gap = _daysBetween(earlier.lastDay!, later.lastDay!);
  if (gap > later.count) return later;
  return (count: max(later.count, gap + earlier.count), lastDay: later.lastDay);
}

int _daysBetween(String from, String to) => DateTime.parse('${to}T00:00:00Z')
    .difference(DateTime.parse('${from}T00:00:00Z'))
    .inDays;
