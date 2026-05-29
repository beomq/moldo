import 'package:flutter/material.dart';

/// 앱 전역 색상 토큰. 새 코드는 리터럴 대신 이 토큰을 사용한다.
class AppColors {
  AppColors._();

  // 배경 / 표면
  static const Color surface = Color(0xFF16162A);
  static const Color background = Color(0xFF0F0F1A);
  static const Color surfaceVariant = Color(0xFF22223B);

  // 브랜드
  static const Color primary = Color(0xFF8E75FF);
  static const Color primaryLight = Color(0xFFA594FF);
  static const Color secondary = Colors.cyanAccent;
  static const Color accent = Color(0xFFFF5A36);

  // 상태
  static const Color success = Colors.greenAccent;
  static const Color error = Colors.redAccent;
  static const Color warning = Colors.amber;

  // 텍스트
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Colors.grey;

  // 그라디언트
  static const List<Color> primaryGradient = [primary, Colors.cyanAccent];
}
