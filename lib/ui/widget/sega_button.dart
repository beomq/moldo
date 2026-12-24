import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';

/// Sega Design System chunky pill button.
///
/// - pill shape (radius 9999)
/// - 6px solid border
/// - 8px solid offset block shadow
/// - press effect: body shifts 8px down, shadow collapses on hover/tap
enum SegaButtonVariant {
  brand,
  secondary,
  tertiary,
  quaternary,
  success,
  danger,
  warning,
  dark,
  ghost,
}

enum SegaButtonSize { xs, sm, base, lg, xl }

class SegaButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final SegaButtonVariant variant;
  final SegaButtonSize size;
  final Widget? icon;
  final bool fullWidth;

  const SegaButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = SegaButtonVariant.brand,
    this.size = SegaButtonSize.base,
    this.icon,
    this.fullWidth = false,
  });

  @override
  State<SegaButton> createState() => _SegaButtonState();
}

class _SegaButtonState extends State<SegaButton> {
  bool _pressed = false;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  ({Color bg, Color border, Color text, Color shadow}) _colors() {
    final c = _c;
    switch (widget.variant) {
      case SegaButtonVariant.brand:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.borderBrandSubtle,
          text: c.fgBrand,
          shadow: c.brand,
        );
      case SegaButtonVariant.secondary:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.secondaryBrandSoft,
          text: c.fgPurpleStrong,
          shadow: c.secondaryBrand,
        );
      case SegaButtonVariant.tertiary:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.tertiaryBrandSoft,
          text: c.heading,
          shadow: c.tertiaryBrandStrong,
        );
      case SegaButtonVariant.quaternary:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.quaternaryBrandSoft,
          text: c.heading,
          shadow: c.quaternaryBrandStrong,
        );
      case SegaButtonVariant.success:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.successMedium,
          text: c.fgSuccessStrong,
          shadow: c.success,
        );
      case SegaButtonVariant.danger:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.dangerMedium,
          text: c.fgDangerStrong,
          shadow: c.danger,
        );
      case SegaButtonVariant.warning:
        return (
          bg: c.neutralPrimaryMedium,
          border: c.warningMedium,
          text: c.fgWarning,
          shadow: c.warning,
        );
      case SegaButtonVariant.dark:
        final isLight = c.brightness == Brightness.light;
        return (
          bg: isLight ? c.neutralPrimaryMedium : c.neutralPrimaryStrong,
          border: c.borderDefault,
          text: c.heading,
          shadow: c.borderDefault.withValues(alpha: 0.4),
        );
      case SegaButtonVariant.ghost:
        return (
          bg: Colors.transparent,
          border: Colors.transparent,
          text: c.heading,
          shadow: Colors.transparent,
        );
    }
  }

  ({double fontSize, double hPadding, double vPadding}) _dimensions() {
    // 모바일에서 overflow를 방지하기 위해 em 기반보다 더 조밀한 값 사용
    switch (widget.size) {
      case SegaButtonSize.xs:
        return (fontSize: 12, hPadding: 12, vPadding: 6);
      case SegaButtonSize.sm:
        return (fontSize: 13, hPadding: 16, vPadding: 8);
      case SegaButtonSize.base:
        return (fontSize: 15, hPadding: 20, vPadding: 10);
      case SegaButtonSize.lg:
        return (fontSize: 16, hPadding: 24, vPadding: 12);
      case SegaButtonSize.xl:
        return (fontSize: 18, hPadding: 28, vPadding: 14);
    }
  }

  void _handleTapDown(TapDownDetails _) {
    if (widget.onPressed == null) return;
    setState(() => _pressed = true);
  }

  void _handleTapUp(TapUpDetails _) {
    if (widget.onPressed == null) return;
    setState(() => _pressed = false);
    widget.onPressed!();
  }

  void _handleTapCancel() {
    if (widget.onPressed == null) return;
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors();
    final dim = _dimensions();
    final disabled = widget.onPressed == null;
    final isGhost = widget.variant == SegaButtonVariant.ghost;

    final labelWidget = Flexible(
      child: Text(
        widget.label,
        style: TextStyle(
          fontFamily: 'NeoDunggeunmoPro',
          fontSize: dim.fontSize,
          letterSpacing: 0.8,
          color: disabled ? _c.fgDisabled : colors.text,
          height: 1.0,
        ),
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        textAlign: TextAlign.center,
      ),
    );

    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          IconTheme(
            data: IconThemeData(color: colors.text, size: dim.fontSize),
            child: widget.icon!,
          ),
          SizedBox(width: dim.fontSize * 0.4),
        ],
        labelWidget,
      ],
    );

    if (widget.fullWidth) {
      content = SizedBox(width: double.infinity, child: content);
    }

    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(
        0,
        disabled || isGhost
            ? 0
            : (_pressed ? SegaSpacing.buttonPressOffset : 0),
        0,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: dim.hPadding,
        vertical: dim.vPadding,
      ),
      decoration: BoxDecoration(
        color: disabled ? _c.disabled : colors.bg,
        borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
        border: Border.all(
          color: disabled ? _c.borderLight : colors.border,
          width: SegaSpacing.borderButton,
        ),
      ),
      child: content,
    );

    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
          boxShadow: disabled || isGhost || _pressed
              ? null
              : SegaShadows.buttonBlock(_c, colors.shadow),
        ),
        child: body,
      ),
    );
  }
}
