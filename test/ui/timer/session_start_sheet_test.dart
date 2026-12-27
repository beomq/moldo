import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/ui/timer/widget/session_start_sheet.dart';

import '../../support/app_fonts.dart';

void main() {
  const goals = [
    SessionGoal(
      id: 'default',
      type: SessionGoalType.defaultGoal,
      title: '기본 목표',
      targetSeconds: 7200,
    ),
    SessionGoal(
      id: 'group:a',
      type: SessionGoalType.group,
      title: '공부 모임 A',
      targetSeconds: 3600,
      groupId: 'a',
    ),
    SessionGoal(
      id: 'group:b',
      type: SessionGoalType.group,
      title: '공부 모임 B',
      targetSeconds: 5400,
      groupId: 'b',
    ),
    SessionGoal(
      id: 'direct',
      type: SessionGoalType.direct,
      title: '이번만 직접',
      targetSeconds: 1800,
    ),
  ];

  setUpAll(loadAppFonts);

  for (final scale in [1.0, 2.0]) {
    testWidgets('402 너비, 글씨 $scale배에서 시작 제목과 추천 시간을 구분한다', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      addTearDown(tester.view.reset);
      await _pumpSheet(tester, [goals.first, goals.last], scale: scale);

      final badge = tester.getRect(find.text('추천'));
      final duration = tester.getRect(find.text('2시간'));
      expect(duration.left - badge.right, greaterThanOrEqualTo(4));
      const title = '오늘의 목표를 선택하세요';
      final paragraph = tester.renderObject<RenderParagraph>(find.text(title));
      final word = paragraph.getBoxesForSelection(TextSelection(
        baseOffset: title.indexOf('선'),
        extentOffset: title.length,
      ));
      expect(word, hasLength(1));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('목표 하나를 고르고 여러 모임을 함께 선택한다', (tester) async {
    await _pumpSheet(tester, goals);

    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    expect(find.text('추천'), findsOneWidget);
    expect(find.text('지금 할 일 (주제)'), findsNothing);
    expect(find.text('한 줄 각오'), findsNothing);
    expect(find.text('어떤 분야에 몰두하실 건가요?'), findsNothing);

    await tester.tap(find.text('공부 모임 A').first);
    await tester.pump();

    var groupTiles = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect(groupTiles[0].value, isTrue);
    expect(groupTiles[0].onChanged, isNull);

    final secondGroupTile = find.byType(CheckboxListTile).at(1);
    await tester.ensureVisible(secondGroupTile);
    await tester.tap(secondGroupTile);
    await tester.pump();
    groupTiles = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect(groupTiles.map((tile) => tile.value), [true, true]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('이번만 직접 목표는 15분 미만을 차단한다', (tester) async {
    await _pumpSheet(tester, goals);

    await tester.tap(find.text('이번만 직접'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField), '10');
    await tester.tap(find.text('집중 시작'));
    await tester.pump();

    expect(find.text('15분 이상 입력해 주세요.'), findsWidgets);
    expect(find.byType(SessionStartSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('시작 시트에서 집중 주기와 랜덤 휴식 범위를 설정한다', (tester) async {
    await _pumpSheet(tester, goals);

    expect(find.text('집중 50분 · 랜덤 휴식 5~15분'), findsOneWidget);
    final rhythmTitle = find.text('집중 리듬');
    await tester.ensureVisible(rhythmTitle);
    await tester.tap(rhythmTitle);
    await tester.pumpAndSettle();
    final fortyFiveMinutes = find.text('45분');
    await tester.ensureVisible(fortyFiveMinutes);
    await tester.tap(fortyFiveMinutes);
    await tester.pump();

    expect(find.text('집중 45분 · 랜덤 휴식 5~15분'), findsOneWidget);
    expect(find.byType(RangeSlider), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('목표가 없거나 짧은 모임도 목표를 알려 주고 고를 수 있다', (tester) async {
    await _pumpSheet(tester, [
      goals.first,
      for (final (id, title, seconds) in const [
        ('free', '자유 모임', 0),
        ('ten', '짧은 모임', 600),
        ('half', '아주 짧은 모임', 30),
      ])
        SessionGoal(
          id: 'group:$id',
          type: SessionGoalType.group,
          title: title,
          targetSeconds: seconds,
          groupId: id,
        ),
    ]);

    expect(find.text('자유 집중'), findsOneWidget);
    expect(find.text('10분'), findsOneWidget);
    expect(find.text('30초'), findsOneWidget);
    expect(find.text('0분'), findsNothing);
    expect(find.text('가입한 모임이 없습니다.'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNWidgets(3));

    await tester.tap(find.text('자유 모임').first);
    await tester.pump();

    final freeTile =
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first);
    expect(freeTile.value, isTrue);
    expect(freeTile.onChanged, isNull);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpSheet(
  WidgetTester tester,
  List<SessionGoal> goals, {
  double scale = 1,
}) async {
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('ko')],
      path: 'unused',
      startLocale: const Locale('ko'),
      fallbackLocale: const Locale('ko'),
      assetLoader: const _SheetAssetLoader(),
      child: Builder(
        builder: (context) => MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.appLocalizationDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: SessionStartSheet(
              goals: goals,
              initialChoice: const SessionStartChoice(
                selectedGoalId: 'default',
                targetGroupIds: {},
              ),
              initialConfig: SessionConfig.defaultConfig(),
              recommendedGoalId: 'default',
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _SheetAssetLoader extends AssetLoader {
  const _SheetAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) {
    return Future.value({
      'common': {'cancel': '취소'},
      'session_start': {
        'kicker': '몰두 시작',
        'title': '오늘의 목표를 선택하세요',
        'goal_question': '어떤 목표를 따라갈까요?',
        'group_question': '어느 모임에 반영할까요?',
        'free_focus': '자유 집중',
        'direct_minutes': '이번만 집중할 시간(분)',
        'direct_minimum': '15분 이상 입력해 주세요.',
        'no_groups': '가입한 모임이 없습니다.',
        'primary_group_locked': '이 모임 목표를 선택해 필수로 반영됩니다.',
        'rhythm_title': '집중 리듬',
        'rhythm_summary': '집중 {}분 · 랜덤 휴식 {}~{}분',
        'break_range': '랜덤 휴식 범위',
        'start': '집중 시작',
      },
    });
  }
}
