import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/ui/social/widget/mate_profile_dialog.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> open(WidgetTester tester, Map<String, dynamic> extra) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpKorean(MaterialApp(
      home: Scaffold(
        body: MateProfileDialog(
          mate: MateStatus.fromMap({
            'uid': 'friend',
            'nickname': '친구',
            'todayFocusMinutes': 60,
            'weeklyGardenData': [0, 0, 0, 0, 0, 1, 2],
            ...extra,
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final offset in [-1, 1]) {
    testWidgets('오늘과 하루 차이인 기록($offset)은 오늘 점수에서 뺀다', (tester) async {
      final now = DateTime.now();
      final day = DateTime(now.year, now.month, now.day + offset);
      await open(tester, {
        'groupFocusDate': day.toIso8601String().substring(0, 10),
        'todayFocusMinutes': 180,
      });
      expect(find.text('오늘 몰두 점수: 0 P'), findsOneWidget);
      expect(find.text('오늘 몰두 점수: 180 P'), findsNothing);
    });
  }

  testWidgets('점수는 1분에 1점이고 주간 시간은 실제 분이다', (tester) async {
    await open(tester, {
      'weeklyFocusMinutes': [0, 0, 0, 0, 0, 45, 60],
    });

    expect(find.text('오늘 몰두 점수: 60 P'), findsOneWidget);
    expect(find.text('총 105분'), findsOneWidget);
  });

  for (final (name, broken) in const [
    ('길이가 3', [10, 20, 30]),
    ('글자가 섞인 값', [0, 0, 0, 'x', 0, 0, 0]),
  ]) {
    testWidgets('다른 기기가 $name을 보내도 열리고 주간 시간은 숨긴다', (tester) async {
      await open(tester, {
        'weeklyFocusMinutes': broken,
        'weeklyGardenData': broken,
      });

      expect(tester.takeException(), isNull);
      expect(find.text('오늘 몰두 점수: 60 P'), findsOneWidget);
      expect(find.text('주간 몰두 분석'), findsNothing);
    });
  }

  testWidgets('소수로 온 분은 정수로 보인다', (tester) async {
    await open(tester, {
      'weeklyFocusMinutes': [0, 0, 0, 0, 0, 45.5, 60],
    });

    expect(find.text('총 105분'), findsOneWidget);
  });

  testWidgets('집중하지 않은 날의 막대는 0이다', (tester) async {
    await open(tester, {
      'weeklyFocusMinutes': [0, 1, 0, 0, 0, 0, 4],
    });

    final chart = tester.widget<BarChart>(find.byType(BarChart));
    expect(
      [for (final group in chart.data.barGroups) group.barRods.single.toY],
      [0, 1, 0, 0, 0, 0, 4],
    );
  });

  testWidgets('분 값을 보내지 않은 친구는 주간 시간을 숨긴다', (tester) async {
    await open(tester, const {});

    expect(find.text('주간 몰두 분석'), findsNothing);
    expect(find.textContaining('총 '), findsNothing);
  });
}
