import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game/distraction_slasher_game.dart';
import 'package:moldo/ui/settings/game/stroop_matcher_game.dart';
import 'package:moldo/ui/settings/game/breathe_sync_game.dart';
import 'package:moldo/ui/settings/game/card_match_game.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_badge.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

class GameZoneScreen extends StatefulWidget {
  const GameZoneScreen({super.key});

  @override
  State<GameZoneScreen> createState() => _GameZoneScreenState();
}

class _StroopGameInfo {
  final String title;
  final String description;
  final String focusArea;
  final String difficulty;
  final IconData icon;
  final Color themeColor;
  final SegaButtonVariant buttonVariant;
  final SegaBadgeVariant badgeVariant;
  final String localKey;
  final String gameId;

  _StroopGameInfo({
    required this.title,
    required this.description,
    required this.focusArea,
    required this.difficulty,
    required this.icon,
    required this.themeColor,
    required this.buttonVariant,
    required this.badgeVariant,
    required this.localKey,
    required this.gameId,
  });
}

class _GameZoneScreenState extends State<GameZoneScreen> {
  late SocialService _socialService;
  String _myUid = 'local_test_user';
  String? _activeGroupId;
  String _nickname = '몰두 메이트';

  int _slasherBest = 0;
  int _stroopBest = 0;
  int _breatheBest = 0;
  int _matchBest = 0;

  late final List<_StroopGameInfo> _games;

  @override
  void initState() {
    super.initState();
    const c = SegaColorTokens.darkTheme;
    _games = [
      _StroopGameInfo(
        title: '잡념 브레이커 ⚔️',
        description:
            '화면에서 떨어지는 잡념 단어를 탭하여 격파하고, 유익한 단어는 아래로 통과시키세요!',
        focusArea: '순발력 · 잡념 억제',
        difficulty: '쉬움',
        icon: Icons.flash_on,
        themeColor: c.cyan,
        buttonVariant: SegaButtonVariant.brand,
        badgeVariant: SegaBadgeVariant.brand,
        localKey: 'game_high_score_slasher',
        gameId: 'slasher',
      ),
      _StroopGameInfo(
        title: '스트루프 컬러 매처 🧠',
        description:
            '단어가 나타내는 한글 의미와 실제 글자 색상이 일치하는지 O/X를 판단해 보세요!',
        focusArea: '뇌 가소성 · 인지 제어',
        difficulty: '보통',
        icon: Icons.psychology,
        themeColor: c.purple,
        buttonVariant: SegaButtonVariant.secondary,
        badgeVariant: SegaBadgeVariant.secondary,
        localKey: 'game_high_score_stroop',
        gameId: 'stroop',
      ),
      _StroopGameInfo(
        title: '집중 짝맞추기 🧩',
        description:
            '뒤집힌 카드들을 차례로 눌러 똑같은 아이콘의 짝을 맞추고, 단시간 집중력을 한계까지 끌어올리세요!',
        focusArea: '집중기억력 · 시각 대조',
        difficulty: '보통',
        icon: Icons.grid_view_rounded,
        themeColor: c.teal,
        buttonVariant: SegaButtonVariant.tertiary,
        badgeVariant: SegaBadgeVariant.tertiary,
        localKey: 'game_high_score_match',
        gameId: 'match',
      ),
      _StroopGameInfo(
        title: '평온 호흡 플로우 🧘',
        description:
            '일정한 팽창 주기를 갖는 명상 구체가 가장 커져서 가이드 점선에 닿았을 때 정확히 탭하세요!',
        focusArea: '알파파 유도 · 심신 안정',
        difficulty: '어려움 (리듬감)',
        icon: Icons.spa,
        themeColor: c.teal,
        buttonVariant: SegaButtonVariant.quaternary,
        badgeVariant: SegaBadgeVariant.quaternary,
        localKey: 'game_high_score_breathe',
        gameId: 'breathe',
      ),
    ];
    _loadUserDataAndScores();
  }

