import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/my_page/my_page_screen.dart';
import 'package:moldo/ui/widget/app_toast.dart';

void main() {
  const uid = 'local_test_user';
  late Box<StudyData> records;

  setUp(() async {
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    records = await Hive.openBox<StudyData>(uid, bytes: Uint8List(0));
    await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
    await Hive.openBox<dynamic>('weekly_routines_$uid', bytes: Uint8List(0));
  });

  tearDown(() => Hive.close());

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('ko'),
    ValueNotifier<bool>? active,
  }) async {
    tester.view.physicalSize = const Size(560, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(AppToast.dismiss);
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: [locale],
      path: 'assets/translations',
      startLocale: locale,
      assetLoader: const _TranslationFile(),
      child: Builder(
        builder: (context) => MaterialApp(
          theme: SegaAppTheme.dark(),
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.appLocalizationDelegates,
          home: active == null
              ? const MyPageScreen()
              : ValueListenableBuilder<bool>(
                  valueListenable: active,
                  builder: (_, visible, __) => MyPageScreen(isActive: visible),
                ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  StudyData record(int day, int minutes, {int targetMinutes = 60}) => StudyData(
        date: '2026-12-$day',
        totalStudyTime: Duration(minutes: minutes).toString(),
        targetedStudyTime: Duration(minutes: targetMinutes).toString(),
        totalBreakTime: '0:00:00.000000',
        studyAndBreakTime: const [],
      );

  Future<void> swipeKeepingToast(WidgetTester tester, Finder row) async {
    await tester.drag(row, const Offset(-900, 0));
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, Finder row) async {
    await swipeKeepingToast(tester, row);
    AppToast.dismiss();
    await tester.pumpAndSettle();
  }

  testWidgets('처음 열기 전에는 루틴만 갱신하고 방문한 기록은 탭을 옮겨도 유지한다', (tester) async {
    await records.add(record(20, 25));
    final routines = Hive.box<dynamic>('weekly_routines_$uid');
    await routines.put(1, {
      'dayOfWeek': 1,
      'isCompleted': true,
      'lastUpdatedDate': '2000-01-01',
    });
    final active = ValueNotifier(false);
    addTearDown(active.dispose);
    await open(tester, active: active);

    expect(routines.get(1)['isCompleted'], isFalse);
    expect(find.byType(Dismissible, skipOffstage: false), findsNothing);

    active.value = true;
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-12-20'));
    await tester.pumpAndSettle();
    expect(find.text('main.detail_target'.tr()), findsOneWidget);

    active.value = false;
    await tester.pumpAndSettle();
    active.value = true;
    await tester.pumpAndSettle();
    expect(find.text('main.detail_target'.tr()), findsOneWidget);
  });

  testWidgets('닉네임을 쓰다 취소하면 키보드가 닫히는 동안에도 오류가 없다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('edit_nickname_button')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.enterText(find.byType(TextField), '몰두');
    await tester.pumpAndSettle();

    await tester.tap(find.text('취소'));
    for (final inset in [200.0, 100.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nickname_field')), findsNothing);
  });

  testWidgets('같은 날짜가 두 번 있어도 민 행만 사라지고 펼친 행은 그대로다', (tester) async {
    // 이전 계정에서 가져온 기록은 같은 날짜가 두 번 있을 수 있다.
    for (final r in [
      record(19, 44),
      record(23, 11),
      record(23, 22),
      record(20, 33),
    ]) {
      await records.add(r);
    }
    await open(tester);
    await tester.tap(find.text('2026-12-19'));
    await tester.pumpAndSettle();
    expect(find.text('main.detail_target'.tr()), findsOneWidget);

    await swipe(
      tester,
      find.ancestor(
        of: find.textContaining(': 11분'),
        matching: find.byType(Dismissible),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(records.values.map((r) => r.totalStudyTime), [
      '0:44:00.000000',
      '0:22:00.000000',
      '0:33:00.000000',
    ]);
    expect(find.textContaining(': 22분'), findsOneWidget);
    expect(find.byType(Dismissible), findsNWidgets(3));
    expect(find.text('main.detail_target'.tr()), findsOneWidget);
  });

  testWidgets('목표 없는 집중은 시간과 날짜로만 세고 달성률에는 넣지 않는다', (tester) async {
    await records.add(record(20, 30));
    await records.add(record(20, 10, targetMinutes: 0));
    await open(tester);

    expect(find.text('50.0%'), findsWidgets);
    expect(find.text('40분'), findsWidgets);
    expect(find.text('1일'), findsWidgets);
    expect(find.textContaining('누적 집중일: 1일'), findsOneWidget);
    expect(find.text('목표 달성률: 50.0% | 집중: 30분'), findsOneWidget);
    expect(find.text('집중: 10분'), findsOneWidget);

    await tester.tap(find.text('2026-12-20').first);
    await tester.pumpAndSettle();
    expect(find.text('자유 집중'), findsOneWidget);
  });

  /// 화면에 보이는 모든 글자. 순서, 합계, 달력, 정산된 몰두를 한꺼번에 견준다.
  List<String?> shownTexts(WidgetTester tester) => [
        for (final text in tester.widgetList<Text>(find.byType(Text)))
          text.data,
      ];

  Future<void> saveGoal(int day, int minutes) => Hive.box<dynamic>(
        'settings_$uid',
      ).put('user_target_goal_day_v1_2026-12-$day', minutes * 60);

  Finder rowOf(String summary) => find.ancestor(
        of: find.text(summary),
        matching: find.byType(Dismissible),
      );

  testWidgets('목표가 저장된 날은 마지막에 고른 목표와 상관없이 그날의 목표로 센다', (tester) async {
    await saveGoal(20, 60);
    await saveGoal(21, 60);
    await records.add(record(20, 60, targetMinutes: 10));
    await records.add(record(21, 60));
    await open(tester);

    expect(find.text('목표 달성률: 100.0% | 집중: 1시간'), findsNWidgets(2));
    expect(find.text('100.0%'), findsWidgets);

    await tester.tap(find.text('2026-12-20'));
    await tester.pumpAndSettle();
    expect(find.text('10분'), findsNothing);
  });

  testWidgets('저장된 목표가 없는 지난 날은 600%도 그대로다', (tester) async {
    await saveGoal(21, 60);
    await records.add(record(20, 60, targetMinutes: 10));
    await records.add(record(21, 45));
    await open(tester);

    expect(find.text('목표 달성률: 600.0% | 집중: 1시간'), findsOneWidget);
    expect(find.text('목표 달성률: 75.0% | 집중: 45분'), findsOneWidget);
    // (60분 + 45분) ÷ (기록의 목표 10분 + 그날의 목표 60분)
    expect(find.text('150.0%'), findsWidgets);
  });

  testWidgets('하루에 목표 있는 기록이 둘이면 진행률은 함께, 목표는 한 번만 센다', (tester) async {
    await saveGoal(20, 60);
    await records.add(record(20, 20));
    await records.add(record(20, 10));
    await open(tester);

    expect(find.text('목표 달성률: 50.0% | 집중: 20분'), findsOneWidget);
    expect(find.text('목표 달성률: 50.0% | 집중: 10분'), findsOneWidget);
    expect(find.text('50.0%'), findsWidgets);
  });

  testWidgets('자유 집중을 따로 보이고 어느 기록을 지워도 남은 기록으로 센다', (tester) async {
    await saveGoal(20, 60);
    await records.add(record(20, 50));
    await records.add(record(20, 40, targetMinutes: 0));
    await open(tester);
    const goalRow = '목표 달성률: 83.3% | 집중: 50분 | 자유 집중 40분';
    expect(find.text(goalRow), findsOneWidget);
    expect(find.text('자유 집중 40분'), findsOneWidget);
    expect(find.text('83.3%'), findsWidgets);
    final before = shownTexts(tester);

    await swipeKeepingToast(tester, rowOf('자유 집중 40분'));
    expect(find.text('목표 달성률: 83.3% | 집중: 50분'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(shownTexts(tester), before);

    await swipeKeepingToast(tester, rowOf(goalRow));
    expect(find.text('목표 달성률: 0.0% | 자유 집중 40분'), findsOneWidget);
    expect(find.text('0.0%'), findsWidgets);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(shownTexts(tester), before);
  });

  testWidgets('기록을 밀어 지우면 정산된 집중에서도 사라진다', (tester) async {
    await records.add(record(20, 25));
    await Hive.box<dynamic>('settings_$uid').put('session_summary_v1_a', {
      'version': 1,
      'rewardDay': '2026-12-20',
      'focusedSeconds': 1500,
      'goals': <Map<String, Object?>>[],
    });
    await open(tester);
    expect(find.text('정산된 집중'), findsOneWidget);

    await swipe(tester, find.text('2026-12-20').last);

    expect(find.text('정산된 집중'), findsNothing);
  });

  testWidgets('가운데 기록을 밀고 되돌리면 순서, 합계, 정산된 집중가 지우기 전과 같다', (tester) async {
    for (final (day, minutes) in [(20, 11), (21, 22), (22, 15)]) {
      await records.add(record(day, minutes));
    }
    await Hive.box<dynamic>('settings_$uid').put('session_summary_v1_a', {
      'version': 1,
      'rewardDay': '2026-12-21',
      'focusedSeconds': 1320,
      'goals': <Map<String, Object?>>[],
    });
    await open(tester);
    final before = shownTexts(tester);
    expect(find.text('48분'), findsWidgets);
    expect(find.text('정산된 집중'), findsOneWidget);

    await swipeKeepingToast(
      tester,
      find.ancestor(
        of: find.textContaining(': 22분'),
        matching: find.byType(Dismissible),
      ),
    );
    expect(find.text('48분'), findsNothing);
    expect(find.text('정산된 집중'), findsNothing);
    expect(find.text('기록을 지웠어요'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();

    expect(find.text('기록을 지웠어요'), findsNothing);
    expect(shownTexts(tester), before);
  });

  testWidgets('되돌리지 않으면 5초 뒤 버튼이 사라지고 기록은 지워진 채다', (tester) async {
    await records.add(record(20, 11));
    await records.add(record(21, 22));
    await open(tester);

    await swipeKeepingToast(tester, find.text('2026-12-21'));
    // 미는 움직임에 든 시간을 빼고도 전의 2.5초보다 오래 보인다.
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('되돌리기'), findsNothing);
    expect(records.values.map((r) => r.date), ['2026-12-20']);
    expect(find.text('2026-12-21'), findsNothing);
  });

  testWidgets('둘을 잇달아 밀고 되돌리면 마지막 기록만 돌아온다', (tester) async {
    for (final day in [20, 21, 22]) {
      await records.add(record(day, 25));
    }
    await open(tester);

    await swipeKeepingToast(tester, find.text('2026-12-20'));
    await swipeKeepingToast(tester, find.text('2026-12-21'));
    expect(find.text('되돌리기'), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();

    expect(records.values.map((r) => r.date), ['2026-12-21', '2026-12-22']);
    expect(find.byType(Dismissible), findsNWidgets(2));
    expect(find.text('되돌리기'), findsNothing);
  });

  testWidgets('화면이 사라진 뒤에 되돌려도 기록이 돌아온다', (tester) async {
    await records.add(record(20, 25));
    await open(tester);
    await swipeKeepingToast(tester, find.text('2026-12-20'));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacement(MaterialPageRoute<void>(
          builder: (_) => const SizedBox(),
        ))
        .ignore();
    await tester.pumpAndSettle();
    expect(find.byType(MyPageScreen), findsNothing);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(records.values.map((r) => r.date), ['2026-12-20']);
  });

  testWidgets('영어로 쓰면 안내와 되돌리기 버튼도 영어로 나온다', (tester) async {
    await records.add(record(20, 25));
    await open(tester, locale: const Locale('en'));

    await swipeKeepingToast(tester, find.text('2026-12-20'));

    expect(find.text('Session deleted'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Undo'), findsOneWidget);
  });

  testWidgets('지난 기록에서 두 날짜를 연달아 밀면 선택한 이틀만 사라진다', (tester) async {
    for (final day in [20, 21, 22, 23]) {
      await records.add(StudyData(
        date: '2026-12-$day',
        totalStudyTime: '0:25:00.000000',
        targetedStudyTime: '1:00:00.000000',
        totalBreakTime: '0:00:00.000000',
        studyAndBreakTime: const [],
      ));
    }
    await open(tester);

    for (final day in [21, 22]) {
      await swipe(tester, find.text('2026-12-$day'));
    }

    expect(records.values.map((r) => r.date), ['2026-12-20', '2026-12-23']);
    expect(find.byType(Dismissible), findsNWidgets(2));
    expect(find.text('2026-12-23'), findsOneWidget);
  });
}

// 번역 키가 그대로 나오면 길어서 줄이 넘치므로 실제 문구를 읽는다.
class _TranslationFile extends AssetLoader {
  const _TranslationFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/${locale.languageCode}.json')
          .readAsStringSync()) as Map<String, dynamic>;
}
