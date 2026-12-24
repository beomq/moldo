import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/text_scale.dart';

Widget _wrap({required bool fixed, required double systemScale}) {
  const text = Text('몰두', style: TextStyle(fontSize: 20));
  final content = fixed ? fixedTextScale(text) : text;
  return MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(systemScale)),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: content),
    ),
  );
}

double _renderedWidth(WidgetTester tester) {
  final renderText = tester.renderObject<RenderParagraph>(find.byType(Text));
  return renderText.size.width;
}

void main() {
  testWidgets('fixedTextScale는 시스템 배율 3.0에서도 렌더 폭을 배율 1.0과 동일하게 유지한다',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(fixed: false, systemScale: 1.0));
    final baselineWidth = _renderedWidth(tester);

    await tester.pumpWidget(_wrap(fixed: false, systemScale: 3.0));
    final scaledWidth = _renderedWidth(tester);

    await tester.pumpWidget(_wrap(fixed: true, systemScale: 3.0));
    final fixedWidth = _renderedWidth(tester);

    // 시스템 배율이 실제로 텍스트를 키우는지 먼저 확인해 테스트 자체가 무의미해지지 않게 한다.
    expect(scaledWidth, greaterThan(baselineWidth));
    // 고정 적용 시에는 배율 1.0과 동일해야 한다.
    expect(fixedWidth, baselineWidth);
  });
}
