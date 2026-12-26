import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 선택형 칩. 카테고리·요일·목표·벌금 등 토글 칩에 공통 사용.
/// Sega Design System 스타일: 0px radius, 2px 테두리, NeoDunggeunmo.
class AppChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;
  final Color? backgroundColor;

  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final color = accentColor ?? c.tertiaryBrand;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.zero,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: backgroundColor ??
                (selected
                    ? color.withValues(alpha: 0.15)
                    : c.neutralPrimaryMedium),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: selected ? color : c.borderDefault.withValues(alpha: 0.5),
              width: selected ? 2 : 1,
            ),
          ),
          child: Text(
            label,
            style: SegaTextStyles.caption.copyWith(
              color: selected ? color : c.body,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }
}
