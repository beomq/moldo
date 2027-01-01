import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game/distraction_slasher_game.dart';
import 'package:moldo/ui/settings/game/stroop_matcher_game.dart';
import 'package:moldo/ui/settings/game/breathe_sync_game.dart';
import 'package:moldo/ui/settings/game/card_match_game.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_badge.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';

class GameZoneScreen extends StatefulWidget {
  const GameZoneScreen({super.key, this.groupId, this.socialService});

  /// 모임에서 열면 그 모임의 게임 랭킹에 점수를 올린다.
  final String? groupId;
  final SocialService? socialService;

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
  String _myUid = 'local_test_user';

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
        title: 'games.slasher'.tr(),
        description: 'games.slasher_info'.tr(),
        focusArea: 'games.slasher_focus'.tr(),
        difficulty: 'games.easy'.tr(),
        icon: Icons.flash_on,
        themeColor: c.cyan,
        buttonVariant: SegaButtonVariant.brand,
        badgeVariant: SegaBadgeVariant.brand,
        localKey: 'game_high_score_slasher',
        gameId: 'slasher',
      ),
      _StroopGameInfo(
        title: 'games.stroop'.tr(),
        description: 'games.stroop_info'.tr(),
        focusArea: 'games.stroop_focus'.tr(),
        difficulty: 'timer_ui.score_normal'.tr(),
        icon: Icons.psychology,
        themeColor: c.purple,
        buttonVariant: SegaButtonVariant.secondary,
        badgeVariant: SegaBadgeVariant.secondary,
        localKey: 'game_high_score_stroop',
        gameId: 'stroop',
      ),
      _StroopGameInfo(
        title: 'games.cards'.tr(),
        description: 'games.cards_info'.tr(),
        focusArea: 'games.cards_focus'.tr(),
        difficulty: 'timer_ui.score_normal'.tr(),
        icon: Icons.grid_view_rounded,
        themeColor: c.teal,
        buttonVariant: SegaButtonVariant.tertiary,
        badgeVariant: SegaBadgeVariant.tertiary,
        localKey: 'game_high_score_match',
        gameId: 'match',
      ),
      _StroopGameInfo(
        title: 'games.breath'.tr(),
        description: 'games.breath_info'.tr(),
        focusArea: 'games.breath_focus'.tr(),
        difficulty: 'games.hard'.tr(),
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
    _myUid = currentUserUid;

    final box = await Hive.openBox('settings_$_myUid');
    if (!mounted) return;

    setState(() {
      _slasherBest = box.get('game_high_score_slasher', defaultValue: 0) as int;
      _stroopBest = box.get('game_high_score_stroop', defaultValue: 0) as int;
      _breatheBest = box.get('game_high_score_breathe', defaultValue: 0) as int;
      _matchBest = box.get('game_high_score_match', defaultValue: 0) as int;
    });
  }

  Future<void> _reportScore(String gameId, int score) async {
    final groupId = widget.groupId;
    // 모임의 게임 랭킹에 있는 종목만 올린다.
    if (groupId == null ||
        !const {'slasher', 'stroop', 'breathe'}.contains(gameId)) {
      return;
    }
    try {
      await (widget.socialService ?? SocialServiceFactory.create())
          .reportGameScore(groupId, _myUid, gameId, score);
    } on Object catch (error) {
      debugPrint('[GameScore] 랭킹 반영 실패: $error');
      if (!mounted) return;
      AppToast.show(context, 'games.score_error'.tr(),
          type: AppToastType.error);
    }
  }

  Future<void> _finishGame(_StroopGameInfo game, int score) async {
    // 화면을 나가도 올라가게, 기록 저장을 기다리기 전에 보내기 시작한다.
    final reported = _reportScore(game.gameId, score);
    await _updateHighScore(game.localKey, score);
    await reported;
  }

  Future<void> _updateHighScore(String key, int newScore) async {
    final box = await Hive.openBox('settings_$_myUid');
    final currentBest = box.get(key, defaultValue: 0) as int;

    if (newScore > currentBest) {
      await box.put(key, newScore);
      await _loadUserDataAndScores();
      if (mounted) {
        AppToast.show(context, 'games.best_new'.tr(args: [newScore.toString()]),
            type: AppToastType.success);
      }
    } else {
      if (mounted) {
        AppToast.show(
            context,
            'games.game_over'
                .tr(args: [newScore.toString(), currentBest.toString()]),
            type: AppToastType.info);
      }
    }
  }

  void _startGame(_StroopGameInfo gameInfo) {
    Widget gameScreen;
    if (gameInfo.gameId == 'slasher') {
      gameScreen = DistractionSlasherScreen(
        groupId: 'none',
        myUid: _myUid,
        onGameComplete: (score) => _finishGame(gameInfo, score),
      );
    } else if (gameInfo.gameId == 'stroop') {
      gameScreen = StroopMatcherScreen(
        groupId: 'none',
        myUid: _myUid,
        onGameComplete: (score) => _finishGame(gameInfo, score),
      );
    } else if (gameInfo.gameId == 'match') {
      gameScreen = CardMatchScreen(
        groupId: 'none',
        myUid: _myUid,
        onGameComplete: (score) => _finishGame(gameInfo, score),
      );
    } else {
      gameScreen = BreatheSyncScreen(
        groupId: 'none',
        myUid: _myUid,
        onGameComplete: (score) => _finishGame(gameInfo, score),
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
    return AppScaffold(
      title: 'games.title'.tr(),
      body: AppCardList(
        header: Column(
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
                          'games.subtitle'.tr(),
                          style: SegaTextStyles.bodySmall.copyWith(
                            color: c.heading,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: SegaSpacing.xxs),
                        Text(
                          'games.intro'.tr(),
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
              'games.courses'.tr(),
              style: SegaTextStyles.pixelH4.copyWith(
                color: c.heading,
              ),
            ),
          ],
        ),
        itemCount: _games.length,
        itemBuilder: (context, index) {
          final game = _games[index];
          final bestScore = _getBestScore(game.localKey);
          final cardBg = _cardBackgroundColor(index, c);
          return SegaCard(
            backgroundColor: cardBg,
            border: Border.all(
                color: game.themeColor.withValues(alpha: 0.5), width: 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: SegaSpacing.xs,
                    runSpacing: SegaSpacing.xs,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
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
                          Flexible(
                            child: Text(
                              game.title,
                              style: SegaTextStyles.bodySmall.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SegaBadge(
                        label:
                            'games.high_score'.tr(args: [bestScore.toString()]),
                        variant: game.badgeVariant,
                        size: SegaBadgeSize.defaultSize,
                      ),
                    ],
                  ),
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
                            label: 'games.difficulty'
                                .tr(args: [game.difficulty.toString()]),
                            variant: game.badgeVariant,
                            size: SegaBadgeSize.defaultSize,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: SegaSpacing.xs),
                    SegaButton(
                      label: 'games.go'.tr(),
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
    );
  }
}
