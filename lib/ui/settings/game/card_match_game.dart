import 'package:easy_localization/easy_localization.dart';
import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import '../../../game/game_engine.dart';

class CardMatchScreen extends StatefulWidget {
  final String groupId;
  final String myUid;
  final Function(int score) onGameComplete;

  const CardMatchScreen({
    super.key,
    required this.groupId,
    required this.myUid,
    required this.onGameComplete,
  });

  @override
  State<CardMatchScreen> createState() => _CardMatchScreenState();
}

class _CardMatchScreenState extends State<CardMatchScreen> {
  final CardMatchEngine _engine = CardMatchEngine();
  Timer? _gameTimer;

  @override
  void initState() {
    super.initState();
    _startNewGame();
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    super.dispose();
  }

  void _startNewGame() {
    _engine.startNewGame();
    _gameTimer?.cancel();
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_engine.isGameOver || _engine.isGameCleared) {
        timer.cancel();
        return;
      }
      _engine.tick();
      if (_engine.isGameOver) {
        _gameOver(isTimeout: true);
        return;
      }
      setState(() {});
    });
    setState(() {});
  }

  void _onCardTap(int index) {
    final result = _engine.selectCard(index);
    if (result.affectedIndices.isEmpty) return;
    setState(() {});
    if (result.isBusy) {
      _checkMatch();
    }
  }

  void _checkMatch() async {
    final first = _engine.firstSelectedIndex!;
    final second = _engine.secondSelectedIndex!;
    final bool isMatch =
        _engine.cards[first].symbol == _engine.cards[second].symbol;

    if (isMatch) {
      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      final result = _engine.checkMatch();
      setState(() {});
      if (result.isGameCleared) {
        _gameClear();
      }
    } else {
      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      final result = _engine.checkMatch();
      setState(() {});
      if (result.isGameOver) {
        _gameOver(isTimeout: false);
      }
    }
  }

  void _gameOver({required bool isTimeout}) {
    if (_engine.isGameCleared) return;
    _gameTimer?.cancel();
    widget.onGameComplete(_engine.score);
    setState(() {});
  }

  void _gameClear() {
    if (_engine.isGameOver) return;
    _gameTimer?.cancel();
    widget.onGameComplete(_engine.score);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return AppScaffold(
      title: 'games.cards'.tr(),
      backIcon: Icons.close,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(SegaSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. 게임 가이드 및 현황 대시보드
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: SegaSpacing.sm,
                  vertical: SegaSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: c.neutralPrimaryMedium,
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: c.cyan.withValues(alpha: 0.15)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SCORE',
                            style: SegaTextStyles.caption.copyWith(
                              color: c.bodySubtle,
                              fontWeight: FontWeight.bold,
                            )),
                        const SizedBox(height: SegaSpacing.xxs),
                        Text(
                          '${_engine.score} P',
                          style: SegaTextStyles.pixelNumberSmall.copyWith(
                            color: c.cyan,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      children: [
                        Text('LIMIT TIME',
                            style: SegaTextStyles.caption.copyWith(
                              color: c.bodySubtle,
                              fontWeight: FontWeight.bold,
                            )),
                        const SizedBox(height: SegaSpacing.xxs),
                        Text(
                          'games.seconds'
                              .tr(args: [_engine.timeRemaining.toString()]),
                          style: SegaTextStyles.pixelNumberSmall.copyWith(
                            color: _engine.timeRemaining < 15
                                ? c.fgDanger
                                : c.heading,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('LIVES',
                            style: SegaTextStyles.caption.copyWith(
                              color: c.bodySubtle,
                              fontWeight: FontWeight.bold,
                            )),
                        const SizedBox(height: SegaSpacing.xxs),
                        Row(
                          children: List.generate(3, (i) {
                            return Icon(
                              Icons.favorite_rounded,
                              color: i < _engine.lives
                                  ? c.fgDanger
                                  : c.heading.withValues(alpha: 0.1),
                              size: 18,
                            );
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SegaSpacing.lg),

              // 2. 카드 게임판. 모든 줄이 스크롤 없이 보이도록 칸 높이를 맞춘다.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = 12.0;
                    final columns =
                        AppPageBody.fitsTwoColumns(constraints.maxWidth)
                            ? 8
                            : 4;
                    final rows = (_engine.cards.length / columns).ceil();
                    final cardWidth =
                        (constraints.maxWidth - gap * (columns - 1)) / columns;
                    final cardHeight =
                        (constraints.maxHeight - gap * (rows - 1)) / rows;
                    return Center(
                      child: GridView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: gap,
                          mainAxisSpacing: gap,
                          mainAxisExtent: max(0, min(cardWidth, cardHeight)),
                        ),
                        itemCount: _engine.cards.length,
                        itemBuilder: (context, index) {
                          final card = _engine.cards[index];
                          return _CardItemWidget(
                            card: card,
                            onTap: () => _onCardTap(index),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: SegaSpacing.md),

              // 3. 게임 오버 / 클리어 연출 영역
              if (_engine.isGameOver || _engine.isGameCleared) ...[
                Container(
                  padding: const EdgeInsets.all(SegaSpacing.sm),
                  decoration: BoxDecoration(
                    color: _engine.isGameCleared
                        ? c.neutralPrimarySoft
                        : c.dangerSoft,
                    borderRadius: BorderRadius.zero,
                    border: Border.all(
                      color: _engine.isGameCleared
                          ? c.borderSuccess
                          : c.borderDanger,
                      width: SegaSpacing.borderDefault,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _engine.isGameCleared
                            ? '🎉 MISSION COMPLETE!'
                            : '👻 MISSION FAILED',
                        style: SegaTextStyles.pixelLabel.copyWith(
                          color:
                              _engine.isGameCleared ? c.fgSuccess : c.fgDanger,
                        ),
                      ),
                      const SizedBox(height: SegaSpacing.xs),
                      Text(
                        _engine.isGameCleared
                            ? 'games.cleared'.tr()
                            : 'games.lost'.tr(),
                        style: SegaTextStyles.caption
                            .copyWith(color: c.bodySubtle),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: SegaSpacing.sm),
                      SegaButton(
                        label: 'games.retry'.tr(),
                        variant: _engine.isGameCleared
                            ? SegaButtonVariant.success
                            : SegaButtonVariant.brand,
                        size: SegaButtonSize.sm,
                        onPressed: _startNewGame,
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Center(
                  child: Text(
                    'games.tip'.tr(),
                    style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
                  ),
                ),
              ],
              const SizedBox(height: SegaSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardItemWidget extends StatelessWidget {
  final CardMatchCard card;
  final VoidCallback onTap;

  const _CardItemWidget({
    required this.card,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    // 카드 뒤집기 3D 효과 애니메이션 구현
    final double angle = card.isFlipped || card.isMatched ? pi : 0;

    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: angle),
        duration: const Duration(milliseconds: 300),
        builder: (context, val, child) {
          final isBack = val < pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.002) // 원근감 효과 추가
              ..rotateY(val),
            child: isBack
                // 카드 뒷면 디자인
                ? Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          c.neutralPrimaryStrong,
                          c.neutralPrimaryMedium
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.zero,
                      border: Border.all(
                        color: c.borderDefault.withValues(alpha: 0.5),
                        width: SegaSpacing.borderDefault,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.dark.withValues(alpha: 0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.heading.withValues(alpha: 0.02),
                        ),
                        child: Icon(
                          Icons.help_outline_rounded,
                          color: c.bodySubtle,
                          size: 14,
                        ),
                      ),
                    ),
                  )
                // 카드 앞면 디자인
                : Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..rotateY(pi), // 거꾸로 뒤집힌 내용물 보정
                    child: Container(
                      decoration: BoxDecoration(
                        color: card.isMatched
                            ? c.neutralPrimarySoft
                            : c.neutralPrimaryStrong,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(
                          color: card.isMatched
                              ? c.borderSuccess
                              : c.borderDefault.withValues(alpha: 0.5),
                          width: card.isMatched
                              ? SegaSpacing.borderEmphasis
                              : SegaSpacing.borderDefault,
                        ),
                        boxShadow: [
                          if (card.isMatched)
                            BoxShadow(
                              color: c.brand.withValues(alpha: 0.1),
                              blurRadius: 8,
                            )
                        ],
                      ),
                      child: Center(
                        child: Text(
                          card.symbol,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                    ),
                  ),
          );
        },
      ),
    );
  }
}
