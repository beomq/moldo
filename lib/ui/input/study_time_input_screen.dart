import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';

enum FocusPreset { run, study, meditate, custom }

class StudyTimeInputScreen extends StatefulWidget {
  final Function(Duration, Duration, Duration, String) onStudyStart;
  final Duration recommendedDuration;
  final Duration initialGoalDuration;

  const StudyTimeInputScreen({
    super.key,
    required this.onStudyStart,
    required this.recommendedDuration,
    required this.initialGoalDuration,
  });

  @override
  State<StudyTimeInputScreen> createState() => _StudyTimeInputScreenState();
}

class _StudyTimeInputScreenState extends State<StudyTimeInputScreen> {
  late Duration _dailyGoalDuration;
  RangeValues _breakRange = const RangeValues(10.0, 20.0);
  FocusPreset _selectedPreset = FocusPreset.custom;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  void initState() {
    super.initState();
    _dailyGoalDuration = widget.initialGoalDuration;
  }

  void _selectPreset(FocusPreset preset) {
    setState(() {
      _selectedPreset = preset;
      switch (preset) {
        case FocusPreset.run:
          _dailyGoalDuration = const Duration(minutes: 60);
          break;
        case FocusPreset.study:
          _dailyGoalDuration = const Duration(minutes: 120);
          break;
        case FocusPreset.meditate:
          _dailyGoalDuration = const Duration(minutes: 180);
          break;
        case FocusPreset.custom:
          _dailyGoalDuration = widget.initialGoalDuration;
          break;
      }
    });
  }

