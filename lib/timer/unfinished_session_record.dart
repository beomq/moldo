import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_recovery.dart';

class UnfinishedSessionRecord {
  const UnfinishedSessionRecord({
    required this.settlementId,
    required this.rewardDay,
    required this.phase,
    required this.focused,
    required this.rested,
    required this.goalTitle,
    required this.groupTitles,
  });

  final String settlementId;
  final String rewardDay;
  final String phase;
  final Duration focused;
  final Duration rested;
  final String goalTitle;
  final List<String> groupTitles;
}

UnfinishedSessionRecord? projectUnfinishedSession({
  required ActiveSessionSnapshot snapshot,
  required String userId,
  required String today,
  required DateTime now,
}) {
  if (snapshot.userId != userId || snapshot.rewardDay != today) return null;
  final decision = decideSessionRecovery(
    phase: snapshot.phase,
    phaseDeadline: snapshot.phaseDeadline,
    elapsedFocusBeforePhase: snapshot.elapsedFocusBeforePhase,
    phaseElapsedFocus: snapshot.phaseElapsedFocus,
    elapsedBreakBeforePhase: snapshot.elapsedBreakBeforePhase,
    phaseElapsedBreak: snapshot.phaseElapsedBreak,
    phaseRemaining: snapshot.phaseRemaining,
    timeline: snapshot.timeline,
    nextFocusDuration: Duration(seconds: snapshot.config?.focusSeconds ?? 0),
    savedAt: snapshot.savedAt,
    now: now,
  );
  if (decision.action != RecoveryAction.offerChoice) return null;
  return UnfinishedSessionRecord(
    settlementId: snapshot.settlementId,
    rewardDay: snapshot.rewardDay,
    phase: decision.phase,
    focused: decision.creditedFocus,
    rested: decision.creditedBreak,
    goalTitle: snapshot.primaryGoal.title,
    groupTitles:
        snapshot.targetGroups.map((goal) => goal.title).toList(growable: false),
  );
}
