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

  Future<void> open(WidgetTester tester, {ValueNotifier<bool>? active}) async {
    tester.view.physicalSize = const Size(560, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(AppToast.dismiss);
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('ko')],
      path: 'assets/translations',
      startLocale: const Locale('ko'),
      assetLoader: const _KoreanFile(),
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

  StudyData record(int day, int minutes) => StudyData(
        date: '2026-12-$day',
        totalStudyTime: Duration(minutes: minutes).toString(),
        targetedStudyTime: '1:00:00.000000',
        totalBreakTime: '0:00:00.000000',
        studyAndBreakTime: const [],
      );

  Future<void> swipe(WidgetTester tester, Finder row) async {
    await tester.drag(row, const Offset(-900, 0));
    await tester.pumpAndSettle();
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

  testWidgets('기록을 밀어 지우면 정산된 몰두에서도 사라진다', (tester) async {
    await records.add(record(20, 25));
    await Hive.box<dynamic>('settings_$uid').put('session_summary_v1_a', {
      'version': 1,
      'rewardDay': '2026-12-20',
      'focusedSeconds': 1500,
      'goals': <Map<String, Object?>>[],
    });
    await open(tester);
    expect(find.text('정산된 몰두'), findsOneWidget);

    await swipe(tester, find.text('2026-12-20').last);

    expect(find.text('정산된 몰두'), findsNothing);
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
class _KoreanFile extends AssetLoader {
  const _KoreanFile();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('assets/translations/ko.json').readAsStringSync())
          as Map<String, dynamic>;
}
