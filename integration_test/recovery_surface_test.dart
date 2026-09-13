import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/timer/unfinished_session_record.dart';
import 'package:moldo/ui/my_page/widget/todays_session_records.dart';
import 'package:moldo/ui/timer/widget/session_recovery_dialog.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mock surface shows today pending record and restart choice',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SegaAppTheme.dark(),
        home: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const TodaysSessionRecords(
                    unfinished: UnfinishedSessionRecord(
                      settlementId: 'surface-recovery',
                      rewardDay: '2026-09-13',
                      phase: 'pausedBreak',
                      focused: Duration(minutes: 12, seconds: 37),
                      rested: Duration(seconds: 42),
                      goalTitle: '논문 읽기',
                      groupTitles: ['아침 몰두'],
                    ),
                    settled: [
                      SettledSessionSummary(
                        settlementId: 'settled-surface',
                        rewardDay: '2026-09-13',
                        focusedSeconds: 300,
                        goalLabels: ['영어 공부'],
                        groupLabels: [],
                      ),
                    ],
                  ),
                  Builder(
                    builder: (context) => ElevatedButton(
                      key: const Key('show-recovery'),
                      onPressed: () => showSessionRecoveryDialog(
                        context: context,
                        decision: const SessionRecoveryDecision(
                          action: RecoveryAction.offerChoice,
                          phase: 'pausedBreak',
                          timeline: [Duration(minutes: 12)],
                          phaseElapsedBreak: Duration(seconds: 42),
                          phaseRemaining: Duration(minutes: 4, seconds: 18),
                        ),
                      ),
                      child: const Text('restart'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('pending_session_record')), findsOneWidget);
    await binding.takeScreenshot('todays-records');

    await tester.tap(find.byKey(const Key('show-recovery')));
    await tester.pumpAndSettle();
    expect(find.byType(SessionRecoveryDialog), findsOneWidget);
    expect(
        find.byKey(const ValueKey('recovery_continue_button')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('recovery_finish_button')), findsOneWidget);
    await binding.takeScreenshot('restart-choice');
  });
}
