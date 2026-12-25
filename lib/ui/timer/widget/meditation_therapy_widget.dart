import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';

class MeditationTherapyWidget extends StatefulWidget {
  const MeditationTherapyWidget({super.key});

  @override
  State<MeditationTherapyWidget> createState() =>
      _MeditationTherapyWidgetState();
}

class _MeditationTherapyWidgetState extends State<MeditationTherapyWidget>
    with TickerProviderStateMixin {
  // --- 호흡 명상 상태 관리 ---
  late AnimationController _breathingController;
  late Animation<double> _bubbleSizeAnimation;
  late Animation<double> _glowAnimation;
  int _breathStage =
      0; // 0: 들이쉬기(Inhale), 1: 멈추기(Hold), 2: 내쉬기(Exhale), 3: 멈추기(Hold)
  bool _isBreathingActive = false;
  Timer? _countdownTimer;
  int _secondsLeftInStage = 4;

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
  }

  @override
  void dispose() {
    _breathingController.dispose();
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.tr('therapy.title'),
                    style: SegaTextStyles.h6.copyWith(
                      color: _c.heading,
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
                  child: _buildBreathGuideTab(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- 상자 호흡 훈련 ---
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
}
