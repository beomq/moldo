import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:moldo/ui/widget/sega_text_field.dart';

class SessionStartResult {
  const SessionStartResult({
    required this.choice,
    required this.goals,
    required this.config,
    required this.rhythmFocusSeconds,
  });

  final SessionStartChoice choice;
  final List<SessionGoal> goals;
  final SessionConfig config;
  final int rhythmFocusSeconds;
}

class SessionStartSheet extends StatefulWidget {
  const SessionStartSheet({
    super.key,
    required this.goals,
    required this.initialChoice,
    required this.initialConfig,
    this.recommendedGoalId = '',
  });

  final List<SessionGoal> goals;
  final SessionStartChoice initialChoice;
  final SessionConfig initialConfig;
  final String recommendedGoalId;

  @override
  State<SessionStartSheet> createState() => _SessionStartSheetState();
}

class _SessionStartSheetState extends State<SessionStartSheet> {
  late String _selectedGoalId;
  late Set<String> _targetGroupIds;
  late TextEditingController _directMinutesController;
  String? _directError;
  late int _focusSeconds;
  late RangeValues _breakRange;

  @override
  void initState() {
    super.initState();
    _selectedGoalId = widget.initialChoice.selectedGoalId;
    _targetGroupIds = Set.of(widget.initialChoice.targetGroupIds);
    final direct = widget.goals
        .where((goal) => goal.type == SessionGoalType.direct)
        .firstOrNull;
    _directMinutesController = TextEditingController(
      text: '${(direct?.targetSeconds ?? 1800) ~/ 60}',
    );
    _focusSeconds = widget.initialConfig.focusSeconds;
    _breakRange = RangeValues(
      widget.initialConfig.breakMin.clamp(1, 29).toDouble(),
      widget.initialConfig.breakMax.clamp(2, 30).toDouble(),
    );
  }

  @override
  void dispose() {
    _directMinutesController.dispose();
    super.dispose();
  }

  SessionGoal get _selectedGoal =>
      widget.goals.firstWhere((goal) => goal.id == _selectedGoalId);

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final groupGoals = widget.goals
        .where((goal) => goal.type == SessionGoalType.group)
        .toList(growable: false);

