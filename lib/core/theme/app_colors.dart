import 'package:material_ui/material_ui.dart';

/// Sega Design System 색상 토큰.
///
/// 각 토큰은 라이트/다크 두 값을 가지며, [SegaColorTokens.light] / [SegaColorTokens.dark]
/// 로 접근한다. 직접적인 UI 코드에서는 가능한 [Theme.of] 기반 ColorScheme을 사용하고,
/// 디자인 시스템 특수 색상이 필요할 때만 이 토큰을 참조한다.
class SegaColorTokens {
  final Brightness brightness;

  // Neutral
  final Color neutralPrimarySoft;
  final Color neutralPrimary;
  final Color neutralPrimaryMedium;
  final Color neutralPrimaryStrong;
  final Color neutralSecondarySoft;
  final Color neutralSecondary;
  final Color neutralSecondaryMedium;
  final Color neutralSecondaryStrong;
  final Color neutralTertiarySoft;
  final Color neutralTertiary;
  final Color neutralTertiaryMedium;
  final Color neutralQuaternary;
  final Color quaternaryMedium;
  final Color gray;

  // Brand
  final Color brandSofter;
  final Color brandSoft;
  final Color brand;
  final Color brandMedium;
  final Color brandStrong;

  // Secondary brand
  final Color secondaryBrandSofter;
  final Color secondaryBrandSoft;
  final Color secondaryBrand;
  final Color secondaryBrandMedium;
  final Color secondaryBrandStrong;

  // Tertiary brand
  final Color tertiaryBrandSofter;
  final Color tertiaryBrandSoft;
  final Color tertiaryBrand;
  final Color tertiaryBrandMedium;
  final Color tertiaryBrandStrong;

  // Quaternary brand
  final Color quaternaryBrandSofter;
  final Color quaternaryBrandSoft;
  final Color quaternaryBrand;
  final Color quaternaryBrandMedium;
  final Color quaternaryBrandStrong;

  // Status
  final Color successSoft;
  final Color success;
  final Color successMedium;
  final Color successStrong;
  final Color dangerSoft;
  final Color danger;
  final Color dangerMedium;
  final Color dangerStrong;
  final Color warningSoft;
  final Color warning;
  final Color warningMedium;
  final Color warningStrong;

  // Utility
  final Color dark;
  final Color darkStrong;
  final Color disabled;

  // Accent (same both modes)
  final Color purple;
  final Color sky;
  final Color teal;
  final Color pink;
  final Color cyan;
  final Color fuchsia;
  final Color indigo;
  final Color orange;

  // Text
  final Color white;
  final Color black;
  final Color heading;
  final Color body;
  final Color bodySubtle;

  // Text brand
  final Color fgBrandSubtle;
  final Color fgBrand;
  final Color fgBrandStrong;

  // Text status
  final Color fgSuccess;
  final Color fgSuccessStrong;
  final Color fgDanger;
  final Color fgDangerStrong;
  final Color fgWarningSubtle;
  final Color fgWarning;
  final Color fgDisabled;

  // Text accent
  final Color fgYellow;
  final Color fgInfo;
  final Color fgPurple;
  final Color fgPurpleStrong;
  final Color fgCyan;
  final Color fgIndigo;
  final Color fgPink;
  final Color fgLime;

  // Border
  final Color borderDark;
  final Color borderBuffer;
  final Color borderBufferMedium;
  final Color borderBufferStrong;
  final Color borderMuted;
  final Color borderLightSubtle;
  final Color borderLight;
  final Color borderLightMedium;
  final Color borderDefaultSubtle;
  final Color borderDefault;
  final Color borderDefaultMedium;
  final Color borderDefaultStrong;
  final Color borderSuccessSubtle;
  final Color borderSuccess;
  final Color borderDangerSubtle;
  final Color borderDanger;
  final Color borderWarningSubtle;
  final Color borderWarning;
  final Color borderBrandSubtle;
  final Color borderBrandLight;
  final Color borderBrand;
  final Color borderDarkSubtle;
  final Color borderPurple;
  final Color borderOrange;

