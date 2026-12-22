/// 연속 기록 규칙. 날짜는 모두 yyyy-MM-dd 형식이다.
library;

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

int _daysBetween(String from, String to) => DateTime.parse('${to}T00:00:00Z')
    .difference(DateTime.parse('${from}T00:00:00Z'))
    .inDays;
