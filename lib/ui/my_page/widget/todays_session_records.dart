import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/unfinished_session_record.dart';
import 'package:moldo/ui/widget/sega_card.dart';

class TodaysSessionRecords extends StatelessWidget {
  const TodaysSessionRecords({
    super.key,
    required this.unfinished,
    required this.settled,
  });

  final UnfinishedSessionRecord? unfinished;
  final List<SettledSessionSummary> settled;

  String _duration(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    final seconds = value.inSeconds.remainder(60);
    if (hours > 0) return '$hours시간 $minutes분 $seconds초';
    if (minutes > 0) return '$minutes분 $seconds초';
    return '$seconds초';
  }

  String _date(String value) => value.replaceAll('-', '.');

  String _phase(String phase) => switch (phase) {
        'pausedFocus' => '집중 일시정지',
        'breakReady' => '휴식 대기',
        'pausedBreak' => '휴식 일시정지',
        _ => '복구 대기',
      };

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return SegaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '오늘의 기록',
            style: SegaTextStyles.caption.copyWith(
              color: c.heading,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (unfinished case final pending?) ...[
            SegaCard(
              key: const ValueKey('pending_session_record'),
              backgroundColor: c.neutralPrimaryStrong,
              border: Border.all(color: c.warning),
              shadow: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${_date(pending.rewardDay)} · ${_phase(pending.phase)}',
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.warning,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '집중 ${_duration(pending.focused)} · 휴식 ${_duration(pending.rested)}',
                    style: SegaTextStyles.caption.copyWith(color: c.heading),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${pending.goalTitle} · 정산 전 (보상·미션 미반영)',
                    style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
                  ),
                  if (pending.groupTitles.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      '모임 · ${pending.groupTitles.join(' · ')}',
                      style: SegaTextStyles.caption.copyWith(
                        color: c.brand,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          for (final summary in settled.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SegaCard(
                backgroundColor: c.neutralPrimaryStrong,
                border: const Border(),
                shadow: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${_date(summary.rewardDay)} · ${_duration(summary.focused)} · 정산 완료',
                      style: SegaTextStyles.bodySmall.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      summary.goalLabels.isEmpty
                          ? '개인 몰두'
                          : summary.goalLabels.join(' · '),
                      style: SegaTextStyles.caption.copyWith(color: c.body),
                    ),
                    if (summary.groupLabels.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '모임 · ${summary.groupLabels.join(' · ')}',
                        style: SegaTextStyles.caption.copyWith(
                          color: c.brand,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
