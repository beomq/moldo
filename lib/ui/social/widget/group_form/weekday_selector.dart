import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/ui/widget/display_labels.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/ui/widget/app_chip.dart';

/// 모임 요일 다중선택. value는 1=월..7=일. 'groups.daily_meet'.tr() 토글 포함.
class WeekdaySelector extends StatelessWidget {
  final List<int> selectedDays;
  final ValueChanged<List<int>> onChanged;

  const WeekdaySelector({
    super.key,
    required this.selectedDays,
    required this.onChanged,
  });

  List<String> get _labels => weekdayLabels;

  void _toggle(int day) {
    final next = List<int>.from(selectedDays);
    next.contains(day) ? next.remove(day) : next.add(day);
    next.sort();
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final isEveryday = selectedDays.length == 7;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        AppChip(
          label: 'groups.daily_meet'.tr(),
          selected: isEveryday,
          accentColor: c.tertiaryBrand,
          onTap: () => onChanged(isEveryday ? [] : [1, 2, 3, 4, 5, 6, 7]),
        ),
        for (int i = 0; i < 7; i++)
          AppChip(
            label: _labels[i],
            selected: selectedDays.contains(i + 1),
            accentColor: c.tertiaryBrand,
            onTap: () => _toggle(i + 1),
          ),
      ],
    );
  }
}
