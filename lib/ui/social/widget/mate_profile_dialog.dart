import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

class MateProfileDialog extends StatelessWidget {
  final MateStatus mate;

  const MateProfileDialog({super.key, required this.mate});

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    // 주간 총 집중 시간 계산
    final totalWeeklyMinutes =
        mate.weeklyGardenData.fold<int>(0, (sum, val) => sum + (val * 40));

    return SegaDialog(
      title: mate.nickname,
      kicker: mate.category,
      showCloseButton: true,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 프로필 기본 정보 영역
          Row(
            children: [
              Hero(
                tag: 'avatar_${mate.uid}_feed',
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: c.neutralPrimaryStrong,
                  backgroundImage: mate.profileUrl != null
                      ? NetworkImage(mate.profileUrl!)
                      : null,
                  child: mate.profileUrl == null
                      ? Text(
                          mate.nickname.substring(0, 1),
                          style: SegaTextStyles.h6.copyWith(color: c.heading),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mate.focusSubject.isNotEmpty
                          ? mate.focusSubject
                          : '열심히 준비 중..',
                      style: SegaTextStyles.bodySmall.copyWith(color: c.body),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.bolt_rounded,
                            color: c.tertiaryBrandStrong, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          '오늘 몰두 점수: ${mate.todayFocusMinutes * (mate.reactionCount % 3 + 3)} P',
                          style: SegaTextStyles.caption.copyWith(
                            color: c.tertiaryBrandStrong,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 한 줄 각오 메시지 박스
          if (mate.statusMessage.isNotEmpty)
            SegaCard(
              backgroundColor: c.neutralPrimarySoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                '💬 "${mate.statusMessage}"',
                style: SegaTextStyles.bodySmall.copyWith(
                  color: c.body,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (mate.statusMessage.isNotEmpty) const SizedBox(height: 20),

          // 2. 미니 몰두 정원 잔디밭 (Weekly Garden Grid)
          Text(
            '최근 7일 몰두 정원',
            style: SegaTextStyles.bodySmall.copyWith(
              color: c.heading,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          SegaCard(
            backgroundColor: c.neutralPrimarySoft,
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(7, (index) {
                final intensity = mate.weeklyGardenData[index];
                final date = DateTime.now().subtract(Duration(days: 6 - index));
                final dateLabel = '${date.month}/${date.day}';

                Color grassColor = c.neutralPrimaryMedium;
                if (intensity > 0) {
                  grassColor = Color.lerp(
                    c.brandSofter,
                    c.brand,
                    intensity / 4,
                  )!;
                }

                return Column(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: grassColor,
                        border: Border.all(
                          color: intensity > 0
                              ? c.success.withValues(alpha: 0.5)
                              : c.borderDefault.withValues(alpha: 0.5),
                          width:
                              intensity > 0 ? 1.5 : SegaSpacing.borderDefault,
                        ),
                      ),
                      child: Center(
                        child: intensity > 0
                            ? const Text('🌱', style: TextStyle(fontSize: 12))
                            : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dateLabel,
                      style:
                          SegaTextStyles.caption.copyWith(color: c.bodySubtle),
                    ),
                  ],
                );
              }),
            ),
          ),
          const SizedBox(height: 20),

          // 3. 주간 몰두 통계 차트 (Weekly Bar Chart)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '주간 몰두 분석',
                style: SegaTextStyles.bodySmall.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '총 $totalWeeklyMinutes분',
                style: SegaTextStyles.bodySmall.copyWith(
                  color: c.tertiaryBrandStrong,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegaCard(
            backgroundColor: c.neutralPrimarySoft,
            padding: const EdgeInsets.only(top: 16, right: 16, left: 4),
            child: SizedBox(
              height: 140,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: 200,
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      tooltipBgColor: c.neutralPrimary,
                      tooltipBorder: BorderSide(
                        color: c.borderDefault.withValues(alpha: 0.5),
                        width: SegaSpacing.borderDefault,
                      ),
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        return BarTooltipItem(
                          '${rod.toY.toInt()}분',
                          SegaTextStyles.caption.copyWith(
                            color: c.tertiaryBrandStrong,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (double value, TitleMeta meta) {
                          final date = DateTime.now()
                              .subtract(Duration(days: 6 - value.toInt()));
                          final weekdays = ['월', '화', '수', '목', '금', '토', '일'];
                          final dayName = weekdays[date.weekday - 1];
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              dayName,
                              style: SegaTextStyles.caption
                                  .copyWith(color: c.bodySubtle),
                            ),
                          );
                        },
                        reservedSize: 22,
                      ),
                    ),
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(show: false),
                  barGroups: List.generate(7, (index) {
                    final double studyMinutes =
                        (mate.weeklyGardenData[index] * 40).toDouble();
                    return BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                          toY: studyMinutes == 0 ? 5 : studyMinutes,
                          gradient: LinearGradient(
                            colors: [c.brand, c.tertiaryBrandStrong],
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                          ),
                          width: 12,
                          borderRadius: BorderRadius.zero,
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 확인 닫기 버튼
          SegaButton(
            label: '확인',
            variant: SegaButtonVariant.brand,
            fullWidth: true,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}