  Future<void> _loadUserDataAndScores() async {
    final user = FirebaseAuth.instance.currentUser;
    _myUid = user?.uid ?? 'local_test_user';

    _socialService = SocialServiceFactory.create();

    final box = await Hive.openBox('settings_$_myUid');
    _activeGroupId = box.get('active_group_id') as String?;
    _nickname = box.get('nickname', defaultValue: '몰두 메이트') as String;

    setState(() {
      _slasherBest = box.get('game_high_score_slasher', defaultValue: 0) as int;
      _stroopBest = box.get('game_high_score_stroop', defaultValue: 0) as int;
      _breatheBest = box.get('game_high_score_breathe', defaultValue: 0) as int;
      _matchBest = box.get('game_high_score_match', defaultValue: 0) as int;
    });
  }

  Future<void> _updateHighScore(
      String key, int newScore, String gameId, String gameName) async {
    final box = await Hive.openBox('settings_$_myUid');
    final currentBest = box.get(key, defaultValue: 0) as int;

    // 점수 비례 보스 데미지 타격 처리 (P1)
    if (_activeGroupId != null && newScore > 0) {
      final damage = (newScore / 10).floor();
      if (damage > 0) {
        await _socialService.attackBoss(_activeGroupId!, damage, _myUid);
        if (mounted) {
          AppToast.show(context,
              '💥 두뇌 훈련으로 보스에게 $damage 데미지를 입혔습니다!',
              type: AppToastType.success);
        }
      }
    }

    if (newScore > currentBest) {
      await box.put(key, newScore);

      // 상태 갱신
      await _loadUserDataAndScores();

      // 활성화된 그룹이 있다면 스코어 서버에 전송
      if (_activeGroupId != null) {
        await _socialService.reportGameScore(
            _activeGroupId!, _myUid, gameId, newScore);

        // 자랑하기 팝업 호출
        if (mounted) {
          _showShareDialog(gameName, newScore);
        }
      } else {
        if (mounted) {
          AppToast.show(context, '🎉 개인 최고 기록 경신! 💎 $newScore점 달성!',
              type: AppToastType.success);
        }
      }
    } else {
      if (mounted) {
        AppToast.show(
            context,
            '🎮 게임 종료! 획득 점수: $newScore점 (최고 기록: $currentBest점)',
            type: AppToastType.info);
      }
    }
  }

