import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/widget/sega_button.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> open(WidgetTester tester) async {
    // 모의 서비스의 반복 타이머는 위젯 테스트의 가짜 시간 밖에서 시작한다.
    await tester.runAsync(() async => SocialServiceFactory.create());
    await tester.pumpKorean(const MaterialApp(home: SocialFeedScreen()));
    await tester.pumpAndSettle();
  }

  testWidgets('모임 만들기 단추의 이름과 동작을 화면 읽기에 전달한다', (tester) async {
    await open(tester);
    final create = find.byType(FloatingActionButton);
    expect(tester.getSemantics(create),
        isSemantics(label: '모임 만들기', hasTapAction: true));
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text('모임 만들기'), findsOneWidget);
  });

  testWidgets('요일을 누르면 선택과 해제를 화면 읽기에서도 구분한다', (tester) async {
    await open(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final monday = find.text('월');
    await tester.ensureVisible(monday);
    await tester.pumpAndSettle();

    for (final selected in [true, false]) {
      await tester.tap(monday);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(monday),
        isSemantics(
          label: '월',
          hasTapAction: true,
          hasSelectedState: true,
          isSelected: selected,
        ),
      );
    }
  });

  testWidgets('접은 Duo에서 목록 끝의 가입 단추를 만들기 단추가 가리지 않는다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(466, 678));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester);
    final list = find.byType(ListView).last;
    await tester.drag(list, const Offset(0, -2000));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)))
        .position;
    expect(position.pixels, position.maxScrollExtent);

    final join = tester.getRect(find
        .ancestor(
            of: find.text('모임 가입').last, matching: find.byType(SegaButton))
        .first);
    final create = tester.getRect(find.byType(FloatingActionButton));
    expect(join.overlaps(create), isFalse, reason: '$join $create');
  });
}