    return SegaDialog(
      kicker: context.tr('session_start.kicker'),
      title: context.tr('session_start.title'),
      showCloseButton: true,
      body: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.58,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('session_start.goal_question'),
                style: SegaTextStyles.bodySmall.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: SegaSpacing.xs),
              for (final goal in widget.goals) ...[
                _goalTile(goal, c),
                const SizedBox(height: SegaSpacing.xs),
              ],
              if (_selectedGoal.type == SessionGoalType.direct) ...[
                SegaTextField(
                  controller: _directMinutesController,
                  label: context.tr('session_start.direct_minutes'),
                  helper: context.tr('session_start.direct_minimum'),
                  errorText: _directError,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: SegaSpacing.sm),
              ],
              Text(
                context.tr('session_start.group_question'),
                style: SegaTextStyles.bodySmall.copyWith(
                  color: c.heading,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: SegaSpacing.xs),
              if (groupGoals.isEmpty)
                Text(
                  context.tr('session_start.no_groups'),
                  style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
                )
              else
                for (final goal in groupGoals) _groupTile(goal, c),
              const SizedBox(height: SegaSpacing.sm),
              Theme(
                data: Theme.of(context).copyWith(
                  dividerColor: Colors.transparent,
                ),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding:
                      const EdgeInsets.only(bottom: SegaSpacing.xs),
                  title: Text(
                    context.tr('session_start.rhythm_title'),
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    context.tr(
                      'session_start.rhythm_summary',
                      args: [
                        '${_focusSeconds ~/ 60}',
                        '${_breakRange.start.round()}',
                        '${_breakRange.end.round()}',
                      ],
                    ),
                    style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
                  ),
                  children: [
                    Wrap(
                      spacing: SegaSpacing.xs,
                      runSpacing: SegaSpacing.xs,
                      children: [25, 30, 45, 50]
                          .map(
                            (minutes) => _RhythmChip(
                              label: '$minutes분',
                              selected: _focusSeconds == minutes * 60,
                              onTap: () => setState(
                                () => _focusSeconds = minutes * 60,
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                    const SizedBox(height: SegaSpacing.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        context.tr('session_start.break_range'),
                        style: SegaTextStyles.caption
                            .copyWith(color: c.bodySubtle),
                      ),
                    ),
                    RangeSlider(
                      values: _breakRange,
                      min: 1,
                      max: 30,
                      divisions: 29,
                      labels: RangeLabels(
                        '${_breakRange.start.round()}분',
                        '${_breakRange.end.round()}분',
                      ),
                      onChanged: (value) => setState(() => _breakRange = value),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        SegaButton(
          label: context.tr('common.cancel'),
          variant: SegaButtonVariant.ghost,
          onPressed: () => Navigator.pop(context),
        ),
        SegaButton(
          label: context.tr('session_start.start'),
          variant: SegaButtonVariant.brand,
          onPressed: _submit,
        ),
      ],
    );
  }

  Widget _goalTile(SessionGoal goal, SegaColorTokens c) {
    final selected = _selectedGoalId == goal.id;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedGoalId = goal.id;
          _directError = null;
          if (goal.groupId case final groupId?) {
            _targetGroupIds.add(groupId);
          }
        });
      },
      child: SegaCard(
        backgroundColor: selected ? c.brandSofter : c.neutralPrimaryMedium,
        border: Border.all(
          color: selected ? c.borderBrand : c.borderDefault,
          width: selected ? 2 : 1,
        ),
        padding: const EdgeInsets.all(SegaSpacing.sm),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? c.brand : c.bodySubtle,
              size: 20,
            ),
            const SizedBox(width: SegaSpacing.sm),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      goal.title,
                      style:
                          SegaTextStyles.bodySmall.copyWith(color: c.heading),
                    ),
                  ),
                  if (goal.id == widget.recommendedGoalId) ...[
                    const SizedBox(width: SegaSpacing.xs),
                    Text(
                      '추천',
                      style: SegaTextStyles.caption.copyWith(
                        color: c.brand,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              _formatDuration(goal.target),
              style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupTile(SessionGoal goal, SegaColorTokens c) {
    final groupId = goal.groupId!;
    final locked = _selectedGoal.groupId == groupId;
    final selected = _targetGroupIds.contains(groupId);
    return CheckboxListTile(
      value: selected,
      onChanged: locked
          ? null
          : (value) {
              setState(() {
                if (value ?? false) {
                  _targetGroupIds.add(groupId);
                } else {
                  _targetGroupIds.remove(groupId);
                }
              });
            },
      contentPadding: EdgeInsets.zero,
      activeColor: c.brand,
      title: Text(
        goal.title,
        style: SegaTextStyles.bodySmall.copyWith(color: c.heading),
      ),
      subtitle: locked
          ? Text(
              context.tr('session_start.primary_group_locked'),
              style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
            )
          : null,
      controlAffinity: ListTileControlAffinity.leading,
    );
  }

  void _submit() {
    var goals = widget.goals;
    var focusSeconds = _focusSeconds;
    final selected = _selectedGoal;
    if (selected.type == SessionGoalType.direct) {
      final minutes = int.tryParse(_directMinutesController.text);
      if (minutes == null || minutes < 15) {
        setState(() {
          _directError = context.tr('session_start.direct_minimum');
        });
        return;
      }
      focusSeconds = minutes * 60;
      goals = widget.goals
          .map((goal) => goal.id == selected.id
              ? goal.copyWith(targetSeconds: focusSeconds)
              : goal)
          .toList(growable: false);
    }

    Navigator.pop(
      context,
      SessionStartResult(
        choice: SessionStartChoice(
          selectedGoalId: _selectedGoalId,
          targetGroupIds: _targetGroupIds,
          isOneTimeDirect: selected.type == SessionGoalType.direct,
        ),
        goals: goals,
        rhythmFocusSeconds: _focusSeconds,
        config: widget.initialConfig.copyWith(
          focusSeconds: focusSeconds,
          breakMin: _breakRange.start.round(),
          breakMax: _breakRange.end.round(),
          preset: 'custom',
        ),
      ),
    );
  }
}

class _RhythmChip extends StatelessWidget {
  const _RhythmChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.brandSofter : c.neutralPrimarySoft,
          borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
          border: Border.all(
            color: selected ? c.borderBrand : c.borderDefault,
          ),
        ),
        child: Text(
          label,
          style: SegaTextStyles.caption.copyWith(
            color: selected ? c.brand : c.bodySubtle,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

String _formatDuration(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours == 0) return '$minutes분';
  if (minutes == 0) return '$hours시간';
  return '$hours시간 $minutes분';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
