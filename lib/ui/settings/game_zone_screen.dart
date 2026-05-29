import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game/distraction_slasher_game.dart';
import 'package:moldo/ui/settings/game/stroop_matcher_game.dart';
import 'package:moldo/ui/settings/game/breathe_sync_game.dart';
import 'package:moldo/ui/settings/game/card_match_game.dart';
import 'package:moldo/main.dart';
import 'package:moldo/ui/widget/app_toast.dart';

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
  final String localKey;
  final String gameId;

  _StroopGameInfo({
    required this.title,
    required this.description,
    required this.focusArea,
    required this.difficulty,
    required this.icon,
    required this.themeColor,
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

  final List<_StroopGameInfo> _games = [
    _StroopGameInfo(
      title: '잡념 브레이커 ⚔️',
      description: '화면에서 떨어지는 잡념 단어를 탭하여 격파하고, 유익한 단어는 아래로 통과시키세요!',
      focusArea: '순발력 · 잡념 억제',
      difficulty: '쉬움',
      icon: Icons.flash_on,
      themeColor: Colors.cyanAccent,
      localKey: 'game_high_score_slasher',
      gameId: 'slasher',
    ),
    _StroopGameInfo(
      title: '스트루프 컬러 매처 🧠',
      description: '단어가 나타내는 한글 의미와 실제 글자 색상이 일치하는지 O/X를 판단해 보세요!',
      focusArea: '뇌 가소성 · 인지 제어',
      difficulty: '보통',
      icon: Icons.psychology,
      themeColor: Colors.purpleAccent,
      localKey: 'game_high_score_stroop',
      gameId: 'stroop',
    ),
    _StroopGameInfo(
      title: '집중 짝맞추기 🧩',
      description: '뒤집힌 카드들을 차례로 눌러 똑같은 아이콘의 짝을 맞추고, 단시간 집중력을 한계까지 끌어올리세요!',
      focusArea: '집중기억력 · 시각 대조',
      difficulty: '보통',
      icon: Icons.grid_view_rounded,
      themeColor: Colors.greenAccent,
      localKey: 'game_high_score_match',
      gameId: 'match',
    ),
    _StroopGameInfo(
      title: '평온 호흡 플로우 🧘',
      description: '일정한 팽창 주기를 갖는 명상 구체가 가장 커져서 가이드 점선에 닿았을 때 정확히 탭하세요!',
      focusArea: '알파파 유도 · 심신 안정',
      difficulty: '어려움 (리듬감)',
      icon: Icons.spa,
      themeColor: Colors.tealAccent,
      localKey: 'game_high_score_breathe',
      gameId: 'breathe',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadUserDataAndScores();
  }

  Future<void> _loadUserDataAndScores() async {
    final user = FirebaseAuth.instance.currentUser;
    _myUid = user?.uid ?? 'local_test_user';

    if (isFirebaseInitialized && user != null) {
      _socialService = FirebaseSocialService();
    } else {
      _socialService = globalMockService;
    }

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
          AppToast.show(
              context, '💥 두뇌 훈련으로 보스에게 $damage 데미지를 입혔습니다!',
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
        AppToast.show(context, '🎮 게임 종료! 획득 점수: $newScore점 (최고 기록: $currentBest점)',
            type: AppToastType.info);
      }
    }
  }

  void _showShareDialog(String gameName, int score) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF16162A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.cyanAccent, width: 0.5),
          ),
          title: const Row(
            children: [
              Icon(Icons.stars, color: Colors.amberAccent),
              SizedBox(width: 8),
              Text(
                '최고 기록 경신! 🏆',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Text(
            '\'$gameName\'에서 무려 $score점을 기록하여 최고점을 돌파했습니다!\n모임방 멤버들에게 자랑하고 분위기를 띄워볼까요?',
            style: const TextStyle(
                color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('아니오', style: TextStyle(color: Colors.white30)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyanAccent.withValues(alpha: 0.2),
                foregroundColor: Colors.cyanAccent,
                side: const BorderSide(color: Colors.cyanAccent, width: 1.0),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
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

                AppToast.show(context, '📣 모임방 방명록 피드에 점수를 자랑했습니다!',
                    type: AppToastType.success);
              },
              child: const Text('자랑하기 📣',
                  style: TextStyle(fontWeight: FontWeight.bold)),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16162A),
        title: const Text('집중 인지 훈련 센터 🎮',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF1A1A3A),
                    const Color(0xFF1A1A3A).withValues(alpha: 0.6),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: Colors.cyanAccent.withValues(alpha: 0.15)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.insights, color: Colors.cyanAccent, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '하루 5분, 집중 근육 트레이닝',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '다양한 집중 게임으로 인지 억제력과 호흡 동기화를 훈련해 최고의 상태를 유지하세요!',
                          style: TextStyle(
                              color: Colors.white60, fontSize: 11, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              '트레이닝 코스',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _games.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                final game = _games[index];
                final bestScore = _getBestScore(game.localKey);
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF16162A),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: game.themeColor.withValues(alpha: 0.1)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color:
                                        game.themeColor.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(game.icon,
                                      color: game.themeColor, size: 20),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  game.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F0F1A),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '최고점: $bestScore',
                                style: TextStyle(
                                  color: game.themeColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          game.description,
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 12, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                _buildBadge(game.focusArea,
                                    Colors.grey.shade800, Colors.white70),
                                const SizedBox(width: 8),
                                _buildBadge(
                                    '난이도: ${game.difficulty}',
                                    game.themeColor.withValues(alpha: 0.1),
                                    game.themeColor),
                              ],
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: game.themeColor,
                                foregroundColor: Colors.black,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                              ),
                              onPressed: () => _startGame(game),
                              child: const Row(
                                children: [
                                  Text(
                                    '시작',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.5),
                                  ),
                                  SizedBox(width: 4),
                                  Icon(Icons.play_arrow, size: 16),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String label, Color bg, Color textCol) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
            color: textCol, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
