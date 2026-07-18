import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';

/// Sega Design System 간격, 모서리, 테두리, 그림자 토큰.
class SegaSpacing {
  SegaSpacing._();

  // 8px 기반 spacing scale
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 16;
  static const double md = 24;
  static const double lg = 32;
  static const double xl = 48;
  static const double xxl = 64;
  static const double sectionGap = 80;
  static const double sectionPadding = 128;

  // Container
  static const double containerMaxWidth = 1200;
  static const double containerHorizontalPadding = 32;

  // Radius
  static const double radiusBase = 0;
  static const double radiusFull = 9999;

  // Border widths
  static const double borderDefault = 1;
  static const double borderEmphasis = 2;
  static const double borderHeavy = 3;
  static const double borderButton = 4;

  // Button press offset
  static const double buttonPressOffset = 5;
}

/// Sega Design System 그림자 헬퍼.
class SegaShadows {
  SegaShadows._();

  /// 단색 solid offset shadow. blurRadius는 항상 0.
  static List<BoxShadow> solid({
    required Color color,
    required double offset,
    double? spread,
  }) {
    return [
      BoxShadow(
        color: color,
        blurRadius: 0,
        spreadRadius: spread ?? 0,
        offset: Offset(0, offset),
      ),
    ];
  }

  static List<BoxShadow> shadow2xs(Color dark) =>
      solid(color: dark, offset: 2);
  static List<BoxShadow> shadowXs(Color dark) =>
      solid(color: dark, offset: 4);
  static List<BoxShadow> shadowSm(Color dark) =>
      solid(color: dark, offset: 6);
  static List<BoxShadow> shadowMd(Color dark) =>
      solid(color: dark, offset: 8);
  static List<BoxShadow> shadowLg(Color brand) =>
      solid(color: brand, offset: 8);

  /// Brand ring shadow — 5개의 concentric ring.
  /// Flutter BoxShadow 여러 개를 겹쳐 각 링을 만든다.
  /// 바깥쪽 링부터 안쪽 링 순으로 그려야 안쪽 색상이 위에 올라온다.
  static List<BoxShadow> brandRing(SegaColorTokens c) {
    const double step = 3;
    return [
      _ring(color: c.danger, inner: step * 4, outer: step * 5),
      _ring(color: c.quaternaryBrand, inner: step * 3, outer: step * 4),
      _ring(color: c.tertiaryBrand, inner: step * 2, outer: step * 3),
      _ring(color: c.secondaryBrand, inner: step, outer: step * 2),
      _ring(color: c.brand, inner: 0, outer: step),
    ];
  }

  /// 각 링은 안쪽 offset/ spread 조합으로 만든다.
  static BoxShadow _ring({
    required Color color,
    required double inner,
    required double outer,
  }) {
    final width = outer - inner;
    return BoxShadow(
      color: color,
      blurRadius: 0,
      spreadRadius: width,
      offset: const Offset(0, 0),
    );
  }

  /// Card 위에 입체감을 주는 rainbow ring.
  /// 브랜드 색상 4가지 + danger accent.
  static List<BoxShadow> cardRing(SegaColorTokens c) => brandRing(c);

  /// Card/Dialog 등에서 사용하는 부드러운 ring shadow.
  /// 강도를 낮춰 눈에 덜 띄지만 레트로 감성은 유지한다.
  static List<BoxShadow> softRing(SegaColorTokens c) {
    const double step = 2;
    const double alpha = 0.45;

    // 라이트모드: 카드 ring을 주황색으로 통일 (이중선 느낌 유지)
    if (c.brightness == Brightness.light) {
      final orange = c.brand.withValues(alpha: alpha);
      return [
        _ring(color: orange, inner: step * 3, outer: step * 4),
        _ring(color: orange, inner: 0, outer: step),
      ];
    }

    return [
      _ring(
          color: c.danger.withValues(alpha: alpha), inner: step * 4, outer: step * 5),
      _ring(
          color: c.quaternaryBrand.withValues(alpha: alpha),
          inner: step * 3,
          outer: step * 4),
      _ring(
          color: c.tertiaryBrand.withValues(alpha: alpha),
          inner: step * 2,
          outer: step * 3),
      _ring(
          color: c.secondaryBrand.withValues(alpha: alpha),
          inner: step,
          outer: step * 2),
      _ring(
          color: c.brand.withValues(alpha: alpha), inner: 0, outer: step),
    ];
  }

  /// Button 아래 offset block shadow.
  static List<BoxShadow> buttonBlock(SegaColorTokens c, Color color) =>
      solid(color: color.withValues(alpha: 0.85), offset: SegaSpacing.buttonPressOffset);
}

/// 하위호환용. 신규 코드는 [SegaSpacing] 사용.
@Deprecated('Use SegaSpacing instead')
class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 16;
  static const double xl = 24;

  static const double radiusSm = 10;
  static const double radiusMd = 12;
  static const double radiusLg = 24;
}
