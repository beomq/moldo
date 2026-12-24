import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';

/// Sega Design System card.
///
/// - 0px radius (hard rectangle)
/// - 1px solid borderDefault
/// - rainbow ring shadow (brand → secondary → tertiary → quaternary → danger)
/// - background defaults to section derivative
class SegaCard extends StatefulWidget {
  final Widget child;
  final Color? backgroundColor;
  final BoxBorder? border;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double? width;
  final double? height;
  final bool shadow;

  const SegaCard({
    super.key,
    required this.child,
    this.backgroundColor,
    this.border,
    this.padding = const EdgeInsets.all(SegaSpacing.md),
    this.onTap,
    this.width,
    this.height,
    this.shadow = true,
  });

  @override
  State<SegaCard> createState() => _SegaCardState();
}

class _SegaCardState extends State<SegaCard> {
  bool _hover = false;
  bool _pressed = false;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  Widget build(BuildContext context) {
    final bg = widget.backgroundColor ?? _c.neutralPrimaryMedium;

    Widget content = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(
        0,
        widget.onTap != null && _hover ? -4 : 0,
        0,
      ),
      width: widget.width,
      height: widget.height,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SegaSpacing.radiusBase),
        border: widget.border ??
            Border.all(
              color: _c.brightness == Brightness.light
                  ? _c.borderBrand.withValues(alpha: 0.5)
                  : _c.borderDefault.withValues(alpha: 0.5),
              width: SegaSpacing.borderDefault,
            ),
      ),
      foregroundDecoration: BoxDecoration(
        color: _pressed ? Theme.of(context).highlightColor : null,
      ),
      child: Material(type: MaterialType.transparency, child: widget.child),
    );

    if (widget.shadow) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SegaSpacing.radiusBase),
          boxShadow: SegaShadows.softRing(_c),
        ),
        child: content,
      );
    }

    if (widget.onTap != null) {
      content = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: content,
        ),
      );
    }

    return content;
  }
}
