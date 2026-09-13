import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/session_recovery.dart';

void main() {
  final savedAt = DateTime.utc(2026, 9, 3, 12);

  SessionRecoveryDecision decide({
    required String phase,
    DateTime? deadline,
    Duration priorFocus = Duration.zero,
    Duration phaseFocus = Duration.zero,
    Duration priorBreak = Duration.zero,
    Duration phaseBreak = Duration.zero,
    Duration remaining = Duration.zero,
    List<Duration>? timeline,
    Duration nextFocus = const Duration(minutes: 25),
    DateTime? at,
  }) =>
      decideSessionRecovery(
        phase: phase,
        phaseDeadline: deadline,
        elapsedFocusBeforePhase: priorFocus,
        phaseElapsedFocus: phaseFocus,
        elapsedBreakBeforePhase: priorBreak,
        phaseElapsedBreak: phaseBreak,
        phaseRemaining: remaining,
        timeline: timeline,
        nextFocusDuration: nextFocus,
        savedAt: savedAt,
        now: at ?? savedAt,
      );

  test('running focus accrues wall time only within the started interval', () {
    final pending = decide(
      phase: 'focusing',
      deadline: savedAt.add(const Duration(minutes: 15)),
      phaseFocus: const Duration(minutes: 5),
      remaining: const Duration(minutes: 15),
      timeline: const [Duration(minutes: 10), Duration(minutes: 3)],
      at: savedAt.add(const Duration(minutes: 4)),
    );
    expect(pending.action, RecoveryAction.offerChoice);
    expect(pending.phase, 'pausedFocus');
    expect(pending.creditedFocus, const Duration(minutes: 19));
    expect(pending.creditedBreak, const Duration(minutes: 3));
    expect(pending.phaseRemaining, const Duration(minutes: 11));

    final expired = decide(
      phase: 'focusing',
      deadline: savedAt.add(const Duration(minutes: 15)),
      phaseFocus: const Duration(minutes: 5),
      remaining: const Duration(minutes: 15),
      timeline: const [Duration(minutes: 10), Duration(minutes: 3)],
      at: savedAt.add(const Duration(hours: 2)),
    );
    expect(expired.phase, 'breakReady');
    expect(expired.timeline, const [
      Duration(minutes: 10),
      Duration(minutes: 3),
      Duration(minutes: 20),
    ]);
    expect(expired.creditedFocus, const Duration(minutes: 30));
    expect(expired.creditedBreak, const Duration(minutes: 3));
  });

  test('paused focus never accrues and sub-minute work remains saveable', () {
    final decision = decide(
      phase: 'pausedFocus',
      phaseFocus: const Duration(seconds: 37),
      remaining: const Duration(minutes: 20),
      at: savedAt.add(const Duration(days: 3)),
    );
    expect(decision.action, RecoveryAction.offerChoice);
    expect(decision.phaseElapsedFocus, const Duration(seconds: 37));
    expect(decision.creditedFocus, const Duration(seconds: 37));
    expect(decision.phaseRemaining, const Duration(minutes: 20));
  });

  test('breakReady and pausedBreak preserve their exact state without accrual',
      () {
    final ready = decide(
      phase: 'breakReady',
      remaining: const Duration(minutes: 7),
      timeline: const [Duration(minutes: 25)],
      at: savedAt.add(const Duration(days: 1)),
    );
    expect(ready.phase, 'breakReady');
    expect(ready.timeline, const [Duration(minutes: 25)]);
    expect(ready.phaseRemaining, const Duration(minutes: 7));

    final paused = decide(
      phase: 'pausedBreak',
      phaseBreak: const Duration(minutes: 2),
      remaining: const Duration(minutes: 3),
      timeline: const [Duration(minutes: 25)],
      at: savedAt.add(const Duration(days: 1)),
    );
    expect(paused.phase, 'pausedBreak');
    expect(paused.creditedBreak, const Duration(minutes: 2));
    expect(paused.phaseRemaining, const Duration(minutes: 3));
  });

  test('expired running break completes only that break and stages fresh focus',
      () {
    final decision = decide(
      phase: 'breaking',
      deadline: savedAt.add(const Duration(minutes: 3)),
      phaseBreak: const Duration(minutes: 2),
      remaining: const Duration(minutes: 3),
      timeline: const [Duration(minutes: 25)],
      nextFocus: const Duration(minutes: 25),
      at: savedAt.add(const Duration(hours: 4)),
    );
    expect(decision.phase, 'pausedFocus');
    expect(
        decision.timeline, const [Duration(minutes: 25), Duration(minutes: 5)]);
    expect(decision.phaseElapsedFocus, Duration.zero);
    expect(decision.phaseRemaining, const Duration(minutes: 25));
  });

  test('rewritten paused snapshot cannot accrue the same downtime twice', () {
    final first = decide(
      phase: 'focusing',
      deadline: savedAt.add(const Duration(minutes: 10)),
      phaseFocus: const Duration(minutes: 5),
      remaining: const Duration(minutes: 10),
      at: savedAt.add(const Duration(minutes: 4)),
    );
    final second = decideSessionRecovery(
      phase: first.phase,
      phaseDeadline: null,
      elapsedFocusBeforePhase: Duration.zero,
      phaseElapsedFocus: first.phaseElapsedFocus,
      phaseRemaining: first.phaseRemaining,
      timeline: first.timeline,
      nextFocusDuration: const Duration(minutes: 25),
      savedAt: savedAt.add(const Duration(minutes: 4)),
      now: savedAt.add(const Duration(days: 1)),
    );
    expect(first.creditedFocus, const Duration(minutes: 9));
    expect(second.creditedFocus, first.creditedFocus);
    expect(second.phaseRemaining, first.phaseRemaining);
  });

  test('legacy aggregates migrate while invalid phases are rejected', () {
    final legacy = decide(
      phase: 'pausedBreak',
      priorFocus: const Duration(minutes: 20),
      priorBreak: const Duration(minutes: 4),
      phaseBreak: const Duration(minutes: 1),
      remaining: const Duration(minutes: 2),
    );
    expect(
        legacy.timeline, const [Duration(minutes: 20), Duration(minutes: 4)]);
    expect(legacy.creditedBreak, const Duration(minutes: 5));
    expect(decide(phase: 'idle').action, RecoveryAction.discardInvalid);
  });
}
