import 'dart:math';
import 'package:material_ui/material_ui.dart';

extension ResponsiveExtension on BuildContext {
  /// 현재 기기의 화면 폭 (가로)
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// 현재 기기의 화면 높이 (세로)
  double get screenHeight => MediaQuery.sizeOf(this).height;

  /// 기준 디바이스 폭 (기본 모바일 기준: 375.0px) 대비 화면 비율
  double get _scaleRatio => screenWidth / 375.0;

  /// 폴더블 및 태블릿 등 대화면 대응용 안전 스케일링 비율
  /// 일반 모바일폰 스케일은 따르되, 대화면 기기에서 텍스트가 무분별하게 거대해지는 것을 방지하기 위해 최대 1.25배로 제한합니다.
  double get _safeScaleRatio => min(_scaleRatio, 1.25);

  /// 반응형 폰트 크기 계산 (SP)
  /// [size]에 원래 지정하려던 고정 폰트 크기를 입력하면 디바이스 크기에 맞춰 비례 조정됩니다.
  double rSp(double size) {
    return (size * _safeScaleRatio).roundToDouble();
  }

  /// 반응형 폭 계산 (Width)
  double rWidth(double size) {
    return (size * _safeScaleRatio).roundToDouble();
  }

  /// 반응형 높이 계산 (Height)
  /// 기준 디바이스 높이(812.0px) 대비 세로 비율에 따라 동적으로 가감됩니다.
  double rHeight(double size) {
    return (size * (screenHeight / 812.0)).roundToDouble();
  }
}
