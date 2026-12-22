import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/timer/timer_snapshot.dart';

void main() {
  final savedAt = DateTime.utc(2026, 12, 22, 12);
  Duration min(int minutes) => Duration(minutes: minutes);

  TimerSnapshot timer(
    TimerPhase phase, {
    Duration? endsIn,
    List<Duration> timeline = const [],
    Duration focusElapsed = Duration.zero,
    Duration focusRemaining = Duration.zero,
  }) =>
      TimerSnapshot(
        phase: phase,
        savedAt: savedAt,
        deadline: endsIn == null ? null : savedAt.add(endsIn),
        timeline: timeline,
        focusInterval: min(25),
        focusElapsed: focusElapsed,
        focusRemaining: focusRemaining,
        breakMin: min(5),
        breakMax: min(9),
        plannedBreak: min(5),
        breakTotal: min(5),
        breakElapsed: Duration.zero,
        breakRemaining: min(5),
      );

  SessionRecoveryDecision after(TimerSnapshot timer, Duration away) =>
      decideSessionRecovery(timer, now: savedAt.add(away));

  final justStarted = timer(
    TimerPhase.focusing,
    endsIn: min(25),
    focusRemaining: min(25),
  );

  test('시작 직후 종료돼도 돌아온 시각까지의 집중을 인정하고 이어간다', () {
    final decision = after(justStarted, min(24));
    expect(decision.action, RecoveryAction.resume);
    expect(decision.creditedFocus, min(24));
  });

  test('집중이 끝난 뒤 돌아오면 인터벌 전체만 인정한다', () {
    final decision = after(justStarted, min(40));
    expect(decision.action, RecoveryAction.resume);
    expect(decision.creditedFocus, min(25));
  });

  test('휴식 중에 종료돼도 앞선 집중을 버리지 않는다', () {
    final timeline = [min(25), min(5), min(25), min(5), min(25)];
    for (final snapshot in [
      timer(TimerPhase.breaking, endsIn: min(5), timeline: timeline),
      timer(TimerPhase.pausedBreak, timeline: timeline),
      timer(TimerPhase.breakReady, timeline: timeline),
    ]) {
      expect(after(snapshot, min(3)).action, RecoveryAction.resume);
      final late = after(snapshot, const Duration(hours: 8));
      expect(late.action, RecoveryAction.recordAndClose);
      expect(late.creditedFocus, min(75));
    }
  });

  test('사용자를 기다린 지 한 시간이 넘으면 정산한다', () {
    // 25분 집중과 5분 휴식이 끝난 뒤부터 기다린 시간을 센다.
    expect(after(justStarted, min(90)).action, RecoveryAction.resume);
    final late = after(justStarted, min(91));
    expect(late.action, RecoveryAction.recordAndClose);
    expect(late.creditedFocus, min(25));
  });

  test('일시정지한 집중은 시간이 지나도 늘지 않는다', () {
    final paused = timer(
      TimerPhase.pausedFocus,
      timeline: [min(2), min(1)],
      focusElapsed: min(3),
      focusRemaining: min(20),
    );
    expect(after(paused, min(30)).creditedFocus, min(5));
    expect(after(paused, min(30)).action, RecoveryAction.resume);
    expect(after(paused, min(61)).action, RecoveryAction.recordAndClose);
  });

  test('오래 비워 둔 세션은 60초부터 기록한다', () {
    RecoveryAction decide(int seconds) => after(
          timer(TimerPhase.pausedFocus,
              focusElapsed: Duration(seconds: seconds)),
          const Duration(hours: 2),
        ).action;
    expect(decide(59), RecoveryAction.discardAndClose);
    expect(decide(60), RecoveryAction.recordAndClose);
  });

  test('시계가 뒤로 이동하면 저장된 경과만 인정한다', () {
    final running = timer(
      TimerPhase.focusing,
      endsIn: min(19),
      timeline: [min(4), min(1)],
      focusElapsed: min(2),
      focusRemaining: min(19),
    );
    final decision = after(running, const Duration(hours: -1));
    expect(decision.action, RecoveryAction.resume);
    expect(decision.creditedFocus, min(6));
  });
}
