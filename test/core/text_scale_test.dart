import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/text_scale.dart';

void main() {
  testWidgets('시스템 글꼴 확대에도 앱 텍스트 배율은 1.0으로 고정된다', (WidgetTester tester) async {
    late TextScaler observedScaler;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: fixedTextScale(
          Builder(
            builder: (context) {
              observedScaler = MediaQuery.textScalerOf(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    expect(observedScaler.scale(16), 16);
  });
}
