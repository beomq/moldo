import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';

/// 반복 텍스트 스타일 토큰.
class AppTextStyles {
  AppTextStyles._();

  static const TextStyle sectionLabel = TextStyle(
      color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.bold);
  static const TextStyle title = TextStyle(
      color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold);
  static const TextStyle body =
      TextStyle(color: AppColors.textPrimary, fontSize: 13);
  static const TextStyle caption =
      TextStyle(color: AppColors.textSecondary, fontSize: 9);
}
