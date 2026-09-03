library;

enum RecoveryAction {
  none,
  recordAndClose,
  discardAndClose,
}

class SessionRecoveryDecision {
  const SessionRecoveryDecision({
    required this.action,
    this.creditedFocus = Duration.zero,
  });

  final RecoveryAction action;
  final Duration creditedFocus;
}

SessionRecoveryDecision decideSessionRecovery({
  required String? phase,
  required DateTime? phaseDeadline,
  required Duration elapsedFocusBeforePhase,
  required Duration phaseElapsedFocus,
  required Duration phaseRemaining,
  required DateTime savedAt,
  required DateTime now,
}) {
  if (phase == null) {
    return const SessionRecoveryDecision(action: RecoveryAction.none);
  }

  final wasFocusing = phase == 'focusing' || phase == 'pausedFocus';
  if (!wasFocusing ||
      elapsedFocusBeforePhase.isNegative ||
      phaseElapsedFocus.isNegative ||
      phaseRemaining.isNegative) {
    return const SessionRecoveryDecision(
      action: RecoveryAction.discardAndClose,
    );
  }

  final Duration credited;
  if (!now.isBefore(savedAt) &&
      phase == 'focusing' &&
      phaseDeadline != null &&
      !now.isBefore(phaseDeadline)) {
    credited = elapsedFocusBeforePhase + phaseElapsedFocus + phaseRemaining;
  } else {
    credited = elapsedFocusBeforePhase + phaseElapsedFocus;
  }

  if (credited < const Duration(minutes: 1)) {
    return const SessionRecoveryDecision(
      action: RecoveryAction.discardAndClose,
    );
  }
  return SessionRecoveryDecision(
    action: RecoveryAction.recordAndClose,
    creditedFocus: credited,
  );
}
