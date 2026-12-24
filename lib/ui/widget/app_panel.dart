import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';

/// surface 배경 + 0px radius + 옅은 본래 볼더 컨테이너 (카드/패널 공통 껍데기).
class AppPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AppPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(SegaSpacing.sm),
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.neutralPrimaryStrong,
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: c.borderDefault.withValues(alpha: 0.5),
          width: SegaSpacing.borderDefault,
        ),
      ),
      child: child,
    );
  }
}
