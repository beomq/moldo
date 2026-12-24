import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 다이얼로그/폼의 회색 섹션 제목.
class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Text(
      text,
      style: SegaTextStyles.caption.copyWith(
        color: c.bodySubtle,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}
