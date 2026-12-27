import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_theme.dart';
import 'package:moldo/ui/widget/app_toast.dart';

void main() {
  late BuildContext screen;
  late int behindTaps;

  Future<void> open(WidgetTester tester) async {
    behindTaps = 0;
    addTearDown(AppToast.dismiss);
    await tester.pumpWidget(MaterialApp(
      theme: SegaAppTheme.dark(),
      home: Builder(builder: (context) {
        screen = context;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => behindTaps++,
        );
      }),
    ));
  }

  testWidgets('버튼이 없는 안내는 2.5초 보이고 뒤 화면을 누르는 것을 막지 않는다', (tester) async {
    await open(tester);
    AppToast.show(screen, '안내');
    await tester.pump();
    expect(find.byType(TextButton), findsNothing);

    await tester.tapAt(tester.getCenter(find.text('안내')));
    expect(behindTaps, 1);

    await tester.pump(const Duration(milliseconds: 2499));
    expect(find.text('안내'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('안내'), findsNothing);
  });

  testWidgets('버튼이 있는 안내는 5초 보이고 버튼만 눌린다', (tester) async {
    await open(tester);
    var pressed = 0;
    void show() => AppToast.show(screen, '안내',
        action: (label: '버튼', onPressed: () => pressed++));
    show();
    await tester.pump();
    expect(
      tester.getSize(find.byType(TextButton)).height,
      greaterThanOrEqualTo(48),
    );

    await tester.tapAt(tester.getCenter(find.text('안내')));
    expect((behindTaps, pressed), (1, 0));

    await tester.pump(const Duration(milliseconds: 4999));
    expect(find.text('버튼'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('버튼'), findsNothing);

    show();
    await tester.pump();
    await tester.tap(find.text('버튼'));
    await tester.pump();
    expect((behindTaps, pressed), (1, 1));
    expect(find.text('안내'), findsNothing);
  });
}
