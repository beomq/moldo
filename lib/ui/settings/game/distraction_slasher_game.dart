import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import '../../../game/game_engine.dart';

class DistractionSlasherScreen extends StatelessWidget {
  final String groupId;
  final String myUid;
  final Function(int score) onGameComplete;

  const DistractionSlasherScreen({
    super.key,
    required this.groupId,
    required this.myUid,
    required this.onGameComplete,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final game = DistractionSlasherGame(
      onFinished: (score) {
        onGameComplete(score);
        Navigator.pop(context);
      },
    );

    return Scaffold(
      backgroundColor: c.neutralPrimary,
      appBar: AppBar(
        backgroundColor: c.neutralPrimaryMedium,
        elevation: 0,
        iconTheme: IconThemeData(color: c.heading),
        title: Text(
          '잡념 브레이커 ⚔️',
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
            GameWidget(game: game),
            // 게임 내 안내 가이드 오버레이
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
                  border: Border.all(color: c.cyan.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '🔴 잡념(유튜브/침대): 탭하여 격파!',
                      style: SegaTextStyles.caption.copyWith(
                        color: c.fgDanger,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '🟢 몰입(코딩/독서): 통과시키기!',
                      style: SegaTextStyles.caption.copyWith(
                        color: c.fgSuccess,
                        fontWeight: FontWeight.bold,
                      ),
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

class DistractionSlasherGame extends FlameGame {
  final Function(int score) onFinished;

  DistractionSlasherGame({required this.onFinished});

  late TextComponent scoreText;
  late TextComponent lifeText;

  final DistractionSlasherEngine _engine = DistractionSlasherEngine();
  double spawnTimer = 0.0;

  SegaColorTokens get _c => SegaColorTokens.darkTheme;

  @override
  Future<void> onLoad() async {
    super.onLoad();

    // 스코어 텍스트 컴포넌트 탑재
    scoreText = TextComponent(
      text: '점수: 0',
      position: Vector2(20, 80),
      textRenderer: TextPaint(
        style: TextStyle(
          color: _c.cyan,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          fontFamily: 'NeoDunggeunmoPro',
        ),
      ),
    );
    add(scoreText);

    // 하트 라이프 컴포넌트 탑재
    lifeText = TextComponent(
      text: '❤️ ❤️ ❤️',
      position: Vector2(size.x - 140, 80),
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Colors.redAccent,
          fontSize: 20,
          fontFamily: 'NeoDunggeunmoPro',
        ),
      ),
    );
    add(lifeText);
  }

  @override
  void update(double dt) {
    super.update(dt);

    if (_engine.isGameOver) return;

    spawnTimer += dt;
    if (spawnTimer >= _engine.spawnInterval) {
      spawnTimer = 0.0;
      _spawnWord();
    }
  }

  void _spawnWord() {
    final item = _engine.spawnWord(size.x);

    final wordComponent = FallWordComponent(
      text: item['text'] as String,
      isDistraction: item['isDistraction'] as bool,
      speed: item['speed'] as double,
      position: Vector2(item['x'] as double, 140.0),
      onMiss: () {
        _engine.onMiss(item['isDistraction'] as bool);
        _updateUI();
      },
      onHit: () {
        _engine.onHit(item['isDistraction'] as bool);
        _updateUI();
      },
    );
    add(wordComponent);
  }

  void _updateUI() {
    scoreText.text = '점수: ${_engine.score}';
    lifeText.text = _engine.getLifeText();
    if (_engine.isGameOver) {
      _gameOver();
    }
  }

  void _gameOver() {
    // 하위 모든 단어 컴포넌트 멈춤
    children.whereType<FallWordComponent>().forEach((comp) {
      comp.speed = 0;
    });

    onFinished(_engine.score);
  }
}

class FallWordComponent extends PositionComponent with TapCallbacks {
  final String text;
  final bool isDistraction;
  double speed;
  final VoidCallback onMiss;
  final VoidCallback onHit;

  late TextComponent wordText;
  bool isSliced = false;

  FallWordComponent({
    required this.text,
    required this.isDistraction,
    required this.speed,
    required Vector2 position,
    required this.onMiss,
    required this.onHit,
  }) : super(position: position, size: Vector2(100, 36));

  SegaColorTokens get _c => SegaColorTokens.darkTheme;

  @override
  Future<void> onLoad() async {
    super.onLoad();

    wordText = TextComponent(
      text: text,
      textRenderer: TextPaint(
        style: TextStyle(
          color: isDistraction ? _c.fgDangerStrong : _c.fgSuccessStrong,
          fontSize: 13.5,
          fontWeight: FontWeight.bold,
          fontFamily: 'NeoDunggeunmoPro',
        ),
      ),
      position: Vector2(8, 8),
    );
    add(wordText);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final rect = Rect.fromLTWH(0, 0, size.x, size.y);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));

    // 배경 박스 렌더링
    canvas.drawRRect(
        rrect,
        Paint()
          ..color = isDistraction
              ? _c.danger.withValues(alpha: 0.08)
              : _c.success.withValues(alpha: 0.08));
    canvas.drawRRect(
        rrect,
        Paint()
          ..color = isDistraction
              ? _c.danger.withValues(alpha: 0.3)
              : _c.success.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (isSliced) return;

    position.y += speed * dt;

    // 화면 하단을 벗어나면 소멸
    final parentGame = parent as DistractionSlasherGame;
    if (position.y > parentGame.size.y) {
      removeFromParent();
      onMiss();
    }
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    if (isSliced) return;

    isSliced = true;
    onHit();

    // 쪼개짐/격파 이펙트 연출 후 소멸
    wordText.text = '💥';
    Future.delayed(const Duration(milliseconds: 200), () {
      removeFromParent();
    });
  }
}
