import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 그라디언트 + 로딩 스피너 제출 버튼.
@Deprecated('Use SegaButton from design_system.dart instead')
class GradientButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const GradientButton({
    super.key,
    required this.label,
    this.loading = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        padding: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      onPressed: loading ? null : onPressed,
      child: Ink(
        decoration: BoxDecoration(
          gradient: loading
              ? LinearGradient(colors: [c.neutralQuaternary, c.gray])
              : LinearGradient(
                  colors: [c.brand, c.secondaryBrand],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
          borderRadius: BorderRadius.zero,
        ),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          constraints: const BoxConstraints(minWidth: 100, minHeight: 38),
          child: loading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                        c.heading.withValues(alpha: 0.7)),
                  ),
                )
              : Text(
                  label,
                  style: SegaTextStyles.button.copyWith(color: c.heading),
                ),
        ),
      ),
    );
  }
}
