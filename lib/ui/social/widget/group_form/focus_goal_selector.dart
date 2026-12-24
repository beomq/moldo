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

  static const _options = <MapEntry<String, int>>[
    MapEntry('목표 없음', 0),
    MapEntry('30분', 30),
    MapEntry('1시간', 60),
    MapEntry('2시간', 120),
    MapEntry('3시간', 180),
    MapEntry('4시간', 240),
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
