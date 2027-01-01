import 'package:easy_localization/easy_localization.dart';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import '../../../game/game_engine.dart';

class DistractionSlasherScreen extends StatefulWidget {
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
  State<DistractionSlasherScreen> createState() =>
      _DistractionSlasherScreenState();
}

class _DistractionSlasherScreenState extends State<DistractionSlasherScreen> {
  late final DistractionSlasherGame _game;

  @override
  void initState() {
    super.initState();
    _game = DistractionSlasherGame(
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
    return AppScaffold(
      title: 'games.slasher'.tr(),
      backIcon: Icons.close,
      body: SafeArea(
        child: Stack(
          children: [
            GameWidget(game: _game),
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
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: SegaSpacing.sm,
                  runSpacing: SegaSpacing.xxs,
                  children: [
                    Text(
                      'games.avoid'.tr(),
                      style: SegaTextStyles.caption.copyWith(
                        color: c.fgDanger,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'games.help'.tr(),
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

  // 게임판이 앱 바탕과 이어져 보이게 한다. 게임 안의 글자색은 다크 팔레트 기준이다.
  @override
  Color backgroundColor() => SegaColorTokens.darkTheme.dark;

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
      text: 'games.zero'.tr(),
      position: Vector2(20, 92),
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
      anchor: Anchor.topRight,
      position: Vector2(size.x - 20, 92),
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

  // 접거나 펼쳐서 폭이 바뀌면 하트와 떨어지던 단어를 화면 안으로 옮긴다.
  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (!isLoaded) return;
    lifeText.x = size.x - 20;
    for (final word in children.whereType<FallWordComponent>()) {
      word.x = min(word.x, size.x - word.width);
    }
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
      text: _wordLabel(item['text'] as String),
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
    scoreText.text = 'games.score'.tr(args: [_engine.score.toString()]);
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

String _wordLabel(String word) => switch (word) {
      '유튜브 📱' => 'games.word_video'.tr(),
      '침대 🛌' => 'games.word_bed'.tr(),
      '넷플릭스 🎬' => 'games.word_netflix'.tr(),
      '인스타 📸' => 'games.word_photo'.tr(),
      '꿀잠 💤' => 'games.word_nap'.tr(),
      '웹툰 💻' => 'games.word_webtoon'.tr(),
      '게임 🎮' => 'games.word_games'.tr(),
      '코딩 💻' => 'games.word_code'.tr(),
      '공부 📝' => 'games.word_study'.tr(),
      '독서 📖' => 'games.word_read'.tr(),
      '러닝 👟' => 'games.word_run'.tr(),
      '울동 🏃' => 'games.word_exercise'.tr(),
      '영양제 💊' => 'games.word_vitamins'.tr(),
      '기획 📐' => 'games.word_plan'.tr(),
      _ => word,
    };
