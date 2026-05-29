import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 다이얼로그/폼의 회색 11px bold 섹션 제목.
class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) =>
      Text(text, style: AppTextStyles.sectionLabel);
}
