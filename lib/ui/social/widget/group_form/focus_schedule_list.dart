import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 고정 집중 시간대 추가/삭제 위젯. ["HH:mm", ...] 형태로 관리.
class FocusScheduleList extends StatelessWidget {
  final List<String> schedules;
  final ValueChanged<List<String>> onChanged;

  const FocusScheduleList({
    super.key,
    required this.schedules,
    required this.onChanged,
  });

  Future<void> _pickTime(BuildContext context) async {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final now = TimeOfDay.now();
    final picked = await showTimePicker(
      context: context,
      initialTime: now,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            timePickerTheme: TimePickerThemeData(
              backgroundColor: c.neutralPrimary,
              dialHandColor: c.brand,
              dialTextColor: c.heading,
              hourMinuteTextColor: c.heading,
              entryModeIconColor: c.heading,
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: c.fgBrand),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      if (!schedules.contains(formatted)) {
        onChanged([...schedules, formatted]..sort());
      }
    }
  }

  void _remove(String time) {
    onChanged(schedules.where((t) => t != time).toList());
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ...schedules.map((time) => Chip(
                  backgroundColor: c.neutralPrimarySoft,
                  side: BorderSide(color: c.borderBrand, width: 1.5),
                  label: Text(time,
                      style: SegaTextStyles.caption.copyWith(
                          color: c.fgBrandStrong, fontWeight: FontWeight.bold)),
                  deleteIcon: Icon(Icons.close, color: c.heading, size: 16),
                  onDeleted: () => _remove(time),
                )),
            ActionChip(
              backgroundColor: c.neutralPrimaryMedium,
              side: BorderSide(
                color: c.borderDefault.withValues(alpha: 0.5),
                width: SegaSpacing.borderDefault,
              ),
              avatar: Icon(Icons.add, color: c.bodySubtle, size: 16),
              label: Text('groups.add_time'.tr(),
                  style: SegaTextStyles.caption.copyWith(color: c.bodySubtle)),
              onPressed: () => _pickTime(context),
            ),
          ],
        ),
        if (schedules.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('groups.free_hours'.tr(),
                style: SegaTextStyles.caption.copyWith(color: c.bodySubtle)),
          ),
      ],
    );
  }
}
