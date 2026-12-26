import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/my_page/widget/focus_calendar.dart';

void main() {
  StudyData record(String date, int minutes) => StudyData(
        date: date,
        totalStudyTime: Duration(minutes: minutes).toString(),
        targetedStudyTime: '2:00:00.000000',
        totalBreakTime: '0:00:00.000000',
        studyAndBreakTime: const [],
      );

  Future<void> open(
    WidgetTester tester, {
    required DateTime today,
    List<StudyData> records = const [],
    double textScale = 1,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('ko')],
      path: 'assets/translations',
      startLocale: const Locale('ko'),
      assetLoader: const _KoreanFile(),
      child: Builder(
        builder: (context) => MaterialApp(
          theme: theme ?? SegaAppTheme.light(),
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.appLocalizationDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: FocusCalendar(records: records, today: today),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder day(String date) => find.byKey(ValueKey('focus_day_$date'));
  BoxDecoration look(WidgetTester tester, String date) =>
      tester.widget<Container>(day(date)).decoration! as BoxDecoration;

  testWidgets('합계는 날마다의 기록을 더한 값이고 진하기가 시간에 따라 다르다', (tester) async {
    await open(tester, today: DateTime(2026, 12, 25), records: [
      record('2026-11-30', 50),
      record('2026-12-01', 210),
      record('2026-12-21', 25),
      record('2026-12-23', 60),
      record('2026-12-23', 5),
    ]);

    expect(find.text('1시간 30분'), findsOneWidget);
    expect(find.text('5시간 0분'), findsOneWidget);
    final fills = [
      for (final date in [
        '2026-12-22', // 집중 없음
        '2026-12-21',
        '2026-12-23',
        '2026-12-01',
      ])
        look(tester, date).color,
    ];
    expect(fills, everyElement(isNotNull));
    expect(fills.toSet(), hasLength(4));
    expect(look(tester, '2026-12-26').color, isNull);
    expect(look(tester, '2026-12-25').border, isNotNull);
    expect(look(tester, '2026-12-24').border, isNull);
  });

  testWidgets('같은 날짜의 소수 초를 더한 뒤 주와 월의 분을 계산한다', (tester) async {
    StudyData session(String time) => StudyData(
          date: '2027-01-01',
          totalStudyTime: time,
          targetedStudyTime: '2:00:00.000000',
          totalBreakTime: '0:00:00.000000',
          studyAndBreakTime: const [],
        );

    await open(tester, today: DateTime(2027, 1, 1), records: [
      record('2026-12-31', 10),
      session('0:14:45.500000'),
      session('00:15:14.500'),
    ]);

    expect(find.text('0시간 30분'), findsOneWidget);
    expect(find.text('0시간 40분'), findsOneWidget);
  });

  testWidgets('진하기는 1·2·3시간에서 한 단계씩 바뀐다', (tester) async {
    const minutes = [59, 60, 119, 120, 179, 180, 600];
    await open(tester, today: DateTime(2026, 12, 25), records: [
      for (final (i, m) in minutes.indexed) record('2026-12-0${i + 1}', m),
    ]);

    final fills = [
      for (var i = 1; i <= minutes.length; i++)
        look(tester, '2026-12-0$i').color,
    ];
    expect(fills[1], isNot(fills[0]));
    expect(fills[2], fills[1]);
    expect(fills[3], isNot(fills[2]));
    expect(fills[4], fills[3]);
    expect(fills[5], isNot(fills[4]));
    expect(fills[6], fills[5]);
  });

  testWidgets('어두운 테마에서는 합계 칸이 밝은 상자가 되지 않는다', (tester) async {
    await open(tester,
        today: DateTime(2026, 12, 25), theme: SegaAppTheme.dark());

    final box = tester.widget<ColoredBox>(find
        .ancestor(of: find.text('이번 주'), matching: find.byType(ColoredBox))
        .first);
    expect(box.color.computeLuminance(), lessThan(0.1));
  });

  testWidgets('월요일부터 시작하고 칸 높이는 44 이상이다', (tester) async {
    await open(tester, today: DateTime(2026, 12, 25));

    final monday = tester.getRect(day('2026-12-07'));
    final sunday = tester.getRect(day('2026-12-13'));
    expect(sunday.top, monday.top);
    expect(sunday.left, greaterThan(monday.left));
    expect(monday.height, greaterThanOrEqualTo(44));
    expect(find.text('0시간 0분'), findsNWidgets(2));
  });

  testWidgets('지난 달로 넘길 수 있고 이번 달 뒤로는 넘기지 못한다', (tester) async {
    await open(tester, today: DateTime(2026, 12, 25));
    final next = find.byIcon(Icons.chevron_right).hitTestable();
    expect(next, findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(day('2026-11-30'), findsOneWidget);

    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(day('2026-12-01'), findsOneWidget);
    expect(next, findsNothing);
  });

  testWidgets('달을 걸친 주의 합계에는 지난 달 날짜도 들어간다', (tester) async {
    await open(tester, today: DateTime(2026, 12, 2), records: [
      record('2026-11-30', 40),
      record('2026-12-01', 20),
    ]);

    expect(find.text('1시간 0분'), findsOneWidget);
    expect(find.text('0시간 20분'), findsOneWidget);
  });

  testWidgets('글자를 두 배로 키워도 넘치지 않는다', (tester) async {
    await open(
      tester,
      today: DateTime(2026, 12, 25),
      records: [record('2026-12-25', 6000)],
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
  });
}

class _KoreanFile extends AssetLoader {
  const _KoreanFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/ko.json').readAsStringSync())
          as Map<String, dynamic>;
}
