import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// Sega Design System 기반 Material ThemeData 팩토리.
class SegaAppTheme {
  SegaAppTheme._();

  static ThemeData light() => _buildTheme(SegaColorTokens.lightTheme);
  static ThemeData dark() => _buildTheme(SegaColorTokens.darkTheme);

  static ThemeData _buildTheme(SegaColorTokens c) {
    final colorScheme = ColorScheme(
      brightness: c.brightness,
      primary: c.brand,
      onPrimary: c.white,
      secondary: c.secondaryBrand,
      onSecondary: c.white,
      tertiary: c.tertiaryBrand,
      onTertiary: c.black,
      error: c.danger,
      onError: c.white,
      surface: c.neutralPrimary,
      onSurface: c.heading,
      surfaceContainerHighest: c.neutralPrimaryMedium,
      outline: c.borderDefault,
      shadow: c.dark,
    );

    final textTheme = SegaTextStyles.textTheme(c);

    return ThemeData(
      useMaterial3: true,
      brightness: c.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.dark,
      canvasColor: c.neutralPrimary,
      fontFamily: 'NeoDunggeunmoPro',
      textTheme: textTheme,
      // AppBar
      appBarTheme: AppBarTheme(
        backgroundColor: c.dark,
        foregroundColor: c.heading,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: SegaTextStyles.pixelH4.copyWith(color: c.heading),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: c.brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: c.brightness,
        ),
      ),
      // ElevatedButton — Sega chunky pill로 재정의할 것이므로 기본값은 최소한만.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          foregroundColor: c.fgBrand,
          backgroundColor: c.neutralPrimaryMedium,
          elevation: 0,
          textStyle: textTheme.labelLarge,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(9999)),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.fgBrand,
          textStyle: textTheme.labelLarge,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(9999)),
          ),
        ),
      ),
      // Input
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.neutralPrimarySoft,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: c.borderDefault.withValues(alpha: 0.5),
            width: SegaSpacing.borderEmphasis,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: c.borderDefault.withValues(alpha: 0.5),
            width: SegaSpacing.borderEmphasis,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: c.borderBrand,
            width: SegaSpacing.borderEmphasis,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: c.borderDanger,
            width: SegaSpacing.borderEmphasis,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: c.borderDanger,
            width: SegaSpacing.borderEmphasis,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
            color: c.borderLight,
            width: SegaSpacing.borderEmphasis,
          ),
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: c.bodySubtle),
        labelStyle: textTheme.labelMedium?.copyWith(color: c.heading),
        helperStyle: textTheme.bodySmall?.copyWith(color: c.bodySubtle),
        errorStyle: textTheme.bodySmall?.copyWith(color: c.fgDanger),
      ),
      // Card
      cardTheme: CardThemeData(
        color: c.neutralPrimaryMedium,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: c.borderDefault, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      // Dialog
      dialogTheme: DialogThemeData(
        backgroundColor: c.neutralPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: c.borderDefault, width: 2),
        ),
        titleTextStyle: textTheme.headlineSmall?.copyWith(color: c.heading),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: c.body),
      ),
      // BottomNavigationBar
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: c.neutralPrimaryStrong,
        selectedItemColor: c.brandMedium,
        unselectedItemColor: c.bodySubtle,
        selectedLabelStyle:
            textTheme.labelSmall?.copyWith(fontWeight: FontWeight.normal),
        unselectedLabelStyle: textTheme.labelSmall,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      // Switch
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.brand;
          return c.neutralQuaternary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.brandSoft;
          return c.neutralSecondaryMedium;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      // Divider
      dividerTheme: DividerThemeData(
        color: c.borderDefault,
        thickness: 1,
        space: 1,
      ),
      // ProgressIndicator
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.brand,
        linearTrackColor: c.neutralSecondaryMedium,
      ),
      // Chip
      chipTheme: ChipThemeData(
        backgroundColor: c.neutralPrimaryMedium,
        disabledColor: c.disabled,
        selectedColor: c.brandSofter,
        secondarySelectedColor: c.secondaryBrandSofter,
        labelStyle: textTheme.labelMedium?.copyWith(color: c.heading),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: c.heading),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        side: BorderSide(color: c.borderDefault, width: 1),
      ),
      // Icon
      iconTheme: IconThemeData(color: c.heading, size: 24),
      primaryIconTheme: IconThemeData(color: c.heading, size: 24),
      // FloatingActionButton
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.brand,
        foregroundColor: c.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(9999)),
        ),
      ),
      // SnackBar
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.neutralPrimaryStrong,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: c.heading),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        behavior: SnackBarBehavior.floating,
      ),
      // Tooltip
      tooltipTheme: TooltipThemeData(
        textStyle: textTheme.bodySmall?.copyWith(color: c.heading),
        decoration: BoxDecoration(
          color: c.dark,
          border: Border.all(color: c.borderDefault, width: 1),
        ),
      ),
      // VisualDensity
      visualDensity: VisualDensity.standard,
      // 탭바와 아이콘 버튼은 splashColor를 따르지 않으므로 물결 자체를 끄고,
      // 누르는 동안의 옅은 색으로만 반응을 보여 준다.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: c.heading.withValues(alpha: 0.08),
    );
  }
}