  const SegaColorTokens._({
    required this.brightness,
    required this.neutralPrimarySoft,
    required this.neutralPrimary,
    required this.neutralPrimaryMedium,
    required this.neutralPrimaryStrong,
    required this.neutralSecondarySoft,
    required this.neutralSecondary,
    required this.neutralSecondaryMedium,
    required this.neutralSecondaryStrong,
    required this.neutralTertiarySoft,
    required this.neutralTertiary,
    required this.neutralTertiaryMedium,
    required this.neutralQuaternary,
    required this.quaternaryMedium,
    required this.gray,
    required this.brandSofter,
    required this.brandSoft,
    required this.brand,
    required this.brandMedium,
    required this.brandStrong,
    required this.secondaryBrandSofter,
    required this.secondaryBrandSoft,
    required this.secondaryBrand,
    required this.secondaryBrandMedium,
    required this.secondaryBrandStrong,
    required this.tertiaryBrandSofter,
    required this.tertiaryBrandSoft,
    required this.tertiaryBrand,
    required this.tertiaryBrandMedium,
    required this.tertiaryBrandStrong,
    required this.quaternaryBrandSofter,
    required this.quaternaryBrandSoft,
    required this.quaternaryBrand,
    required this.quaternaryBrandMedium,
    required this.quaternaryBrandStrong,
    required this.successSoft,
    required this.success,
    required this.successMedium,
    required this.successStrong,
    required this.dangerSoft,
    required this.danger,
    required this.dangerMedium,
    required this.dangerStrong,
    required this.warningSoft,
    required this.warning,
    required this.warningMedium,
    required this.warningStrong,
    required this.dark,
    required this.darkStrong,
    required this.disabled,
    required this.purple,
    required this.sky,
    required this.teal,
    required this.pink,
    required this.cyan,
    required this.fuchsia,
    required this.indigo,
    required this.orange,
    required this.white,
    required this.black,
    required this.heading,
    required this.body,
    required this.bodySubtle,
    required this.fgBrandSubtle,
    required this.fgBrand,
    required this.fgBrandStrong,
    required this.fgSuccess,
    required this.fgSuccessStrong,
    required this.fgDanger,
    required this.fgDangerStrong,
    required this.fgWarningSubtle,
    required this.fgWarning,
    required this.fgDisabled,
    required this.fgYellow,
    required this.fgInfo,
    required this.fgPurple,
    required this.fgPurpleStrong,
    required this.fgCyan,
    required this.fgIndigo,
    required this.fgPink,
    required this.fgLime,
    required this.borderDark,
    required this.borderBuffer,
    required this.borderBufferMedium,
    required this.borderBufferStrong,
    required this.borderMuted,
    required this.borderLightSubtle,
    required this.borderLight,
    required this.borderLightMedium,
    required this.borderDefaultSubtle,
    required this.borderDefault,
    required this.borderDefaultMedium,
    required this.borderDefaultStrong,
    required this.borderSuccessSubtle,
    required this.borderSuccess,
    required this.borderDangerSubtle,
    required this.borderDanger,
    required this.borderWarningSubtle,
    required this.borderWarning,
    required this.borderBrandSubtle,
    required this.borderBrandLight,
    required this.borderBrand,
    required this.borderDarkSubtle,
    required this.borderPurple,
    required this.borderOrange,
  });

