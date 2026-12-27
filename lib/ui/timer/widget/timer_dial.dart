import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/timer/goal_target_label.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';
import 'package:moldo/ui/widget/custom_time_text.dart';

/// 원형 게이지, 남은 시간, 목표 달성률.
///
/// 매초 바뀌는 것을 여기에 모아, 화면의 나머지는 단계가 바뀔 때만 다시 만든다.
class TimerDial extends StatelessWidget {
  const TimerDial({
    super.key,
    required this.viewModel,
    required this.statusLabel,
    required this.statusColor,
    required this.progressColors,
  });

  final TimerViewModel viewModel;
  final String statusLabel;
  final Color statusColor;
  final List<Color> progressColors;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: viewModel.secondTicks,
        builder: (context, _) => Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 240,
                  height: 240,
                  child: CustomPaint(
                    painter: CircularTimerPainter(
                      progress: viewModel.phaseProgress,
                      baseColor: c.borderDefault.withValues(alpha: 0.08),
                      progressColors: progressColors,
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      statusLabel,
                      style: SegaTextStyles.caption.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (viewModel.currentPhase == TimerPhase.completed)
                      Text(
                        'timer_ui.status_ready'.tr(),
                        style: SegaTextStyles.pixelH4.copyWith(color: c.body),
                      )
                    else
                      CustomTimeText(time: viewModel.phaseRemaining),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.flag_rounded, size: 14, color: c.brand),
                const SizedBox(width: 4),
                Text(
                  viewModel.effectiveTargetGoalSeconds > 0
                      ? 'timer_ui.goal_achievement_rate'.tr(args: [
                          viewModel.goalAchievement.toStringAsFixed(1),
                        ])
                      : goalTargetLabel(0),
                  style: SegaTextStyles.caption.copyWith(
                    color: c.bodySubtle,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// 원형 타이머 네온 프로그레스 바 페인터
class CircularTimerPainter extends CustomPainter {
  final double progress;
  final Color baseColor;
  final List<Color> progressColors;

  CircularTimerPainter({
    required this.progress,
    required this.baseColor,
    required this.progressColors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 12) / 2;
    const strokeWidth = 6.0;

    // 배경 원형 트랙
    final paintBase = Paint()
      ..color = baseColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, paintBase);

    // 실제 움직이는 프로그레스 원형 아크
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 1. 은은한 발광 효과 (Glow)
    final paintGlow = Paint()
      ..shader = SweepGradient(
        colors: progressColors.map((c) => c.withValues(alpha: 0.15)).toList(),
        startAngle: -3.141592 / 2,
        endAngle: 3 * 3.141592 / 2,
        tileMode: TileMode.clamp,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth + 4.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    canvas.drawArc(
        rect, -3.141592 / 2, 2 * 3.141592 * progress, false, paintGlow);

    // 2. 메인 프로그레스 선
    final paintProgress = Paint()
      ..shader = SweepGradient(
        colors: progressColors,
        startAngle: -3.141592 / 2,
        endAngle: 3 * 3.141592 / 2,
        tileMode: TileMode.clamp,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawArc(
        rect, -3.141592 / 2, 2 * 3.141592 * progress, false, paintProgress);
  }

  @override
  bool shouldRepaint(covariant CircularTimerPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.baseColor != baseColor ||
        oldDelegate.progressColors != progressColors;
  }
}
