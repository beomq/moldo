import 'package:moldo/core/status.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/timer_engine.dart';
import 'package:moldo/timer/timer_snapshot.dart';

enum RecoveryAction {
  /// 타이머를 이어간다.
  resume,

  /// 오래 비워 둔 세션이다. 그때까지의 집중을 기록하고 끝낸다.
  recordAndClose,

  /// 기록할 만한 집중이 없다.
  discardAndClose,
}

typedef SessionRecoveryDecision = ({
  RecoveryAction action,
  Duration creditedFocus,
});

/// 사용자를 기다리기 시작한 뒤 이 시간이 지나면 이어가지 않고 정산한다.
const recoveryWindow = Duration(hours: 1);

/// 앱이 종료되기 전에 저장한 타이머를 어떻게 처리할지 정한다.
SessionRecoveryDecision decideSessionRecovery(
  TimerSnapshot timer, {
  required DateTime now,
}) {
  // 기기 시계를 뒤로 돌렸다면 지난 시간을 알 수 없으므로 저장된 값만 믿는다.
  final clockMovedBack = now.isBefore(timer.savedAt);
  final credited = _creditedFocus(timer, clockMovedBack ? timer.savedAt : now);

  final waitingSince = switch (timer.phase) {
    TimerPhase.focusing => timer.deadline?.add(timer.plannedBreak),
    TimerPhase.breaking => timer.deadline,
    TimerPhase.breakReady => timer.savedAt.add(timer.plannedBreak),
    TimerPhase.pausedFocus || TimerPhase.pausedBreak => timer.savedAt,
    TimerPhase.idle || TimerPhase.completed => null,
  };
  final canResume = !timer.isSettling &&
      waitingSince != null &&
      (clockMovedBack || now.difference(waitingSince) <= recoveryWindow);

  return (
    action: canResume
        ? RecoveryAction.resume
        : isRecordableSession(credited)
            ? RecoveryAction.recordAndClose
            : RecoveryAction.discardAndClose,
    creditedFocus: credited,
  );
}

Duration _creditedFocus(TimerSnapshot timer, DateTime now) {
  final closed = TimerEngine.getTotalStudyTime(timer.timeline);
  final deadline = timer.deadline;
  if (timer.phase != TimerPhase.focusing || deadline == null) {
    return closed + timer.focusElapsed;
  }
  final left = deadline.difference(now);
  final ran = left <= Duration.zero
      ? timer.focusRemaining
      : left >= timer.focusRemaining
          ? Duration.zero
          : timer.focusRemaining - left;
  return closed + timer.focusElapsed + ran;
}
