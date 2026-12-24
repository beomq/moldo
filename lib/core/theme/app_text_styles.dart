import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';

/// Sega Design System 타이포그래픽 토큰.
///
/// 기본 폰트는 NeoDunggeunmoPro(네오둥근모 Pro)를 유지한다. 픽셀 폰트 특성상
/// 본문이 촘촘해 보일 수 있으므로, 본문/라벨/캡션 영역에는 자간(letterSpacing)을
/// 넓혀 가독성을 확보한다. 타이틀/숫자는 상대적으로 타이트하게 유지.
class SegaTextStyles {
  SegaTextStyles._();

  static const String _pixel = 'NeoDunggeunmoPro';
  static const Color _defaultColor = Colors.white;

  // ------------------------------------------------------------------
  // 일반 텍스트 스타일 (NeoDunggeunmoPro + 가독성용 자간)
  // ------------------------------------------------------------------

  static const TextStyle h1 = TextStyle(
    fontFamily: _pixel,
    fontSize: 96,
    height: 0.95,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle h2 = TextStyle(
    fontFamily: _pixel,
    fontSize: 64,
    height: 1.0,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle h3 = TextStyle(
    fontFamily: _pixel,
    fontSize: 48,
    height: 1.05,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle h4 = TextStyle(
    fontFamily: _pixel,
    fontSize: 36,
    height: 1.1,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle h5 = TextStyle(
    fontFamily: _pixel,
    fontSize: 28,
    height: 1.2,
    letterSpacing: 0.6,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle h6 = TextStyle(
    fontFamily: _pixel,
    fontSize: 22,
    height: 1.25,
    letterSpacing: 0.6,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );

  // Paragraphs
  static const TextStyle leading = TextStyle(
    fontFamily: _pixel,
    fontSize: 22,
    height: 1.55,
    letterSpacing: 0.8,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle body = TextStyle(
    fontFamily: _pixel,
    fontSize: 16,
    height: 1.6,
    letterSpacing: 0.8,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle bodySmall = TextStyle(
    fontFamily: _pixel,
    fontSize: 14,
    height: 1.5,
    letterSpacing: 1.0,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );

  // UI labels
  static const TextStyle button = TextStyle(
    fontFamily: _pixel,
    fontSize: 16,
    letterSpacing: 0.8,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle inputLabel = TextStyle(
    fontFamily: _pixel,
    fontSize: 14,
    letterSpacing: 1.0,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle caption = TextStyle(
    fontFamily: _pixel,
    fontSize: 12,
    letterSpacing: 1.2,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle kicker = TextStyle(
    fontFamily: _pixel,
    fontSize: 12,
    height: 1.0,
    letterSpacing: 1.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );

  // ------------------------------------------------------------------
  // 강조 포인트 스타일 (동일 폰트, 크기/자간만 조정)
  // ------------------------------------------------------------------

  /// 화면 대제목, 세션 결과 타이틀 등
  static const TextStyle pixelH1 = TextStyle(
    fontFamily: _pixel,
    fontSize: 48,
    height: 1.05,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle pixelH2 = TextStyle(
    fontFamily: _pixel,
    fontSize: 36,
    height: 1.1,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle pixelH3 = TextStyle(
    fontFamily: _pixel,
    fontSize: 28,
    height: 1.15,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle pixelH4 = TextStyle(
    fontFamily: _pixel,
    fontSize: 22,
    height: 1.2,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );

  /// 타이머 카운트다운, 레벨, XP, 보상 수량 등
  static const TextStyle pixelNumber = TextStyle(
    fontFamily: _pixel,
    fontSize: 56,
    height: 1.0,
    letterSpacing: 0.3,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle pixelNumberSmall = TextStyle(
    fontFamily: _pixel,
    fontSize: 32,
    height: 1.05,
    letterSpacing: 0.5,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );

  /// 버튼/뱃지/짧은 강조 라벨
  static const TextStyle pixelLabel = TextStyle(
    fontFamily: _pixel,
    fontSize: 16,
    height: 1.25,
    letterSpacing: 0.8,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );
  static const TextStyle pixelCaption = TextStyle(
    fontFamily: _pixel,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 1.2,
    fontWeight: FontWeight.normal,
    color: _defaultColor,
  );

  /// Flutter ThemeData.textTheme 구성용 메서드.
  static TextTheme textTheme(SegaColorTokens c) {
    final Color textColor = c.heading;
    final Color bodyColor = c.body;
    final Color subtleColor = c.bodySubtle;
    return TextTheme(
      displayLarge: h1.copyWith(color: textColor),
      displayMedium: h2.copyWith(color: textColor),
      displaySmall: h3.copyWith(color: textColor),
      headlineLarge: h3.copyWith(color: textColor),
      headlineMedium: h4.copyWith(color: textColor),
      headlineSmall: h5.copyWith(color: textColor),
      titleLarge: h5.copyWith(color: textColor),
      titleMedium: h6.copyWith(color: textColor),
      titleSmall: h6.copyWith(fontSize: 18, color: textColor),
      bodyLarge: leading.copyWith(color: bodyColor),
      bodyMedium: body.copyWith(color: bodyColor),
      bodySmall: bodySmall.copyWith(color: bodyColor),
      labelLarge: button.copyWith(color: textColor),
      labelMedium: inputLabel.copyWith(color: textColor),
      labelSmall: caption.copyWith(color: subtleColor),
    );
  }
}

/// 하위호환용. 신규 코드는 [SegaTextStyles] 사용.
@Deprecated('Use SegaTextStyles instead')
class AppTextStyles {
  AppTextStyles._();

  static const TextStyle sectionLabel = TextStyle(
      color: AppColors.textSecondary,
      fontSize: 11,
      fontWeight: FontWeight.bold);
  static const TextStyle title = TextStyle(
      color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold);
  static const TextStyle body =
      TextStyle(color: AppColors.textPrimary, fontSize: 13);
  static const TextStyle caption =
      TextStyle(color: AppColors.textSecondary, fontSize: 9);
}
