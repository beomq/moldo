import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/session_recovery.dart';

void main() {
  final savedAt = DateTime.utc(2026, 9, 3, 12);

  test('집중 중 종료 시 저장 시점까지의 집중을 인정한다', () {
    final decision = decideSessionRecovery(
      phase: 'focusing',
      phaseDeadline: savedAt.add(const Duration(minutes: 20)),
      elapsedFocusBeforePhase: const Duration(minutes: 10),
      phaseElapsedFocus: const Duration(minutes: 5),
      phaseRemaining: const Duration(minutes: 15),
      savedAt: savedAt,
      now: savedAt.add(const Duration(minutes: 1)),
    );

    expect(decision.action, RecoveryAction.recordAndClose);
    expect(decision.creditedFocus, const Duration(minutes: 15));
  });

  test('집중 종료 시각이 지나면 현재 인터벌 전체를 인정한다', () {
    final decision = decideSessionRecovery(
      phase: 'focusing',
      phaseDeadline: savedAt.add(const Duration(minutes: 15)),
      elapsedFocusBeforePhase: const Duration(minutes: 10),
      phaseElapsedFocus: const Duration(minutes: 5),
      phaseRemaining: const Duration(minutes: 15),
      savedAt: savedAt,
      now: savedAt.add(const Duration(minutes: 15)),
    );

    expect(decision.action, RecoveryAction.recordAndClose);
    expect(decision.creditedFocus, const Duration(minutes: 30));
  });

  test('일시정지 집중은 시간이 지나도 저장된 집중만 인정한다', () {
    final decision = decideSessionRecovery(
      phase: 'pausedFocus',
      phaseDeadline: savedAt.subtract(const Duration(hours: 1)),
      elapsedFocusBeforePhase: const Duration(minutes: 2),
      phaseElapsedFocus: const Duration(minutes: 3),
      phaseRemaining: const Duration(minutes: 20),
      savedAt: savedAt,
      now: savedAt.add(const Duration(hours: 2)),
    );

    expect(decision.creditedFocus, const Duration(minutes: 5));
  });

  test('휴식·대기 상태는 기록 없이 종료한다', () {
    for (final phase in ['breaking', 'pausedBreak', 'breakReady', 'idle']) {
      final decision = decideSessionRecovery(
        phase: phase,
        phaseDeadline: null,
        elapsedFocusBeforePhase: const Duration(minutes: 30),
        phaseElapsedFocus: Duration.zero,
        phaseRemaining: Duration.zero,
        savedAt: savedAt,
        now: savedAt,
      );
      expect(decision.action, RecoveryAction.discardAndClose);
    }
  });

  test('복구 집중은 59초를 버리고 60초부터 기록한다', () {
    SessionRecoveryDecision decide(Duration focused) => decideSessionRecovery(
          phase: 'pausedFocus',
          phaseDeadline: null,
          elapsedFocusBeforePhase: focused,
          phaseElapsedFocus: Duration.zero,
          phaseRemaining: Duration.zero,
          savedAt: savedAt,
          now: savedAt,
        );

    expect(decide(const Duration(seconds: 59)).action,
        RecoveryAction.discardAndClose);
    expect(decide(const Duration(seconds: 60)).action,
        RecoveryAction.recordAndClose);
  });

  test('시계가 뒤로 이동하면 저장된 경과만 사용한다', () {
    final decision = decideSessionRecovery(
      phase: 'focusing',
      phaseDeadline: savedAt.subtract(const Duration(minutes: 1)),
      elapsedFocusBeforePhase: const Duration(minutes: 4),
      phaseElapsedFocus: const Duration(minutes: 2),
      phaseRemaining: const Duration(minutes: 19),
      savedAt: savedAt,
      now: savedAt.subtract(const Duration(hours: 1)),
    );

    expect(decision.creditedFocus, const Duration(minutes: 6));
  });
}
