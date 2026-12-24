import 'package:material_ui/material_ui.dart';

/// 시스템 글꼴 크기 설정이 앱 레이아웃을 변형시키지 않도록 텍스트 배율을 1.0으로 고정한다.
Widget fixedTextScale(Widget child) {
  return MediaQuery.withNoTextScaling(child: child);
}