  static const lightTheme = SegaColorTokens._(
    brightness: Brightness.light,
    // Neutral (warm milk ivory / off-white)
    neutralPrimarySoft: Color(0xFFF4F1EA),
    neutralPrimary: Color(0xFFF4F1EA),
    neutralPrimaryMedium: Color(0xFFFAF8F5),
    neutralPrimaryStrong: Color(0xFFECE9E2),
    neutralSecondarySoft: Color(0xFFF9DDD4),
    neutralSecondary: Color(0xFFF9DDD4),
    neutralSecondaryMedium: Color(0xFFF3C4B6),
    neutralSecondaryStrong: Color(0xFFE8A28D),
    neutralTertiarySoft: Color(0xFFEFECE4),
    neutralTertiary: Color(0xFFE8E5DC),
    neutralTertiaryMedium: Color(0xFFDCD9D0),
    neutralQuaternary: Color(0xFFD4CFC4),
    quaternaryMedium: Color(0xFFD4CFC4),
    gray: Color(0xFFA09B8F),
    // Brand (retro warm orange)
    brandSofter: Color(0xFFF9DDD4),
    brandSoft: Color(0xFFE8A28D),
    brand: Color(0xFFC85F3D),
    brandMedium: Color(0xFFD96B4A),
    brandStrong: Color(0xFFA34D30),
    // Secondary brand (lighter apricot)
    secondaryBrandSofter: Color(0xFFFBE9E3),
    secondaryBrandSoft: Color(0xFFF3C4B6),
    secondaryBrand: Color(0xFFE07A5F),
    secondaryBrandMedium: Color(0xFFD96B4A),
    secondaryBrandStrong: Color(0xFFC85F3D),
    // Tertiary brand (deep rust)
    tertiaryBrandSofter: Color(0xFFF9DDD4),
    tertiaryBrandSoft: Color(0xFFD99A84),
    tertiaryBrand: Color(0xFFB05A3C),
    tertiaryBrandMedium: Color(0xFFC26848),
    tertiaryBrandStrong: Color(0xFF8F452E),
    // Quaternary brand (soft blue-grey)
    quaternaryBrandSofter: Color(0xFFE8F0F5),
    quaternaryBrandSoft: Color(0xFFB8CDE0),
    quaternaryBrand: Color(0xFF7AA3BF),
    quaternaryBrandMedium: Color(0xFF5F8AA8),
    quaternaryBrandStrong: Color(0xFF4A708A),
    // Status
    successSoft: Color(0xFFF9DDD4),
    success: Color(0xFF2E6A4F),
    successMedium: Color(0xFF3A7A5F),
    successStrong: Color(0xFF1F4F3A),
    dangerSoft: Color(0xFFFBE8E8),
    danger: Color(0xFFC24B4B),
    dangerMedium: Color(0xFFE08E8E),
    dangerStrong: Color(0xFF9B2E2E),
    warningSoft: Color(0xFFFDF3D7),
    warning: Color(0xFFC79B1E),
    warningMedium: Color(0xFFE0C06A),
    warningStrong: Color(0xFF8A6B12),
    // Utility
    dark: Color(0xFFF4F1EA),
    darkStrong: Color(0xFFEFECE4),
    disabled: Color(0xFFE8E5DC),
    // Accent (light mode = orange-forward)
    purple: Color(0xFFC85F3D),
    sky: Color(0xFF7AA3BF),
    teal: Color(0xFF5C9A7A),
    pink: Color(0xFFBF5C8A),
    cyan: Color(0xFF5C8A9A),
    fuchsia: Color(0xFFC85F3D),
    indigo: Color(0xFF5C6ABF),
    orange: Color(0xFFC85F3D),
    // Text
    white: Color(0xFFFFFFFF),
    black: Color(0xFF1F2022),
    heading: Color(0xFF1F2022),
    body: Color(0xFF4A4A4A),
    bodySubtle: Color(0xFF7A7A7A),
    // Text brand
    fgBrandSubtle: Color(0xFFE8A28D),
    fgBrand: Color(0xFFC85F3D),
    fgBrandStrong: Color(0xFFA34D30),
    // Text status
    fgSuccess: Color(0xFF2E6A4F),
    fgSuccessStrong: Color(0xFF1F4F3A),
    fgDanger: Color(0xFFC24B4B),
    fgDangerStrong: Color(0xFF9B2E2E),
    fgWarningSubtle: Color(0xFFC79B1E),
    fgWarning: Color(0xFF8A6B12),
    fgDisabled: Color(0xFFA09B8F),
    // Text accent
    fgYellow: Color(0xFFC79B1E),
    fgInfo: Color(0xFF7AA3BF),
    fgPurple: Color(0xFFC85F3D),
    fgPurpleStrong: Color(0xFFA34D30),
    fgCyan: Color(0xFF5C8A9A),
    fgIndigo: Color(0xFF5C6ABF),
    fgPink: Color(0xFFBF5C8A),
    fgLime: Color(0xFF5C9A7A),
    // Border
    borderDark: Color(0xFF1F2022),
    borderBuffer: Color(0xFFFAF8F5),
    borderBufferMedium: Color(0xFFF4F1EA),
    borderBufferStrong: Color(0xFFEFECE4),
    borderMuted: Color(0xFFE8E5DC),
    borderLightSubtle: Color(0xFFE8E5DC),
    borderLight: Color(0xFFDCD9D0),
    borderLightMedium: Color(0xFFD4CFC4),
    borderDefaultSubtle: Color(0xFFD4CFC4),
    borderDefault: Color(0xFF1F2022),
    borderDefaultMedium: Color(0xFF4A4A4A),
    borderDefaultStrong: Color(0xFF7A7A7A),
    borderSuccessSubtle: Color(0xFFD4E8DE),
    borderSuccess: Color(0xFF2E6A4F),
    borderDangerSubtle: Color(0xFFF5D5D5),
    borderDanger: Color(0xFFC24B4B),
    borderWarningSubtle: Color(0xFFFDF3D7),
    borderWarning: Color(0xFFC79B1E),
    borderBrandSubtle: Color(0xFFF9DDD4),
    borderBrandLight: Color(0xFFE8A28D),
    borderBrand: Color(0xFFC85F3D),
    borderDarkSubtle: Color(0xFFDCD9D0),
    borderPurple: Color(0xFFC85F3D),
    borderOrange: Color(0xFFC85F3D),
  );

