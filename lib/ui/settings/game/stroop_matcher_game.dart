import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import '../../../game/game_engine.dart';

class StroopMatcherScreen extends StatefulWidget {
  final String groupId;
  final String myUid;
  final Function(int score) onGameComplete;

  const StroopMatcherScreen({
    super.key,
    required this.groupId,
    required this.myUid,
    required this.onGameComplete,
  });

  @override
  State<StroopMatcherScreen> createState() => _StroopMatcherScreenState();
}

class _StroopMatcherScreenState extends State<StroopMatcherScreen> {
  late StroopMatcherGame _game;

  @override
  void initState() {
    super.initState();
    _game = StroopMatcherGame(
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
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.neutralPrimary,
      appBar: AppBar(
        backgroundColor: c.neutralPrimaryMedium,
        elevation: 0,
        iconTheme: IconThemeData(color: c.heading),
        title: Text(
          '스트루프 컬러 매처 🧠',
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
                'hud': (context, StroopMatcherGame game) {
                  return ValueListenableBuilder<int>(
                    valueListenable: game.scoreNotifier,
                    builder: (context, score, child) {
                      return ValueListenableBuilder<int>(
                        valueListenable: game.livesNotifier,
                        builder: (context, lives, child) {
                          return Positioned(
                            top: 80,
                            left: 20,
                            right: 20,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '점수: $score',
                                  style:
                                      SegaTextStyles.pixelNumberSmall.copyWith(
                                    color: c.cyan,
                                  ),
                                ),
                                Row(
                                  children: List.generate(3, (index) {
                                    return Icon(
                                      index < lives
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      color: c.fgDanger,
                                      size: 24,
                                    );
                                  }),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  );
                },
                'controls': (context, StroopMatcherGame game) {
                  return Positioned(
                    bottom: 60,
                    left: 30,
                    right: 30,
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => game.checkAnswer(false),
                            child: Container(
                              height: 70,
                              decoration: BoxDecoration(
                                color: _c.dangerSoft,
                                borderRadius: BorderRadius.zero,
                                border: Border.all(
                                  color: _c.danger,
                                  width: SegaSpacing.borderEmphasis,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '다름 (X)',
                                  style: SegaTextStyles.body.copyWith(
                                    color: _c.fgDanger,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 24),
                        Expanded(
                          child: InkWell(
                            onTap: () => game.checkAnswer(true),
                            child: Container(
                              height: 70,
                              decoration: BoxDecoration(
                                color: _c.neutralPrimarySoft,
                                borderRadius: BorderRadius.zero,
                                border: Border.all(
                                  color: _c.success,
                                  width: SegaSpacing.borderEmphasis,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '같음 (O)',
                                  style: SegaTextStyles.body.copyWith(
                                    color: _c.fgSuccess,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              },
              initialActiveOverlays: const ['hud', 'controls'],
            ),
            // 가이드 문구 오버레이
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
                  color: c.neutralPrimaryMedium.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: c.cyan.withValues(alpha: 0.2)),
                ),
                child: Center(
                  child: Text(
                    '⚠️ 단어의 [뜻]과 글자의 [색상]이 일치하는지 판단하세요!',
                    textAlign: TextAlign.center,
                    style: SegaTextStyles.caption.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  SegaColorTokens get _c => SegaColorTokens.darkTheme;
}

class StroopMatcherGame extends FlameGame {
  final Function(int score) onFinished;

  StroopMatcherGame({required this.onFinished});

  final scoreNotifier = ValueNotifier<int>(0);
  final livesNotifier = ValueNotifier<int>(3);

  final StroopMatcherEngine _engine = StroopMatcherEngine();

  final List<Color> colors = [
    Colors.red,
    Colors.green,
    Colors.blue,
    Colors.yellow
  ];

  late TextComponent wordComponent;
  late TimerBarComponent timerBar;

  double currentTimer = 3.0;

  @override
  Future<void> onLoad() async {
    super.onLoad();

    // 단어 표시 텍스트 컴포넌트 추가
    wordComponent = TextComponent(
      text: '',
      anchor: Anchor.center,
      position: Vector2(size.x / 2, size.y / 2 - 40),
      textRenderer: TextPaint(
        style: const TextStyle(
          fontSize: 48,
          fontWeight: FontWeight.bold,
          fontFamily: 'NeoDunggeunmoPro',
        ),
      ),
    );
    add(wordComponent);

    // 타이머 바 컴포넌트 추가
    timerBar = TimerBarComponent(
      position: Vector2(40, size.y / 2 + 50),
      barWidth: size.x - 80,
    );
    add(timerBar);

    _nextRound();
  }

  void _nextRound() {
    if (_engine.isGameOver) return;

    _engine.nextRound();

    wordComponent.text = _engine.words[_engine.currentWordIndex];
    wordComponent.textRenderer = TextPaint(
      style: TextStyle(
        color: colors[_engine.currentColorIndex],
        fontSize: 48,
        fontWeight: FontWeight.bold,
        fontFamily: 'NeoDunggeunmoPro',
      ),
    );

    currentTimer = _engine.timeLimit;
    timerBar.maxTime = currentTimer;
    timerBar.progress = 1.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_engine.isGameOver) return;

    currentTimer -= dt;
    if (currentTimer <= 0) {
      currentTimer = 0;
      _engine.onTimeout();
      _updateLives();
    } else {
      timerBar.progress = currentTimer / timerBar.maxTime;
    }
  }

  void checkAnswer(bool chosenSame) {
    if (_engine.isGameOver) return;

    final correct = _engine.checkAnswer(chosenSame);
    if (correct) {
      scoreNotifier.value = _engine.score;
      _nextRound();
    } else {
      _updateLives();
    }
  }

  void _updateLives() {
    livesNotifier.value = _engine.lives;
    if (_engine.isGameOver) {
      _endGame();
    } else {
      _nextRound();
    }
  }

  void _endGame() {
    onFinished(_engine.score);
  }
}

class TimerBarComponent extends PositionComponent {
  final double barWidth;
  double maxTime = 3.0;
  double progress = 1.0;

  TimerBarComponent({
    required Vector2 position,
    required this.barWidth,
  }) : super(position: position, size: Vector2(barWidth, 12));

  SegaColorTokens get _c => SegaColorTokens.darkTheme;

  @override
  void render(Canvas canvas) {
    super.render(canvas);

    // 타이머 배경
    final bgPaint = Paint()..color = _c.neutralPrimaryStrong;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, barWidth, size.y),
        const Radius.circular(6),
      ),
      bgPaint,
    );

    // 현재 남은 시간 바
    final barPaint = Paint()..color = progress > 0.4 ? _c.cyan : _c.danger;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, barWidth * progress, size.y),
        const Radius.circular(6),
      ),
      barPaint,
    );
  }
}
