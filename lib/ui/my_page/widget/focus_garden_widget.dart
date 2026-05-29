import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/widget/app_toast.dart';

class FocusGardenWidget extends StatefulWidget {
  const FocusGardenWidget({super.key});

  @override
  State<FocusGardenWidget> createState() => _FocusGardenWidgetState();
}

class _FocusGardenWidgetState extends State<FocusGardenWidget> {
  late final Box _settingsBox;
  bool _isInitialized = false;

  // 정원 데이터 상태
  int _gems = 0;
  int _exp = 0;
  int _level = 1;
  String _currentTheme = 'default';
  List<String> _unlockedThemes = ['default'];

  // 미션 상태
  int _qProgress1 = 0; // 집중 시간(분)
  int _qProgress2 = 0; // 고집중 세션 수
  int _qProgress3 = 0; // 인터벌 세션 수
  bool _qClaimed1 = false;
  bool _qClaimed2 = false;
  bool _qClaimed3 = false;

  @override
  void initState() {
    super.initState();
    _initHive();
  }

  Future<void> _initHive() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    _settingsBox = await Hive.openBox('settings_$uid');

    _checkDailyReset(_settingsBox);
    _loadState();

    if (mounted) {
      setState(() {
        _isInitialized = true;
      });
    }
  }

  void _checkDailyReset(Box box) {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate = box.get('daily_quest_completed_date', defaultValue: '') as String;
    if (lastDate != todayStr) {
      box.put('daily_quest_completed_date', todayStr);
      // 클레임 상태 초기화
      box.put('quest_claimed_1', false);
      box.put('quest_claimed_2', false);
      box.put('quest_claimed_3', false);
      // 오늘의 퀘스트 진척도 초기화 (누적 총 기록은 StudyData에 별도 존재하므로 안심하고 초기화)
      box.put('quest_progress_1', 0);
      box.put('quest_progress_2', 0);
      box.put('quest_progress_3', 0);
    }
  }

  void _loadState() {
    setState(() {
      _gems = _settingsBox.get('moldo_gems', defaultValue: 0) as int;
      _exp = _settingsBox.get('garden_exp', defaultValue: 0) as int;
      _level = _settingsBox.get('garden_level', defaultValue: 1) as int;
      _currentTheme = _settingsBox.get('current_theme', defaultValue: 'default') as String;
      
      final dynamic rawThemes = _settingsBox.get('unlocked_themes', defaultValue: ['default']);
      _unlockedThemes = List<String>.from(rawThemes as Iterable);

      _qProgress1 = _settingsBox.get('quest_progress_1', defaultValue: 0) as int;
      _qProgress2 = _settingsBox.get('quest_progress_2', defaultValue: 0) as int;
      _qProgress3 = _settingsBox.get('quest_progress_3', defaultValue: 0) as int;

      _qClaimed1 = _settingsBox.get('quest_claimed_1', defaultValue: false) as bool;
      _qClaimed2 = _settingsBox.get('quest_claimed_2', defaultValue: false) as bool;
      _qClaimed3 = _settingsBox.get('quest_claimed_3', defaultValue: false) as bool;
    });
  }

  int _getNeededExp(int lv) {
    switch (lv) {
      case 1:
        return 100;
      case 2:
        return 250;
      case 3:
        return 500;
      case 4:
        return 1000;
      default:
        return 9999;
    }
  }

  String _getTreeEmoji(int lv) {
    if (lv >= 5) return '💎'; // 완제품 결정 트리
    if (lv == 4) return '🌸'; // 개화 단계
    if (lv == 3) return '🌿'; // 줄기 단계
    if (lv == 2) return '🌱'; // 새싹 단계
    return '🪨'; // 씨앗/원석 단계
  }

  String _getLevelName(int lv) {
    if (lv >= 5) return context.tr('roadmap.level_5_name');
    if (lv == 4) return context.tr('roadmap.level_4_name');
    if (lv == 3) return context.tr('roadmap.level_3_name');
    if (lv == 2) return context.tr('roadmap.level_2_name');
    return context.tr('roadmap.level_1_name');
  }

  // 퀘스트 완료 처리 보상 지급
  void _claimQuestReward(int questNum) {
    int rewardGems = 15;
    int currentGems = _settingsBox.get('moldo_gems', defaultValue: 0) as int;

    _settingsBox.put('moldo_gems', currentGems + rewardGems);
    _settingsBox.put('quest_claimed_$questNum', true);

    // [NEW] Firestore 유저 데이터 실시간 서버 싱크 (SSOT)
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
      final socialService = FirebaseAuth.instance.currentUser != null
          ? FirebaseSocialService()
          : globalMockService;
      socialService.updateUserProfile(uid, gems: currentGems + rewardGems);
    } catch (e) {
      debugPrint('[ServerSync] 퀘스트 보상 Firestore 동기화 실패: $e');
    }

    _loadState();

    AppToast.show(
      context,
      context.locale.languageCode == 'ko'
          ? '미션 보상 💎 $rewardGems 획득 완료!'
          : 'Claimed 💎 $rewardGems for daily quest!',
      type: AppToastType.success,
    );
  }

  // 젬 상점 모달 팝업
  void _showShopDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final shopItems = [
              {
                'key': 'default',
                'name': context.tr('garden.theme_sunset'),
                'price': 0,
                'colors': [const Color(0xFFFF5A36), const Color(0xFFFF8566)],
              },
              {
                'key': 'cyber',
                'name': context.tr('garden.theme_neon'),
                'price': 300,
                'colors': [Colors.cyanAccent, Colors.deepPurpleAccent],
              },
              {
                'key': 'forest',
                'name': context.tr('garden.theme_forest'),
                'price': 500,
                'colors': [const Color(0xFF03C75A), Colors.tealAccent],
              },
              {
                'key': 'cosmic',
                'name': context.tr('garden.theme_cosmic'),
                'price': 800,
                'colors': [const Color(0xFF8E75FF), Colors.pinkAccent],
              },
            ];

            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: Colors.white.withOpacity(0.08)),
              ),
              title: Row(
                children: [
                  const Icon(Icons.shopping_bag_rounded, color: Colors.cyanAccent),
                  const SizedBox(width: 8),
                  Text(
                    context.tr('garden.shop_title'),
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr('garden.shop_desc'),
                      style: const TextStyle(color: Colors.grey, fontSize: 11, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    // 현재 잔고 보유 젬
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.03),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            context.tr('garden.gems_label'),
                            style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '💎 $_gems',
                            style: const TextStyle(
                              color: Colors.cyanAccent,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'MavenPro',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 상점 아이템 리스트
                    ...shopItems.map((item) {
                      final itemKey = item['key'] as String;
                      final isOwned = _unlockedThemes.contains(itemKey);
                      final isEquipped = _currentTheme == itemKey;
                      final price = item['price'] as int;

                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.02),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isEquipped ? Colors.cyanAccent.withOpacity(0.5) : Colors.white10,
                          ),
                        ),
                        child: Row(
                          children: [
                            // 컬러 프리뷰 볼형태
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: item['colors'] as List<Color>,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item['name'] as String,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 8),

                            // 행동 버튼 (장착 / 구매)
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isEquipped
                                    ? Colors.cyanAccent.withOpacity(0.1)
                                    : isOwned
                                        ? Colors.white.withOpacity(0.05)
                                        : Colors.deepPurpleAccent.withOpacity(0.1),
                                foregroundColor: isEquipped
                                    ? Colors.cyanAccent
                                    : isOwned
                                        ? Colors.white
                                        : Colors.deepPurpleAccent,
                                side: BorderSide(
                                  color: isEquipped
                                      ? Colors.cyanAccent
                                      : isOwned
                                          ? Colors.white10
                                          : Colors.deepPurpleAccent,
                                  width: 1,
                                ),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                elevation: 0,
                              ),
                              onPressed: () async {
                                if (isEquipped) return;

                                if (isOwned) {
                                  // 장착하기
                                  await _settingsBox.put('current_theme', itemKey);
                                  setModalState(() {
                                    _currentTheme = itemKey;
                                  });
                                  _loadState();
                                  if (mounted) {
                                    AppToast.show(context, context.tr('garden.apply_success'),
                                        type: AppToastType.success);
                                  }
                                } else {
                                  // 구매(해금)하기
                                  if (_gems >= price) {
                                    final updatedGems = _gems - price;
                                    final updatedThemes = [..._unlockedThemes, itemKey];

                                    await _settingsBox.put('moldo_gems', updatedGems);
                                    await _settingsBox.put('unlocked_themes', updatedThemes);
                                    await _settingsBox.put('current_theme', itemKey);

                                    // [NEW] Firestore 유저 데이터 실시간 서버 싱크 (SSOT)
                                    try {
                                      final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
                                      final socialService = FirebaseAuth.instance.currentUser != null
                                          ? FirebaseSocialService()
                                          : globalMockService;
                                      socialService.updateUserProfile(uid, gems: updatedGems);
                                    } catch (e) {
                                      debugPrint('[ServerSync] 상점 구매 젬 차감 Firestore 동기화 실패: $e');
                                    }

                                    setModalState(() {
                                      _gems = updatedGems;
                                      _unlockedThemes = updatedThemes;
                                      _currentTheme = itemKey;
                                    });
                                    _loadState();

                                    if (mounted) {
                                      AppToast.show(context, context.tr('garden.buy_success'),
                                          type: AppToastType.success);
                                    }
                                  } else {
                                    if (mounted) {
                                      AppToast.show(context, context.tr('garden.not_enough_gems'),
                                          type: AppToastType.error);
                                    }
                                  }
                                }
                              },
                              child: Text(
                                isEquipped
                                    ? context.tr('garden.equipped_btn')
                                    : isOwned
                                        ? context.tr('garden.equip_btn')
                                        : context.tr('garden.buy_btn', args: [price.toString()]),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.tr('common.confirm'), style: const TextStyle(color: Colors.cyanAccent)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.cyanAccent),
      );
    }

    final maxExp = _getNeededExp(_level);
    final progress = _level >= 5 ? 1.0 : (_exp / maxExp).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 보유 젬 대시보드 카드
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF16162A),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.05)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.diamond_rounded, color: Colors.cyanAccent, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    context.tr('garden.gems_label'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    '💎 $_gems',
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'MavenPro',
                    ),
                  ),
                  const SizedBox(width: 14),
                  // 상점 호출 버튼
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.cyanAccent.withOpacity(0.1),
                      foregroundColor: Colors.cyanAccent,
                      side: const BorderSide(color: Colors.cyanAccent, width: 1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      elevation: 0,
                    ),
                    onPressed: _showShopDialog,
                    icon: const Icon(Icons.storefront_rounded, size: 16),
                    label: Text(
                      context.tr('garden.shop_btn'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. 정원 성장 아크릴 카드
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [const Color(0xFF16162A), const Color(0xFF1F1F3D).withOpacity(0.6)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withOpacity(0.06)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                context.tr('garden.title'),
                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),

              // 성장 단계별 캐릭터 이모지
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.02),
                  border: Border.all(color: Colors.white10),
                ),
                child: Center(
                  child: Text(
                    _getTreeEmoji(_level),
                    style: const TextStyle(fontSize: 48),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 레벨 이름
              Text(
                context.tr('garden.level_prefix', args: [_level.toString()]) + '  |  ' + _getLevelName(_level),
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),

              // 레벨 경험치 바
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.white.withOpacity(0.08),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.deepPurpleAccent),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _level >= 5
                        ? 'MAX LEVEL'
                        : context.tr('garden.exp_prefix', args: [_exp.toString(), maxExp.toString()]),
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 10, fontFamily: 'MavenPro'),
                  ),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 10, fontFamily: 'MavenPro'),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // 3. 일일 미션 리스트
        Text(
          context.tr('garden.daily_quests'),
          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),

        _buildQuestCard(
          questNum: 1,
          title: context.tr('garden.quest_1'),
          progress: _qProgress1,
          target: 30,
          unit: 'm',
          isClaimed: _qClaimed1,
        ),
        const SizedBox(height: 8),
        _buildQuestCard(
          questNum: 2,
          title: context.tr('garden.quest_2'),
          progress: _qProgress2,
          target: 1,
          unit: '회',
          isClaimed: _qClaimed2,
        ),
        const SizedBox(height: 8),
        _buildQuestCard(
          questNum: 3,
          title: context.tr('garden.quest_3'),
          progress: _qProgress3,
          target: 1,
          unit: '회',
          isClaimed: _qClaimed3,
        ),
      ],
    );
  }

  Widget _buildQuestCard({
    required int questNum,
    required String title,
    required int progress,
    required int target,
    required String unit,
    required bool isClaimed,
  }) {
    final isDone = progress >= target;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDone
              ? (isClaimed ? Colors.white.withOpacity(0.04) : Colors.cyanAccent.withOpacity(0.4))
              : Colors.white.withOpacity(0.04),
        ),
      ),
      child: Row(
        children: [
          // 완료 여부 체크 아이콘
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDone ? Colors.cyanAccent.withOpacity(0.15) : Colors.white.withOpacity(0.03),
              border: Border.all(
                color: isDone ? Colors.cyanAccent : Colors.white10,
              ),
            ),
            child: isDone
                ? const Icon(Icons.check_rounded, color: Colors.cyanAccent, size: 14)
                : null,
          ),
          const SizedBox(width: 12),

          // 퀘스트 정보 영역
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: isDone ? Colors.white : Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                // 진척도
                Text(
                  '$progress / $target$unit',
                  style: TextStyle(
                    color: Colors.grey.shade500,
                    fontSize: 10,
                    fontFamily: 'MavenPro',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // 클레임 버튼
          if (isDone)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isClaimed ? Colors.white.withOpacity(0.03) : Colors.cyanAccent,
                foregroundColor: isClaimed ? Colors.grey : Colors.black,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: isClaimed ? null : () => _claimQuestReward(questNum),
              child: Text(
                isClaimed ? context.tr('garden.quest_claimed') : context.tr('garden.quest_claim'),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 10),
              ),
            ),
        ],
      ),
    );
  }
}
