library;

import 'dart:math';

/// Recovery never settles by itself. A valid snapshot is staged in a paused
/// state until the user explicitly continues or finishes it.
enum RecoveryAction { none, offerChoice, discardInvalid }

class SessionRecoveryDecision {
  const SessionRecoveryDecision({
    required this.action,
    this.phase = 'idle',
    this.timeline = const [],
    this.phaseElapsedFocus = Duration.zero,
    this.phaseElapsedBreak = Duration.zero,
    this.phaseRemaining = Duration.zero,
  });

  final RecoveryAction action;
  final String phase;
  final List<Duration> timeline;
  final Duration phaseElapsedFocus;
  final Duration phaseElapsedBreak;
  final Duration phaseRemaining;

  Duration get creditedFocus {
    var total = phaseElapsedFocus;
    for (var index = 0; index < timeline.length; index += 2) {
      total += timeline[index];
    }
    return total;
  }

  Duration get creditedBreak {
    var total = phaseElapsedBreak;
    for (var index = 1; index < timeline.length; index += 2) {
      total += timeline[index];
    }
    return total;
  }
}

SessionRecoveryDecision decideSessionRecovery({
  required String? phase,
  required DateTime? phaseDeadline,
  required Duration elapsedFocusBeforePhase,
  required Duration phaseElapsedFocus,
  Duration elapsedBreakBeforePhase = Duration.zero,
  Duration phaseElapsedBreak = Duration.zero,
  required Duration phaseRemaining,
  List<Duration>? timeline,
  Duration nextFocusDuration = Duration.zero,
  required DateTime savedAt,
  required DateTime now,
}) {
  if (phase == null) {
    return const SessionRecoveryDecision(action: RecoveryAction.none);
  }
  final completed = timeline == null
      ? _legacyTimeline(elapsedFocusBeforePhase, elapsedBreakBeforePhase)
      : List<Duration>.from(timeline);
  if (phaseElapsedFocus.isNegative ||
      phaseElapsedBreak.isNegative ||
      phaseRemaining.isNegative ||
      nextFocusDuration.isNegative ||
      completed.any((duration) => duration.isNegative)) {
    return const SessionRecoveryDecision(
      action: RecoveryAction.discardInvalid,
    );
  }

  Duration unattendedElapsed() {
    if (now.isBefore(savedAt)) return Duration.zero;
    final wallElapsed = now.difference(savedAt);
    final deadlineRemaining = phaseDeadline == null
        ? phaseRemaining
        : max(0, phaseDeadline.difference(savedAt).inMicroseconds) == 0
            ? Duration.zero
            : Duration(
                microseconds: min(
                  phaseRemaining.inMicroseconds,
                  phaseDeadline.difference(savedAt).inMicroseconds,
                ),
              );
    final cap =
        deadlineRemaining.isNegative ? Duration.zero : deadlineRemaining;
    return Duration(
      microseconds: min(wallElapsed.inMicroseconds, cap.inMicroseconds),
    );
  }

  switch (phase) {
    case 'focusing':
      final extra = unattendedElapsed();
      final focused = phaseElapsedFocus + extra;
      final remaining = phaseRemaining - extra;
      if (remaining > Duration.zero) {
        return SessionRecoveryDecision(
          action: RecoveryAction.offerChoice,
          phase: 'pausedFocus',
          timeline: completed,
          phaseElapsedFocus: focused,
          phaseRemaining: remaining,
        );
      }
      return SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: 'breakReady',
        timeline: [...completed, focused],
      );
    case 'pausedFocus':
      return SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: phase,
        timeline: completed,
        phaseElapsedFocus: phaseElapsedFocus,
        phaseRemaining: phaseRemaining,
      );
    case 'breakReady':
      return SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: phase,
        timeline: completed,
        phaseRemaining: phaseRemaining,
      );
    case 'breaking':
      final extra = unattendedElapsed();
      final rested = phaseElapsedBreak + extra;
      final remaining = phaseRemaining - extra;
      if (remaining > Duration.zero) {
        return SessionRecoveryDecision(
          action: RecoveryAction.offerChoice,
          phase: 'pausedBreak',
          timeline: completed,
          phaseElapsedBreak: rested,
          phaseRemaining: remaining,
        );
      }
      return SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: 'pausedFocus',
        timeline: [...completed, rested],
        phaseRemaining: nextFocusDuration,
      );
    case 'pausedBreak':
      return SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: phase,
        timeline: completed,
        phaseElapsedBreak: phaseElapsedBreak,
        phaseRemaining: phaseRemaining,
      );
    default:
      return const SessionRecoveryDecision(
        action: RecoveryAction.discardInvalid,
      );
  }
}

List<Duration> _legacyTimeline(Duration focus, Duration rest) {
  if (focus == Duration.zero && rest == Duration.zero) return const [];
  return [focus, rest];
}
