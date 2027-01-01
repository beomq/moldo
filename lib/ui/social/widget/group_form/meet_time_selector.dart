import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/app_chip.dart';
import 'package:moldo/ui/widget/section_label.dart';

/// 출석 약속 시각 토글 + TimePicker + 지각 벌금. meetTime은 'none' 또는 'HH:mm'.
class MeetTimeSelector extends StatelessWidget {
  final String meetTime;
  final int penaltyGems;
  final ValueChanged<String> onMeetTimeChanged;
  final ValueChanged<int> onPenaltyChanged;

  const MeetTimeSelector({
    super.key,
    required this.meetTime,
    required this.penaltyGems,
    required this.onMeetTimeChanged,
    required this.onPenaltyChanged,
  });

  static const _penalties = [0, 5, 10, 20];

  bool get _enabled => meetTime != 'none';

  Future<void> _pickTime(BuildContext context) async {
    final parts = _enabled ? meetTime.split(':') : const ['21', '00'];
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 21,
      minute: int.tryParse(parts[1]) ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      onMeetTimeChanged('$hh:$mm');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: SectionLabel('groups.time'.tr())),
            Switch(
              value: _enabled,
              activeThumbColor: c.success,
              onChanged: (v) => onMeetTimeChanged(v ? '21:00' : 'none'),
            ),
          ],
        ),
        if (_enabled) ...[
          const SizedBox(height: 6),
          InkWell(
            onTap: () => _pickTime(context),
            borderRadius: BorderRadius.zero,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: c.neutralPrimarySoft,
                border: Border.all(
                  color: c.borderDefault.withValues(alpha: 0.5),
                  width: SegaSpacing.borderDefault,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(meetTime,
                      style: SegaTextStyles.body.copyWith(
                          color: c.heading, fontWeight: FontWeight.bold)),
                  Icon(Icons.access_time_rounded, color: c.heading, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SectionLabel('groups.fee'.tr()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _penalties
                .map((g) => AppChip(
                      label: g == 0 ? 'groups.no_fee'.tr() : '💎 $g',
                      selected: penaltyGems == g,
                      accentColor: c.danger,
                      onTap: () => onPenaltyChanged(g),
                    ))
                .toList(),
          ),
        ],
      ],
    );
  }
}
