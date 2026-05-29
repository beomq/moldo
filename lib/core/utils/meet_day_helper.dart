/// 오늘이 모임 약속 요일인지 판정한다.
/// [meetDays]: 1=월 .. 7=일. 빈 리스트는 상시(매일)로 간주한다.
bool isMeetDayToday(List<int> meetDays, DateTime now) {
  if (meetDays.isEmpty) return true;
  return meetDays.contains(now.weekday);
}