  void _showShareDialog(String gameName, int score) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    showDialog(
      context: context,
      barrierColor: c.dark.withValues(alpha: 0.6),
      builder: (dialogContext) {
        return SegaDialog(
          title: '최고 기록 경신! 🏆',
          body: Text(
            '\'$gameName\'에서 물례 $score점을 기록하여 최고점을 돌파했습니다!\n모임방 멤버들에게 자랑하고 분위기를 띄워볼까요?',
            style: SegaTextStyles.bodySmall.copyWith(color: c.body),
          ),
          actions: [
            SegaButton(
              label: '아니오',
              variant: SegaButtonVariant.ghost,
              onPressed: () => Navigator.pop(dialogContext),
            ),
            SegaButton(
              label: '자랑하기 📣',
              variant: SegaButtonVariant.brand,
              onPressed: () async {
                Navigator.pop(dialogContext);
                final activeGroupId = _activeGroupId;
                if (activeGroupId == null) return;

                final sysMsg =
                    '🚨 몰두 시스템: $_nickname 메이트가 \'$gameName\'에서 $score점을 기록하여 새로운 집중 강자로 등극했습니다! 🏆';
                await _socialService.postGuestbookMessage(
                  activeGroupId,
                  'system',
                  '🚨 몰두 시스템',
                  sysMsg,
                );
                if (!mounted) return;

                AppToast.show(context,
                    '📣 모임방 방명록 피드에 점수를 자랑했습니다!',
                    type: AppToastType.success);
              },
            ),
          ],
        );
      },
    );
  }

  void _startGame(_StroopGameInfo gameInfo) {
    Widget gameScreen;
    if (gameInfo.gameId == 'slasher') {
      gameScreen = DistractionSlasherScreen(
        groupId: _activeGroupId ?? 'none',
        myUid: _myUid,
        onGameComplete: (score) => _updateHighScore(
            gameInfo.localKey, score, gameInfo.gameId, gameInfo.title),
      );
    } else if (gameInfo.gameId == 'stroop') {
      gameScreen = StroopMatcherScreen(
        groupId: _activeGroupId ?? 'none',
        myUid: _myUid,
        onGameComplete: (score) => _updateHighScore(
            gameInfo.localKey, score, gameInfo.gameId, gameInfo.title),
      );
    } else if (gameInfo.gameId == 'match') {
      gameScreen = CardMatchScreen(
        groupId: _activeGroupId ?? 'none',
        myUid: _myUid,
        onGameComplete: (score) => _updateHighScore(
            gameInfo.localKey, score, gameInfo.gameId, gameInfo.title),
      );
    } else {
      gameScreen = BreatheSyncScreen(
        groupId: _activeGroupId ?? 'none',
        myUid: _myUid,
        onGameComplete: (score) => _updateHighScore(
            gameInfo.localKey, score, gameInfo.gameId, gameInfo.title),
      );
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => gameScreen),
    );
  }

  int _getBestScore(String key) {
    if (key == 'game_high_score_slasher') return _slasherBest;
    if (key == 'game_high_score_stroop') return _stroopBest;
    if (key == 'game_high_score_match') return _matchBest;
    return _breatheBest;
  }

  Color _cardBackgroundColor(int index, SegaColorTokens c) {
    return c.neutralPrimaryMedium;
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.dark,
      appBar: AppBar(
        backgroundColor: c.dark,
        elevation: 0,
        iconTheme: IconThemeData(color: c.heading),
        title: Text(
          '집중 인지 훈련 센터 🎮',
          style: SegaTextStyles.pixelH4.copyWith(
            color: c.heading,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(SegaSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegaCard(
              backgroundColor: c.neutralPrimaryMedium,
              border: Border.all(color: c.borderBrand, width: 1),
              child: Row(
                children: [
                  Icon(Icons.insights, color: c.cyan, size: 28),
                  const SizedBox(width: SegaSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '하루 5분, 집중 근육 트레이닝',
                          style: SegaTextStyles.bodySmall.copyWith(
                            color: c.heading,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: SegaSpacing.xxs),
                        Text(
                          '다양한 집중 게임으로 인지 억제력과 호흡 동기화를 훈련해 최고의 상태를 유지하세요!',
                          style: SegaTextStyles.caption.copyWith(color: c.body),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: SegaSpacing.lg),
            Text(
              '트레이닝 코스',
              style: SegaTextStyles.pixelH4.copyWith(
                color: c.heading,
              ),
            ),
            const SizedBox(height: SegaSpacing.sm),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _games.length,
              separatorBuilder: (_, __) => const SizedBox(height: SegaSpacing.sm),
              itemBuilder: (context, index) {
                final game = _games[index];
                final bestScore = _getBestScore(game.localKey);
                final cardBg = _cardBackgroundColor(index, c);
                return SegaCard(
                  backgroundColor: cardBg,
                  border: Border.all(color: game.themeColor.withValues(alpha: 0.5), width: 1),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(SegaSpacing.xs),
                                decoration: BoxDecoration(
                                  color: game.themeColor.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(game.icon,
                                    color: game.themeColor, size: 20),
                              ),
                              const SizedBox(width: SegaSpacing.xs),
                              Text(
                                game.title,
                                style: SegaTextStyles.bodySmall.copyWith(
                                  color: c.heading,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          SegaBadge(
                            label: '최고점: $bestScore',
                            variant: game.badgeVariant,
                            size: SegaBadgeSize.defaultSize,
                          ),
                        ],
                      ),
                      const SizedBox(height: SegaSpacing.sm),
                      Text(
                        game.description,
                        style: SegaTextStyles.caption.copyWith(color: c.body),
                      ),
                      const SizedBox(height: SegaSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: SegaSpacing.xs,
                              runSpacing: SegaSpacing.xs,
                              children: [
                                SegaBadge(
                                  label: game.focusArea,
                                  variant: SegaBadgeVariant.gray,
                                  size: SegaBadgeSize.defaultSize,
                                ),
                                SegaBadge(
                                  label: '난이도: ${game.difficulty}',
                                  variant: game.badgeVariant,
                                  size: SegaBadgeSize.defaultSize,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: SegaSpacing.xs),
                          SegaButton(
                            label: '시작',
                            variant: game.buttonVariant,
                            size: SegaButtonSize.sm,
                            icon: const Icon(Icons.play_arrow, size: 16),
                            onPressed: () => _startGame(game),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
