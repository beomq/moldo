import 'dart:math';
import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import '../../../game/game_engine.dart';

class BreatheSyncScreen extends StatefulWidget {
  final String groupId;
  final String myUid;
  final Function(int score) onGameComplete;

  const BreatheSyncScreen({
    super.key,
    required this.groupId,
    required this.myUid,
    required this.onGameComplete,
  });

  @override
  State<BreatheSyncScreen> createState() => _BreatheSyncScreenState();
}

class _BreatheSyncScreenState extends State<BreatheSyncScreen> {
  late BreatheSyncGame _game;

  @override
  void initState() {
    super.initState();
    _game = BreatheSyncGame(
      onFinished: (score) {
        widget.onGameComplete(score);
        if (mounted) {
          Navigator.pop(context);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.neutralPrimary,
      appBar: AppBar(
        backgroundColor: c.neutralPrimaryMedium,
        elevation: 0,
        iconTheme: IconThemeData(color: c.heading),
        title: Text(
          '평온 호흡 플로우 🧘',
          style: SegaTextStyles.pixelH4.copyWith(
            color: c.heading,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            GameWidget(
              game: _game,
              overlayBuilderMap: {
                'hud': (context, BreatheSyncGame game) {
                  return ValueListenableBuilder<int>(
                    valueListenable: game.scoreNotifier,
                    builder: (context, score, child) {
                      return ValueListenableBuilder<int>(
                        valueListenable: game.countNotifier,
                        builder: (context, count, child) {
                          return Positioned(
                            top: 80,
                            left: 20,
                            right: 20,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '호흡 점수: $score',
                                  style:
                                      SegaTextStyles.pixelNumberSmall.copyWith(
                                    color: c.teal,
                                  ),
                                ),
                                Text(
                                  '남은 횟수: ${10 - count}/10',
                                  style:
                                      SegaTextStyles.pixelNumberSmall.copyWith(
                                    color: c.heading,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  );
                },
                'feedback': (context, BreatheSyncGame game) {
                  return ValueListenableBuilder<String>(
                    valueListenable: game.feedbackNotifier,
                    builder: (context, feedback, child) {
                      if (feedback.isEmpty) return const SizedBox.shrink();
                      return Positioned(
                        top: size.height / 2 - 160,
                        left: 20,
                        right: 20,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 8),
                            decoration: BoxDecoration(
                              color: c.neutralPrimarySoft,
                              borderRadius: BorderRadius.zero,
                              border: Border.all(color: c.tertiaryBrand),
                            ),
                            child: Text(
                              feedback,
                              style: SegaTextStyles.h6.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
                'tap_area': (context, BreatheSyncGame game) {
                  return Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (_) => game.onTapScreen(),
                      child: Center(
                        child: Text(
                          '구체가 가이드 라인에 맞닿았을 때 화면을 탭하세요!',
                          style: SegaTextStyles.caption
                              .copyWith(color: c.bodySubtle),
                        ),
                      ),
                    ),
                  );
                },
              },
              initialActiveOverlays: const ['hud', 'feedback', 'tap_area'],
            ),
            // 명상 호흡 가이드 설명창
            Positioned(
              top: SegaSpacing.sm,
              left: SegaSpacing.sm,
              right: SegaSpacing.sm,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: SegaSpacing.sm,
                  vertical: SegaSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: c.neutralPrimaryMedium.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: c.teal.withValues(alpha: 0.2)),
                ),
                child: Column(
                  children: [
                    Text(
                      '🌬️ 들숨과 날숨에 맞춰 팽창/수축하는 녹색 구체에 집중하세요.',
                      textAlign: TextAlign.center,
                      style: SegaTextStyles.caption.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: SegaSpacing.xxs),
                    Text(
                      '구체가 가장 바깥 점선 가이드에 완벽히 정렬되었을 때 탭!',
                      textAlign: TextAlign.center,
                      style: SegaTextStyles.caption.copyWith(color: c.teal),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BreatheSyncGame extends FlameGame {
  final Function(int score) onFinished;

  BreatheSyncGame({required this.onFinished});

  final scoreNotifier = ValueNotifier<int>(0);
  final countNotifier = ValueNotifier<int>(0);
  final feedbackNotifier = ValueNotifier<String>('');

  final BreatheSyncEngine _engine = BreatheSyncEngine();

  late BreatheSphereComponent sphere;
  late GuideCircleComponent guide;

  double timer = 0.0;

  @override
  Future<void> onLoad() async {
    super.onLoad();

    // 점선 가이드 원 컴포넌트 추가
    guide = GuideCircleComponent(
      position: Vector2(size.x / 2, size.y / 2),
      radius: 120,
    );
    add(guide);

    // 호흡 구체 컴포넌트 추가
    sphere = BreatheSphereComponent(
      position: Vector2(size.x / 2, size.y / 2),
      minRadius: 30,
      maxRadius: 120,
    );
    add(sphere);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_engine.isGameOver) return;

    timer += dt;
    final double ratio = _engine.calculateRadiusRatio(timer);
    sphere.currentRadius =
        sphere.minRadius + (sphere.maxRadius - sphere.minRadius) * ratio;

    sphere.labelText =
        _engine.isInhaling(timer) ? '들숨 (Inhale) 🌬️' : '날숨 (Exhale) 💨';
  }

  void onTapScreen() {
    if (_engine.isGameOver) return;

    final double ratio = (sphere.currentRadius - sphere.minRadius) /
        (sphere.maxRadius - sphere.minRadius);

    final result = _engine.onTap(ratio);

    scoreNotifier.value = _engine.score;
    countNotifier.value = _engine.tapCount;
    feedbackNotifier.value = result.feedback;

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!_engine.isGameOver) {
        feedbackNotifier.value = '';
      }
    });

    if (result.isGameComplete) {
      _endGame();
    }
  }

  void _endGame() {
    feedbackNotifier.value = '명상 훈련 완료 🧘';
    Future.delayed(const Duration(milliseconds: 1500), () {
      onFinished(scoreNotifier.value);
    });
  }
}

class BreatheSphereComponent extends PositionComponent {
  final double minRadius;
  final double maxRadius;
  double currentRadius = 30.0;
  String labelText = '';

  BreatheSphereComponent({
    required Vector2 position,
    required this.minRadius,
    required this.maxRadius,
  }) : super(position: position);

  SegaColorTokens get _c => SegaColorTokens.darkTheme;

  @override
  void render(Canvas canvas) {
    super.render(canvas);

    // 그라데이션이 적용된 명상 구체 렌더링
    const center = Offset(0, 0);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          _c.tertiaryBrand.withValues(alpha: 0.6),
          _c.teal.withValues(alpha: 0.2),
          Colors.transparent,
        ],
        stops: const [0.1, 0.7, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: currentRadius))
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, currentRadius, paint);

    // 구체 난제 테두리 데코
    final borderPaint = Paint()
      ..color = _c.tertiaryBrand.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, currentRadius * 0.9, borderPaint);

    // 중앙의 명상 텍스트
    final textPainter = TextPainter(
      text: TextSpan(
        text: labelText,
        style: TextStyle(
          color: _c.tertiaryBrand,
          fontSize: 13,
          fontWeight: FontWeight.bold,
          fontFamily: 'NeoDunggeunmoPro',
          shadows: const [
            Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(1, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(-textPainter.width / 2, -textPainter.height / 2),
    );
  }
}

class GuideCircleComponent extends PositionComponent {
  final double radius;

  GuideCircleComponent({
    required Vector2 position,
    required this.radius,
  }) : super(position: position);

  SegaColorTokens get _c => SegaColorTokens.darkTheme;

  @override
  void render(Canvas canvas) {
    super.render(canvas);

    final paint = Paint()
      ..color = _c.tertiaryBrand.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    // 점선 느낌의 호흡 가이드 서클을 다수의 호(Arc)로 나누어 드로잉
    const int dashCount = 36;
    const center = Offset(0, 0);
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (int i = 0; i < dashCount; i++) {
      double startAngle = (i * 2 * pi) / dashCount;
      double sweepAngle = pi / dashCount; // 틈새 주기
      canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
    }
  }
}
