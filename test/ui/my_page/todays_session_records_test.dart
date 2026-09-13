import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/unfinished_session_record.dart';
import 'package:moldo/ui/my_page/widget/todays_session_records.dart';

void main() {
  testWidgets('today records separates unfinished break from settled history',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: TodaysSessionRecords(
            unfinished: UnfinishedSessionRecord(
              settlementId: 'active-1',
              rewardDay: '2026-09-13',
              phase: 'pausedBreak',
              focused: Duration(minutes: 12, seconds: 37),
              rested: Duration(seconds: 42),
              goalTitle: '논문 읽기',
              groupTitles: ['아침 몰두'],
            ),
            settled: [
              SettledSessionSummary(
                settlementId: 'settled-1',
                rewardDay: '2026-09-13',
                focusedSeconds: 300,
                goalLabels: ['영어 공부'],
                groupLabels: [],
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('오늘의 기록'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('pending_session_record')), findsOneWidget);
    expect(find.textContaining('휴식 일시정지'), findsOneWidget);
    expect(find.text('집중 12분 37초 · 휴식 42초'), findsOneWidget);
    expect(find.text('논문 읽기 · 정산 전 (보상·미션 미반영)'), findsOneWidget);
    expect(find.text('모임 · 아침 몰두'), findsOneWidget);
    expect(find.textContaining('5분 0초 · 정산 완료'), findsOneWidget);
    expect(find.text('영어 공부'), findsOneWidget);
  });
}
