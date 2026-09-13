import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/unfinished_session_record.dart';

void main() {
  final savedAt = DateTime.utc(2026, 9, 13, 12);

  ActiveSessionSnapshot snapshot({
    String phase = 'focusing',
    DateTime? deadline,
    Duration phaseFocus = const Duration(seconds: 20),
    Duration phaseBreak = Duration.zero,
    Duration remaining = const Duration(seconds: 40),
    List<Duration> timeline = const [
      Duration(minutes: 2),
      Duration(seconds: 30),
    ],
  }) =>
      ActiveSessionSnapshot(
        userId: 'user-1',
        settlementId: 'settlement-1',
        rewardDay: '2026-09-13',
        phase: phase,
        savedAt: savedAt,
        phaseDeadline: deadline,
        elapsedFocusBeforePhase: const Duration(minutes: 2),
        phaseElapsedFocus: phaseFocus,
        elapsedBreakBeforePhase: const Duration(seconds: 30),
        phaseElapsedBreak: phaseBreak,
        phaseRemaining: remaining,
        primaryGoal: const SessionGoal(
          id: 'direct',
          type: SessionGoalType.direct,
          title: '논문 읽기',
          targetSeconds: 1800,
        ),
        targetGroups: const [
          SessionGoal(
            id: 'group:g1',
            type: SessionGoalType.group,
            title: '아침 몰두',
            targetSeconds: 3600,
            groupId: 'g1',
          ),
        ],
        timeline: timeline,
        config: SessionConfig(
          subjectId: '공부',
          focusSeconds: 60,
          breakMin: 1,
          breakMax: 1,
          preset: 'test',
        ),
      );

  test('today projection exposes unfinished running focus without settling it',
      () {
    final record = projectUnfinishedSession(
      snapshot: snapshot(
        deadline: savedAt.add(const Duration(seconds: 40)),
      ),
      userId: 'user-1',
      today: '2026-09-13',
      now: savedAt.add(const Duration(seconds: 7)),
    );

    expect(record?.settlementId, 'settlement-1');
    expect(record?.phase, 'pausedFocus');
    expect(record?.focused, const Duration(minutes: 2, seconds: 27));
    expect(record?.rested, const Duration(seconds: 30));
    expect(record?.goalTitle, '논문 읽기');
    expect(record?.groupTitles, ['아침 몰두']);
  });

  test('paused break projection does not accrue while waiting', () {
    final record = projectUnfinishedSession(
      snapshot: snapshot(
        phase: 'pausedBreak',
        phaseFocus: Duration.zero,
        phaseBreak: const Duration(seconds: 11),
        remaining: const Duration(seconds: 49),
        timeline: const [Duration(minutes: 2)],
      ),
      userId: 'user-1',
      today: '2026-09-13',
      now: savedAt.add(const Duration(days: 2)),
    );

    expect(record?.phase, 'pausedBreak');
    expect(record?.focused, const Duration(minutes: 2));
    expect(record?.rested, const Duration(seconds: 11));
  });

  test('other users and days are not projected into today', () {
    expect(
      projectUnfinishedSession(
        snapshot: snapshot(),
        userId: 'other-user',
        today: '2026-09-13',
        now: savedAt,
      ),
      isNull,
    );
    expect(
      projectUnfinishedSession(
        snapshot: snapshot(),
        userId: 'user-1',
        today: '2026-09-14',
        now: savedAt,
      ),
      isNull,
    );
  });
}
