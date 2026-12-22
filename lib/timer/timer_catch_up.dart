import 'package:moldo/core/status.dart';

/// 지난 시간을 반영한 타이머 상태. [deadline]은 진행 중일 때만 있다.
typedef TimerProgress = ({TimerPhase phase, DateTime? deadline});

/// 화면이 꺼졌거나 앱이 종료된 동안 지난 시간을 [now]까지 반영한다.
///
/// 집중이 끝나면 정해 둔 휴식이 곧바로 이어진 것으로 본다. 휴식까지 끝났다면
/// 자리를 비웠을 수 있으므로 다음 집중은 사용자가 시작하게 멈춰 둔다.
TimerProgress catchUpTimer({
  required bool isFocusing,
  required DateTime deadline,
  required Duration plannedBreak,
  required bool reachesGoal,
  required DateTime now,
}) {
  if (now.isBefore(deadline)) {
    return (
      phase: isFocusing ? TimerPhase.focusing : TimerPhase.breaking,
      deadline: deadline,
    );
  }
  if (isFocusing) {
    if (reachesGoal) return (phase: TimerPhase.completed, deadline: null);
    final breakDeadline = deadline.add(plannedBreak);
    if (now.isBefore(breakDeadline)) {
      return (phase: TimerPhase.breaking, deadline: breakDeadline);
    }
  }
  return (phase: TimerPhase.pausedFocus, deadline: null);
}
