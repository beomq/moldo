import 'package:moldo/ui/widget/display_labels.dart';
import 'package:moldo/ui/social/sample_labels.dart';
import 'package:easy_localization/easy_localization.dart';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/ui/my_page/widget/avatar_preview.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

class MateProfileDialog extends StatelessWidget {
  final MateStatus mate;

  const MateProfileDialog({super.key, required this.mate});

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final now = DateTime.now();
    final mate = this.mate.asOf(now);
    final weeklyMinutes = mate.weeklyFocusMinutes;
    final today = now.toIso8601String().substring(0, 10);

    return SegaDialog(
      title: sampleLabel(mate.uid, mate.nickname),
      kicker: categoryLabel(mate.category),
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
                child: StoneAvatar(
                  level: mate.avatarLevel,
                  equipped: mate.equippedAvatar,
                  size: 56,
                  backgroundColor: c.neutralPrimaryStrong,
                  borderColor: c.borderDefault,
                  semanticLabel: 'profile.avatar'.tr(
                      args: [sampleLabel(mate.uid, mate.nickname).toString()]),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sampleLabel(mate.uid, mate.focusSubject).isNotEmpty
                          ? sampleLabel(mate.uid, mate.focusSubject)
                          : 'member.ready'.tr(),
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
                          'member.score'.tr(
                              args: [mate.focusMinutesOn(today).toString()]),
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
          if (sampleLabel(mate.uid, mate.statusMessage).isNotEmpty)
            SegaCard(
              backgroundColor: c.neutralPrimarySoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                '💬 "${sampleLabel(mate.uid, mate.statusMessage)}"',
                style: SegaTextStyles.bodySmall.copyWith(
                  color: c.body,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (sampleLabel(mate.uid, mate.statusMessage).isNotEmpty)
            const SizedBox(height: 20),

          // 2. 미니 몰두 정원 잔디밭 (Weekly Garden Grid)
          Text(
            'member.recent'.tr(),
            style: SegaTextStyles.bodySmall.copyWith(
              color: c.heading,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          SegaCard(
            backgroundColor: c.neutralPrimarySoft,
            padding: const EdgeInsets.all(12),
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              runSpacing: SegaSpacing.sm,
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

          // 3. 주간 몰두 통계 차트 (Weekly Bar Chart)
          if (weeklyMinutes != null) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'member.week'.tr(),
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'member.total'.tr(args: [
                    weeklyMinutes
                        .fold(0, (sum, value) => sum + value)
                        .toString()
                  ]),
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
                    maxY: weeklyMinutes.fold(200, max).toDouble(),
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => c.neutralPrimary,
                        tooltipBorder: BorderSide(
                          color: c.borderDefault.withValues(alpha: 0.5),
                          width: SegaSpacing.borderDefault,
                        ),
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          return BarTooltipItem(
                            'input.minutes_format'
                                .tr(args: [rod.toY.toInt().toString()]),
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
                            final weekdays = [
                              'days.mon'.tr(),
                              'days.tue'.tr(),
                              'days.wed'.tr(),
                              'days.thu'.tr(),
                              'days.fri'.tr(),
                              'days.sat'.tr(),
                              'days.sun'.tr()
                            ];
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
                          weeklyMinutes[index].toDouble();
                      return BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: studyMinutes,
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
          ],
          const SizedBox(height: 20),

          // 확인 닫기 버튼
          SegaButton(
            label: 'common.confirm'.tr(),
            variant: SegaButtonVariant.brand,
            fullWidth: true,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}
