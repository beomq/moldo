import 'dart:async';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';

class MeditationTherapyWidget extends StatefulWidget {
  const MeditationTherapyWidget({super.key});

  @override
  State<MeditationTherapyWidget> createState() =>
      _MeditationTherapyWidgetState();
}

class _MeditationTherapyWidgetState extends State<MeditationTherapyWidget>
    with TickerProviderStateMixin {
  int _activeTab = 0; // 0: 호흡 명상, 1: 백색소음

  // --- 호흡 명상 상태 관리 ---
  late AnimationController _breathingController;
  late Animation<double> _bubbleSizeAnimation;
  late Animation<double> _glowAnimation;
  int _breathStage =
      0; // 0: 들이쉬기(Inhale), 1: 멈추기(Hold), 2: 내쉬기(Exhale), 3: 멈추기(Hold)
  bool _isBreathingActive = false;
  Timer? _countdownTimer;
  int _secondsLeftInStage = 4;

  // --- 백색소음 상태 관리 ---
  String? _playingSoundKey; // 'rain', 'forest', 'cafe', 'bowl', 'ocean'
  double _volume = 0.5;
  late AnimationController _soundWaveController;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  void initState() {
    super.initState();

    // 호흡 명상 애니메이션 초기화 (4초 단위 반복)
    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    _bubbleSizeAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _breathingController, curve: Curves.easeInOut),
    );

    _glowAnimation = Tween<double>(begin: 4.0, end: 20.0).animate(
      CurvedAnimation(parent: _breathingController, curve: Curves.easeInOut),
    );

    _breathingController.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (_isBreathingActive) {
          _advanceBreathStage();
        }
      }
    });

    // 사운드웨이브 이퀄라이저 애니메이션 초기화
    _soundWaveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _breathingController.dispose();
    _soundWaveController.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  // 호흡 스테이지 전진 로직
  void _advanceBreathStage() {
    setState(() {
      _breathStage = (_breathStage + 1) % 4;
      _secondsLeftInStage = 4;
    });

    if (_breathStage == 0) {
      // 들이쉬기: 0.4 -> 1.0
      _breathingController.forward(from: 0.0);
    } else if (_breathStage == 1) {
      // 숨참기 1: 1.0 유지
      _breathingController.value = 1.0;
      _startTimerForHold();
    } else if (_breathStage == 2) {
      // 내쉬기: 1.0 -> 0.4
      _breathingController.reverse(from: 1.0);
    } else if (_breathStage == 3) {
      // 숨참기 2: 0.4 유지
      _breathingController.value = 0.0;
      _startTimerForHold();
    }
  }

  void _startTimerForHold() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_isBreathingActive) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_secondsLeftInStage > 1) {
          _secondsLeftInStage--;
        } else {
          timer.cancel();
          _advanceBreathStage();
        }
      });
    });
  }

  void _toggleBreathing() {
    setState(() {
      _isBreathingActive = !_isBreathingActive;
      if (_isBreathingActive) {
        _breathStage = 0;
        _secondsLeftInStage = 4;
        _breathingController.forward(from: 0.0);
        _startCountdownTimer();
      } else {
        _breathingController.stop();
        _countdownTimer?.cancel();
      }
    });
  }

  void _startCountdownTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_isBreathingActive) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_breathStage == 0 || _breathStage == 2) {
          // 동적 카운트다운 (애니메이션 상태에 맞춰 감소)
          if (_secondsLeftInStage > 1) {
            _secondsLeftInStage--;
          } else {
            _secondsLeftInStage = 4;
          }
        }
      });
    });
  }

  String _getBreathInstruction() {
    switch (_breathStage) {
      case 0:
        return context.tr('therapy.breath_inhale');
      case 1:
      case 3:
        return context.tr('therapy.breath_hold');
      case 2:
        return context.tr('therapy.breath_exhale');
      default:
        return '';
    }
  }

  Color _getBreathThemeColor() {
    switch (_breathStage) {
      case 0:
        return _c.brand;
      case 1:
        return _c.warning;
      case 2:
        return _c.secondaryBrand;
      case 3:
        return _c.danger;
      default:
        return _c.brand;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _c.dark,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(30),
          topRight: Radius.circular(30),
        ),
        border: Border.all(
            color: _c.borderDefault.withValues(alpha: 0.12), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _c.black.withValues(alpha: 0.5),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 드래그 핸들 아크릴 바
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 45,
              height: 5,
              decoration: BoxDecoration(
                color: _c.borderDefault.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(10),
              ),
            ),

            // 테라피 헤더 타이틀
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      context.tr('therapy.title'),
                      style: SegaTextStyles.h6.copyWith(
                        color: _c.heading,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 탭 스위처
                  Flexible(
                    flex: 2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: _c.neutralPrimarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildTabBtn(
                                0, context.tr('therapy.breath_guide')),
                          ),
                          Expanded(
                            child: _buildTabBtn(
                                1, context.tr('therapy.sound_guide')),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: _c.borderDefault.withValues(alpha: 0.12), height: 1),

            // 컨텐츠 본문 — 필요 시 남부 스크롤, 바텀시트가 너무 높아지지 않도록 제한
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.55,
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: SingleChildScrollView(
                  child: _activeTab == 0
                      ? _buildBreathGuideTab()
                      : _buildSoundGuideTab(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabBtn(int index, String label) {
    final isActive = _activeTab == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeTab = index;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? _c.brand : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: SegaTextStyles.caption.copyWith(
              color: isActive ? _c.white : _c.bodySubtle,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  // --- 탭 1: 상자 호흡 훈련 레이아웃 ---
  Widget _buildBreathGuideTab() {
    final color = _getBreathThemeColor();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 호흡 가이드 텍스트 팁
        Text(
          context.tr('therapy.breath_tip'),
          style: SegaTextStyles.caption.copyWith(color: _c.bodySubtle),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),

        // 중앙 맥동 호흡 원형 그래픽
        AnimatedBuilder(
          animation: _breathingController,
          builder: (context, child) {
            double sizeMultiplier = _bubbleSizeAnimation.value;
            double glowRadius = _glowAnimation.value;
            if (_breathStage == 1 || _breathStage == 3) {
              // 숨을 참는 스테이지에서는 미묘하게 맥동하는 빛 표현
              sizeMultiplier = _breathStage == 1 ? 1.0 : 0.4;
            }

            return Container(
              width: 130 * sizeMultiplier,
              height: 130 * sizeMultiplier,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    color.withValues(alpha: 0.8),
                    color.withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                  stops: const [0.3, 0.8, 1.0],
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.3),
                    blurRadius: glowRadius,
                    spreadRadius: glowRadius * 0.2,
                  ),
                ],
                border:
                    Border.all(color: color.withValues(alpha: 0.5), width: 2),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isBreathingActive ? _getBreathInstruction() : 'READY',
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (_isBreathingActive) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${_secondsLeftInStage}s',
                          style: SegaTextStyles.caption.copyWith(
                            color: _c.body,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 24),

        // 시작/정지 제어 버튼
        SegaButton(
          label: _isBreathingActive
              ? context.tr('therapy.breath_stop')
              : context.tr('therapy.breath_start'),
          variant: _isBreathingActive
              ? SegaButtonVariant.danger
              : SegaButtonVariant.brand,
          size: SegaButtonSize.base,
          icon: Icon(
            _isBreathingActive ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 20,
          ),
          onPressed: _toggleBreathing,
        ),
      ],
    );
  }

  // --- 탭 2: 백색소음 오디오 믹서 레이아웃 ---
  Widget _buildSoundGuideTab() {
    final soundPresets = [
      {'key': 'rain', 'icon': '🌧️', 'label': context.tr('therapy.sound_rain')},
      {
        'key': 'forest',
        'icon': '🌲',
        'label': context.tr('therapy.sound_forest')
      },
      {'key': 'cafe', 'icon': '☕', 'label': context.tr('therapy.sound_cafe')},
      {
        'key': 'bowl',
        'icon': '🥣',
        'label': context.tr('therapy.sound_singing_bowl')
      },
      {
        'key': 'ocean',
        'icon': '🌊',
        'label': context.tr('therapy.sound_ocean')
      },
    ];

    return Column(
      children: [
        // 사운드 카드 가로 그리드 리스트
        SizedBox(
          height: 100,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: soundPresets.length,
            itemBuilder: (context, index) {
              final preset = soundPresets[index];
              final isPlaying = _playingSoundKey == preset['key'];

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isPlaying) {
                        _playingSoundKey = null;
                      } else {
                        _playingSoundKey = preset['key'];
                      }
                    });
                  },
                  child: SegaCard(
                    backgroundColor: isPlaying
                        ? _c.secondaryBrandSoft
                        : _c.neutralPrimarySoft,
                    padding: const EdgeInsets.all(12),
                    width: 90,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(preset['icon']!,
                            style: const TextStyle(fontSize: 22)),
                        const SizedBox(height: 6),
                        Text(
                          preset['label']!,
                          style: SegaTextStyles.caption.copyWith(
                            color: isPlaying ? _c.white : _c.bodySubtle,
                            fontWeight:
                                isPlaying ? FontWeight.bold : FontWeight.normal,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 14),

        // 현재 선택 사운드 재생 현황 카드 & 오디오 주파수 이펙터
        SegaCard(
          backgroundColor: _c.neutralPrimarySoft,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(
                _playingSoundKey != null
                    ? Icons.music_note_rounded
                    : Icons.music_off_rounded,
                color: _playingSoundKey != null ? _c.brand : _c.bodySubtle,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _playingSoundKey != null
                          ? context.tr('therapy.sound_playing', args: [
                              soundPresets.firstWhere(
                                  (p) => p['key'] == _playingSoundKey)['label']!
                            ])
                          : context.tr('therapy.sound_stopped'),
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.heading,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _playingSoundKey != null
                          ? '집중 주파수가 뇌파를 안정화하는 중입니다.'
                          : '원하는 백색소음을 선택하여 집중력을 높이세요.',
                      style:
                          SegaTextStyles.caption.copyWith(color: _c.bodySubtle),
                    ),
                  ],
                ),
              ),
              // 주파수 파동 애니메이션 시각화
              if (_playingSoundKey != null)
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(4, (index) {
                      return AnimatedBuilder(
                        animation: _soundWaveController,
                        builder: (context, child) {
                          double height = 5.0 +
                              (index % 2 == 0
                                  ? _soundWaveController.value * 15
                                  : (1.0 - _soundWaveController.value) * 15);
                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2.0),
                            width: 3.5,
                            height: height,
                            decoration: BoxDecoration(
                              color: _c.brand,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          );
                        },
                      );
                    }),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 볼륨 조절 슬라이더
        Row(
          children: [
            Icon(Icons.volume_mute_rounded, color: _c.bodySubtle, size: 18),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: _c.brand,
                  inactiveTrackColor: _c.borderDefault.withValues(alpha: 0.12),
                  thumbColor: _c.brand,
                  trackHeight: 3.0,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 6),
                ),
                child: Slider(
                  value: _volume,
                  onChanged: (val) {
                    setState(() {
                      _volume = val;
                    });
                  },
                ),
              ),
            ),
            Icon(Icons.volume_up_rounded, color: _c.bodySubtle, size: 18),
          ],
        ),
      ],
    );
  }
}
