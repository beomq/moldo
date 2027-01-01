import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/ui/widget/app_chip.dart';

/// 일일 집중 목표(분) 선택. 0 = 목표 없음.
class FocusGoalSelector extends StatelessWidget {
  final int minutes;
  final ValueChanged<int> onChanged;

  const FocusGoalSelector({
    super.key,
    required this.minutes,
    required this.onChanged,
  });

  List<MapEntry<String, int>> get _options => <MapEntry<String, int>>[
        MapEntry('focus_ui.none'.tr(), 0),
        MapEntry('focus_ui.m30'.tr(), 30),
        MapEntry('focus_ui.h1'.tr(), 60),
        MapEntry('focus_ui.h2'.tr(), 120),
        MapEntry('focus_ui.h3'.tr(), 180),
        MapEntry('focus_ui.h4'.tr(), 240),
      ];

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: _options
          .map((o) => AppChip(
                label: o.key,
                selected: minutes == o.value,
                accentColor: c.brand,
                onTap: () => onChanged(o.value),
              ))
          .toList(),
    );
  }
}
