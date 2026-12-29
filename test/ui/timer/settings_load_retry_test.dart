import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/timer/widget/session_start_sheet.dart';
import 'package:moldo/ui/widget/sega_button.dart';

import 'timer_fixture.dart';

void main() {
  tearDown(() => Hive.close());

  Future<void> doubleTap(WidgetTester tester) async {
    for (final duringLoad in [true, false]) {
      final button = find.widgetWithText(SegaButton, '목표 선택');
      final sheet = find.byType(SessionStartSheet, skipOffstage: false);
      if (duringLoad) {
        // 모임 응답을 기다리기 시작할 때, 첫 응답이 오기 전에 다시 누른다.
        final press = tester.widget<SegaButton>(button).onPressed!;
        var pressedAgain = false;
        runZoned(press, zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            if (!pressedAgain && duration == const Duration(seconds: 1)) {
              pressedAgain = true;
              press();
            }
            return parent.createTimer(zone, duration, callback);
          },
        ));
        await tester.pump();
        expect(pressedAgain, isTrue);
      } else {
        await tester.tap(button);
        await tester.tap(button);
      }
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    }
  }

  testWidgets('설정 읽기 실패 후 다시 시도하면 저장된 시간으로 열고 연타해도 창은 하나만 연다', (tester) async {
    final uid = await prepareTimer(tester);
    final box = Hive.box<dynamic>('settings_$uid');
    await tester.runAsync(() async => SocialServiceFactory.create());

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await box.put('last_session_config', '읽을 수 없는 값');
    await showTimer(tester);
    await settle();

    await tester.tap(find.text('목표 선택'));
    await settle();
    expect(find.text('집중 설정을 불러오지 못했습니다.'), findsOneWidget);
    expect(find.byType(SessionStartSheet), findsNothing);
    expect(box.get('last_session_config'), '읽을 수 없는 값');

    final saved = SessionConfig.defaultConfig().copyWith(focusSeconds: 45 * 60);
    await box.put('last_session_config', saved.toMap());
    await tester.tap(find.text('다시 시도'));
    await settle();
    expect(find.byType(SessionStartSheet), findsOneWidget);
    expect(find.textContaining('집중 45분 ·'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle();
    await doubleTap(tester);
    await tester.tap(find.text('목표 선택'));
    await settle();
    expect(find.byType(SessionStartSheet), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
