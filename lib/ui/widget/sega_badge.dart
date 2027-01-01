import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';

enum SegaBadgeVariant {
  brand,
  secondary,
  tertiary,
  quaternary,
  alternative,
  gray,
  danger,
  success,
  warning,
  dark,
}

enum SegaBadgeSize { defaultSize, large }

class SegaBadge extends StatelessWidget {
  final String label;
  final SegaBadgeVariant variant;
  final SegaBadgeSize size;
  final bool pill;
  final Widget? icon;

  const SegaBadge({
    super.key,
    required this.label,
    this.variant = SegaBadgeVariant.brand,
    this.size = SegaBadgeSize.defaultSize,
    this.pill = false,
    this.icon,
  });

  ({Color bg, Color border, Color text}) _colors(SegaColorTokens tokens) {
    final c = tokens;
    switch (variant) {
      case SegaBadgeVariant.brand:
        return (
          bg: c.brandSofter,
          border: c.borderBrand,
          text: c.fgBrandStrong
        );
      case SegaBadgeVariant.secondary:
        return (
          bg: c.secondaryBrandSofter,
          border: c.borderPurple,
          text: c.fgPurpleStrong
        );
      case SegaBadgeVariant.tertiary:
        return (
          bg: c.neutralPrimarySoft,
          border: c.tertiaryBrandStrong,
          text: c.heading
        );
      case SegaBadgeVariant.quaternary:
        return (
          bg: c.quaternaryBrandSofter,
          border: c.quaternaryBrandStrong,
          text: c.heading
        );
      case SegaBadgeVariant.alternative:
        return (
          bg: c.neutralPrimarySoft,
          border: c.borderDefault,
          text: c.heading
        );
      case SegaBadgeVariant.gray:
        return (
          bg: c.neutralSecondaryMedium,
          border: c.borderDefault,
          text: c.heading
        );
      case SegaBadgeVariant.danger:
        return (
          bg: c.dangerSoft,
          border: c.borderDanger,
          text: c.fgDangerStrong
        );
      case SegaBadgeVariant.success:
        return (
          bg: c.neutralPrimarySoft,
          border: c.borderSuccess,
          text: c.fgSuccessStrong
        );
      case SegaBadgeVariant.warning:
        return (bg: c.warningSoft, border: c.borderWarning, text: c.fgWarning);
      case SegaBadgeVariant.dark:
        return (bg: c.dark, border: c.borderDark, text: c.white);
    }
  }

  ({double fontSize, double hPadding, double vPadding, double iconSize})
      _dimensions() {
    switch (size) {
      case SegaBadgeSize.defaultSize:
        return (fontSize: 14, hPadding: 8, vPadding: 2, iconSize: 14);
      case SegaBadgeSize.large:
        return (fontSize: 16, hPadding: 10, vPadding: 4, iconSize: 16);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final colors = _colors(c);
    final dim = _dimensions();

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dim.hPadding,
        vertical: dim.vPadding,
      ),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(
          pill ? SegaSpacing.radiusFull : SegaSpacing.radiusBase,
        ),
        border: Border.all(
          color: colors.border,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            IconTheme(
              data: IconThemeData(color: colors.text, size: dim.iconSize),
              child: icon!,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label.toUpperCase(),
              style: TextStyle(
                fontFamily: 'NeoDunggeunmoPro',
                fontSize: dim.fontSize,
                letterSpacing: 1.0,
                color: colors.text,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