  static const darkTheme = SegaColorTokens._(
    brightness: Brightness.dark,
    // Neutral (charcoal, eye-friendly dark)
    neutralPrimarySoft: Color(0xFF1A191E),
    neutralPrimary: Color(0xFF1A191E),
    neutralPrimaryMedium: Color(0xFF23222A),
    neutralPrimaryStrong: Color(0xFF2C2B36),
    neutralSecondarySoft: Color(0xFF1A191E),
    neutralSecondary: Color(0xFF23222A),
    neutralSecondaryMedium: Color(0xFF2C2B36),
    neutralSecondaryStrong: Color(0xFF35333D),
    neutralTertiarySoft: Color(0xFF23222A),
    neutralTertiary: Color(0xFF2C2B36),
    neutralTertiaryMedium: Color(0xFF35333D),
    neutralQuaternary: Color(0xFF3E3C48),
    quaternaryMedium: Color(0xFF4A4856),
    gray: Color(0xFF9F9BA6),
    // Brand (muted purple)
    brandSofter: Color(0xFF2E283D),
    brandSoft: Color(0xFF3C3552),
    brand: Color(0xFF72679A),
    brandMedium: Color(0xFF8A80A6),
    brandStrong: Color(0xFF5F557F),
    // Secondary brand (muted purple tints)
    secondaryBrandSofter: Color(0xFF2E283D),
    secondaryBrandSoft: Color(0xFF3C3552),
    secondaryBrand: Color(0xFF8A80A6),
    secondaryBrandMedium: Color(0xFF72679A),
    secondaryBrandStrong: Color(0xFF5F557F),
    // Tertiary brand (soft mint, desaturated)
    tertiaryBrandSofter: Color(0xFF1A2A24),
    tertiaryBrandSoft: Color(0xFF264038),
    tertiaryBrand: Color(0xFF7EBFA5),
    tertiaryBrandMedium: Color(0xFF6A9E89),
    tertiaryBrandStrong: Color(0xFF527A6A),
    // Quaternary brand (soft blue)
    quaternaryBrandSofter: Color(0xFF1C2638),
    quaternaryBrandSoft: Color(0xFF2A3C55),
    quaternaryBrand: Color(0xFF8FAFD3),
    quaternaryBrandMedium: Color(0xFF7694B8),
    quaternaryBrandStrong: Color(0xFF5E7899),
    // Status
    successSoft: Color(0xFF1A2A24),
    success: Color(0xFF7EBFA5),
    successMedium: Color(0xFF264038),
    successStrong: Color(0xFF7EBFA5),
    dangerSoft: Color(0xFF3A1E1E),
    danger: Color(0xFFE08E8E),
    dangerMedium: Color(0xFF6B2B2B),
    dangerStrong: Color(0xFFE08E8E),
    warningSoft: Color(0xFF3A3420),
    warning: Color(0xFFE0C06A),
    warningMedium: Color(0xFF6B5A2E),
    warningStrong: Color(0xFFE0C06A),
    // Utility
    dark: Color(0xFF1A191E),
    darkStrong: Color(0xFF2C2B36),
    disabled: Color(0xFF2C2B36),
    // Accent
    purple: Color(0xFF72679A),
    sky: Color(0xFF8FAFD3),
    teal: Color(0xFF7EBFA5),
    pink: Color(0xFFD494B8),
    cyan: Color(0xFF7EB8C9),
    fuchsia: Color(0xFFB07EB8),
    indigo: Color(0xFF72679A),
    orange: Color(0xFFD4A57A),
    // Text
    white: Color(0xFFFFFFFF),
    black: Color(0xFF1A191E),
    heading: Color(0xFFE3E1E6),
    body: Color(0xFFD8D6DD),
    bodySubtle: Color(0xFF9F9BA6),
    // Text brand
    fgBrandSubtle: Color(0xFF5F557F),
    fgBrand: Color(0xFF72679A),
    fgBrandStrong: Color(0xFFA8A0BC),
    // Text status
    fgSuccess: Color(0xFF7EBFA5),
    fgSuccessStrong: Color(0xFFA8D4C4),
    fgDanger: Color(0xFFE08E8E),
    fgDangerStrong: Color(0xFFF0BFBF),
    fgWarningSubtle: Color(0xFFE0C06A),
    fgWarning: Color(0xFFF0E0A8),
    fgDisabled: Color(0xFF9F9BA6),
    // Text accent
    fgYellow: Color(0xFFE0C06A),
    fgInfo: Color(0xFF8FAFD3),
    fgPurple: Color(0xFFA8A0BC),
    fgPurpleStrong: Color(0xFFE3E1E6),
    fgCyan: Color(0xFF7EB8C9),
    fgIndigo: Color(0xFF72679A),
    fgPink: Color(0xFFD494B8),
    fgLime: Color(0xFF7EBFA5),
    // Border (muted purple / charcoal)
    borderDark: Color(0xFF2C2B36),
    borderBuffer: Color(0xFF1A191E),
    borderBufferMedium: Color(0xFF23222A),
    borderBufferStrong: Color(0xFF2C2B36),
    borderMuted: Color(0xFF23222A),
    borderLightSubtle: Color(0xFF23222A),
    borderLight: Color(0xFF2C2B36),
    borderLightMedium: Color(0xFF35333D),
    borderDefaultSubtle: Color(0xFF2C2B36),
    borderDefault: Color(0xFF72679A),
    borderDefaultMedium: Color(0xFF5F557F),
    borderDefaultStrong: Color(0xFF4A415F),
    borderSuccessSubtle: Color(0xFF1A2A24),
    borderSuccess: Color(0xFF7EBFA5),
    borderDangerSubtle: Color(0xFF3A1E1E),
    borderDanger: Color(0xFFE08E8E),
    borderWarningSubtle: Color(0xFF3A3420),
    borderWarning: Color(0xFFE0C06A),
    borderBrandSubtle: Color(0xFF3C3552),
    borderBrandLight: Color(0xFF72679A),
    borderBrand: Color(0xFF8A80A6),
    borderDarkSubtle: Color(0xFF2C2B36),
    borderPurple: Color(0xFF72679A),
    borderOrange: Color(0xFFD4A57A),
  );

  /// 현재 brightness에 맞는 토큰 세트를 반환한다.
  static SegaColorTokens forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? darkTheme : lightTheme;
}

/// 하위호환 및 빠른 참조용으로 이전 [AppColors] 이름을 유지한다.
///
/// 신규 코드는 [SegaColorTokens]나 ThemeData 기반 ColorScheme 사용을 권장한다.
@Deprecated('Use SegaColorTokens instead')
class AppColors {
  AppColors._();

  static const Color surface = Color(0xFF16162A);
  static const Color background = Color(0xFF0F0F1A);
  static const Color surfaceVariant = Color(0xFF22223B);
  static const Color primary = Color(0xFF8E75FF);
  static const Color primaryLight = Color(0xFFA594FF);
  static const Color secondary = Colors.cyanAccent;
  static const Color accent = Color(0xFFFF5A36);
  static const Color success = Colors.greenAccent;
  static const Color error = Colors.redAccent;
  static const Color warning = Colors.amber;
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Colors.grey;
  static const List<Color> primaryGradient = [primary, Colors.cyanAccent];
}
