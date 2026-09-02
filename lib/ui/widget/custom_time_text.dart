import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 타이머 메인 디스플레이용 시간 텍스트.
///
/// Sega Design System: 픽셀 숫자 + 부드러운 단색.
class CustomTimeText extends StatelessWidget {
  final Duration time;

  const CustomTimeText({
    Key? key,
    required this.time,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final String formattedTime = time.inHours > 0
        ? '${time.inHours.toString().padLeft(2, '0')}:${time.inMinutes.remainder(60).toString().padLeft(2, '0')}:${time.inSeconds.remainder(60).toString().padLeft(2, '0')}'
        : '${time.inMinutes.remainder(60).toString().padLeft(2, '0')}:${time.inSeconds.remainder(60).toString().padLeft(2, '0')}';

    return Text(
      formattedTime,
      style: SegaTextStyles.pixelNumber.copyWith(
        color: c.heading,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