  // 시간 포맷 헬퍼 함수
  String _formatStudyDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) {
      return minutes > 0
          ? 'input.hours_minutes_format'
              .tr(args: [hours.toString(), minutes.toString()])
          : 'input.hours_format'.tr(args: [hours.toString()]);
    } else {
      return 'input.minutes_format'.tr(args: [minutes.toString()]);
    }
  }

  // 집중 시간 퀵 세팅 칩
  Widget _buildStudyPresetChip(String label, Duration duration) {
    final bool isSelected = _dailyGoalDuration == duration;
    return GestureDetector(
      onTap: () {
        setState(() {
          _dailyGoalDuration = duration;
          _selectedPreset = FocusPreset.custom;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _c.brandSoft : _c.neutralPrimarySoft,
          borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
          border: Border.all(
            color: isSelected ? _c.brand : _c.borderDefault,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: SegaTextStyles.caption.copyWith(
            color: isSelected ? _c.white : _c.bodySubtle,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildBreakPresetChip(String label, double start, double end) {
    final bool isSelected =
        _breakRange.start == start && _breakRange.end == end;
    return GestureDetector(
      onTap: () {
        setState(() {
          _breakRange = RangeValues(start, end);
          _selectedPreset = FocusPreset.custom;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _c.secondaryBrandSoft : _c.neutralPrimarySoft,
          borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
          border: Border.all(
            color: isSelected ? _c.secondaryBrand : _c.borderDefault,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: SegaTextStyles.caption.copyWith(
            color: isSelected ? _c.white : _c.bodySubtle,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildPresetTypeChip(String label, FocusPreset preset) {
    final bool isSelected = _selectedPreset == preset;
    return GestureDetector(
      onTap: () => _selectPreset(preset),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? _c.brand : _c.neutralPrimarySoft,
          borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
          border: Border.all(
            color: isSelected ? _c.brandStrong : _c.borderDefault,
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? SegaShadows.solid(
                  color: _c.brand.withValues(alpha: 0.35),
                  offset: 4,
                )
              : null,
        ),
        child: Text(
          label,
          style: SegaTextStyles.caption.copyWith(
            color: isSelected ? _c.white : _c.bodySubtle,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: BoxDecoration(
        color: _c.dark,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 상단 드래그 핸들
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: _c.borderDefault.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Text(
                    'input.setting_title'.tr(),
                    style: SegaTextStyles.pixelH3.copyWith(
                      color: _c.heading,
                    ),
                  ),
                  const Spacer(),
                  SegaButton(
                    label: '',
                    variant: SegaButtonVariant.ghost,
                    size: SegaButtonSize.xs,
                    icon: Icon(Icons.close_rounded, color: _c.heading),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'input.setting_desc'.tr(),
                style: SegaTextStyles.bodySmall.copyWith(
                  color: _c.bodySubtle,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),

              // 몰입 목적 카테고리 프리셋 칩 영역
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    _buildPresetTypeChip('가볍게', FocusPreset.run),
                    const SizedBox(width: 8),
                    _buildPresetTypeChip('기본', FocusPreset.study),
                    const SizedBox(width: 8),
                    _buildPresetTypeChip('길게', FocusPreset.meditate),
                    const SizedBox(width: 8),
                    _buildPresetTypeChip('직접', FocusPreset.custom),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              SegaCard(
                backgroundColor: _c.neutralPrimary,
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. 집중 목표 시간 섹션
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '레벨 코칭 인터벌',
                              style: SegaTextStyles.inputLabel.copyWith(
                                color: _c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _formatStudyDuration(widget.recommendedDuration),
                            style: SegaTextStyles.h4.copyWith(
                              color: _c.brand,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),
                    Text(
                      '한 번에 집중하는 시간은 현재 레벨이 정합니다. 사용자는 오늘 총 목표만 정해요.',
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.bodySubtle,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '오늘 총 목표',
                          style: SegaTextStyles.inputLabel.copyWith(
                            color: _c.heading,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _formatStudyDuration(_dailyGoalDuration),
                          style: SegaTextStyles.h4.copyWith(
                            color: _c.secondaryBrand,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // 오늘 총 목표 퀵 프리셋
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildStudyPresetChip(
                            '60분', const Duration(minutes: 60)),
                        _buildStudyPresetChip(
                            '120분', const Duration(minutes: 120)),
                        _buildStudyPresetChip(
                            '180분', const Duration(minutes: 180)),
                        _buildStudyPresetChip(
                            '240분', const Duration(minutes: 240)),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // 공부 시간 슬라이더
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: _c.brand,
                        inactiveTrackColor:
                            _c.borderDefault.withValues(alpha: 0.15),
                        trackHeight: 4.0,
                        thumbColor: _c.brand,
                        thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 8.0),
                        overlayColor: _c.brand.withValues(alpha: 0.15),
                        overlayShape:
                            const RoundSliderOverlayShape(overlayRadius: 18.0),
                      ),
                      child: Slider(
                        value: _dailyGoalDuration.inMinutes.toDouble(),
                        min: 30.0,
                        max: 360.0,
                        divisions: 66, // 5분 단위로 일일 총 목표 조율
                        onChanged: (double value) {
                          setState(() {
                            _dailyGoalDuration =
                                Duration(minutes: (value / 5).round() * 5);
                            _selectedPreset = FocusPreset.custom;
                          });
                        },
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Divider(
                          color: _c.borderDefault.withValues(alpha: 0.1),
                          height: 1),
                    ),

                    // 2. 휴식 시간 범위 섹션
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'input.break_label'.tr(),
                              style: SegaTextStyles.inputLabel.copyWith(
                                color: _c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'input.break_range_format'.tr(args: [
                              _breakRange.start.toInt().toString(),
                              _breakRange.end.toInt().toString()
                            ]),
                            style: SegaTextStyles.h5.copyWith(
                              color: _c.secondaryBrand,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // 휴식 시간 퀵 프리셋
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildBreakPresetChip(
                            'input.break_range_format'.tr(args: ['2', '5']),
                            2.0,
                            5.0),
                        _buildBreakPresetChip(
                            'input.break_range_format'.tr(args: ['5', '15']),
                            5.0,
                            15.0),
                        _buildBreakPresetChip(
                            'input.break_range_format'.tr(args: ['10', '20']),
                            10.0,
                            20.0),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // 휴식 시간 범위 슬라이더
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: _c.secondaryBrand,
                        inactiveTrackColor:
                            _c.borderDefault.withValues(alpha: 0.15),
                        trackHeight: 4.0,
                        rangeThumbShape: const RoundRangeSliderThumbShape(
                            enabledThumbRadius: 8.0),
                        overlayColor: _c.secondaryBrand.withValues(alpha: 0.15),
                      ),
                      child: RangeSlider(
                        values: _breakRange,
                        min: 1.0,
                        max: 45.0,
                        divisions: 44, // 1분 단위
                        onChanged: (RangeValues values) {
                          setState(() {
                            if (values.start < values.end) {
                              _breakRange = values;
                            } else {
                              _breakRange =
                                  RangeValues(values.start, values.start + 1.0);
                            }
                            _selectedPreset = FocusPreset.custom;
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              SegaButton(
                label: 'input.start_btn'.tr(),
                variant: SegaButtonVariant.brand,
                size: SegaButtonSize.lg,
                fullWidth: true,
                onPressed: () {
                  final minDuration =
                      Duration(minutes: _breakRange.start.toInt());
                  final maxDuration =
                      Duration(minutes: _breakRange.end.toInt());

                  // 프리셋 타입을 String으로 전달 (run, study, meditate, custom)
                  String presetStr = 'custom';
                  if (_selectedPreset == FocusPreset.run) presetStr = 'run';
                  if (_selectedPreset == FocusPreset.study) {
                    presetStr = 'study';
                  }
                  if (_selectedPreset == FocusPreset.meditate) {
                    presetStr = 'meditate';
                  }

                  widget.onStudyStart(
                    _dailyGoalDuration,
                    minDuration,
                    maxDuration,
                    presetStr,
                  );
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
