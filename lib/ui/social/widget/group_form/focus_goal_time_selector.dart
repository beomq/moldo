import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

/// 시/분/초 단위로 자유롭게 집중 목표 시간을 설정하는 위젯.
class FocusGoalTimeSelector extends StatelessWidget {
  final int totalSeconds;
  final ValueChanged<int> onChanged;

  const FocusGoalTimeSelector({
    super.key,
    required this.totalSeconds,
    required this.onChanged,
  });

  int get _hours => totalSeconds ~/ 3600;
  int get _minutes => (totalSeconds % 3600) ~/ 60;
  int get _seconds => totalSeconds % 60;

  void _update(int h, int m, int s) {
    onChanged(h * 3600 + m * 60 + s);
  }

  Widget _buildDropdown(String label, int value, int max,
      ValueChanged<int> onChanged, SegaColorTokens c) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: SegaTextStyles.caption.copyWith(color: c.bodySubtle)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: c.neutralPrimarySoft,
              border: Border.all(
                color: c.borderDefault.withValues(alpha: 0.5),
                width: SegaSpacing.borderDefault,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isExpanded: true,
                value: value,
                dropdownColor: c.neutralPrimaryStrong,
                style: SegaTextStyles.body.copyWith(color: c.heading),
                icon: Icon(Icons.keyboard_arrow_down,
                    color: c.bodySubtle, size: 18),
                items: List.generate(max + 1, (i) => i)
                    .map((v) => DropdownMenuItem(
                          value: v,
                          child: Text(
                            v.toString().padLeft(2, '0'),
                            style:
                                SegaTextStyles.body.copyWith(color: c.heading),
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Row(
      children: [
        _buildDropdown('common.hour'.tr(), _hours, 12,
            (v) => _update(v, _minutes, _seconds), c),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
          child: Text(':', style: SegaTextStyles.body.copyWith(color: c.body)),
        ),
        _buildDropdown('common.minute'.tr(), _minutes, 59,
            (v) => _update(_hours, v, _seconds), c),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
          child: Text(':', style: SegaTextStyles.body.copyWith(color: c.body)),
        ),
        _buildDropdown('common.second'.tr(), _seconds, 59,
            (v) => _update(_hours, _minutes, v), c),
      ],
    );
  }
}
