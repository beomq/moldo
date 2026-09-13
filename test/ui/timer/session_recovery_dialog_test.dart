import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/ui/timer/widget/session_recovery_dialog.dart';

void main() {
  const decision = SessionRecoveryDecision(
    action: RecoveryAction.offerChoice,
    phase: 'pausedFocus',
    timeline: [Duration(minutes: 12), Duration(minutes: 3)],
    phaseElapsedFocus: Duration(seconds: 37),
    phaseRemaining: Duration(minutes: 8),
  );

  testWidgets('recovery choice shows pending actuals and cannot be dismissed',
      (tester) async {
    SessionRecoveryChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                choice = await showSessionRecoveryDialog(
                  context: context,
                  decision: decision,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(SessionRecoveryDialog), findsOneWidget);
    expect(find.textContaining('집중 12분 37초 · 휴식 3분 0초'), findsOneWidget);
    expect(find.text('이어하기'), findsOneWidget);
    expect(find.text('종료하고 저장'), findsOneWidget);

    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.byType(SessionRecoveryDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SessionRecoveryDialog), findsOneWidget);
    expect(choice, isNull);

    await tester.tap(find.byKey(const ValueKey('recovery_continue_button')));
    await tester.pumpAndSettle();
    expect(choice, SessionRecoveryChoice.continueSession);
  });

  testWidgets('finish choice is explicit', (tester) async {
    SessionRecoveryChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                choice = await showSessionRecoveryDialog(
                  context: context,
                  decision: decision,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recovery_finish_button')));
    await tester.pumpAndSettle();
    expect(choice, SessionRecoveryChoice.finishAndSave);
  });
}
