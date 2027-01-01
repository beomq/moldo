import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/admin_access.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/data/service/item_sync.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/garden/garden_engine.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:moldo/ui/my_page/widget/avatar_preview.dart';
import 'package:moldo/ui/my_page/widget/avatar_shop_dialog.dart';

/// 일일 미션 하나를 마치고 받는 젬. 버튼 문구와 지급이 같은 값을 쓴다.
const _questRewardGems = 15;

class FocusGardenWidget extends StatefulWidget {
  const FocusGardenWidget({
    super.key,
    this.adminAccessProvider,
    this.avatarShopRepository,
    this.socialService,
  });

  final AvatarAdminAccessProvider? adminAccessProvider;
  final AvatarShopRepository? avatarShopRepository;
  final SocialService? socialService;

  @override
  State<FocusGardenWidget> createState() => _FocusGardenWidgetState();
}

class _FocusGardenWidgetState extends State<FocusGardenWidget> {
  final String _uid = currentUserUid;
  late final Box _settingsBox;
  // 정산과 늦은 첫 동기화가 저장한 값을 화면에 바로 반영한다.
  late final ValueListenable<Box> _settingsChanges;
  late final AvatarAdminAccessProvider _adminAccessProvider;
  late final AvatarShopRepository _avatarShopRepository;
  final AvatarGemSyncQueue _avatarGemSyncQueue = AvatarGemSyncQueue();
  bool _isInitialized = false;

  // 정원 데이터 상태
  int _gems = 0;
  int _exp = 0;
  int _level = 1;
  String _currentTheme = 'default';
  List<String> _unlockedThemes = ['default'];
  AvatarShopState? _avatarShopState;
  bool _hasAvatarAllAccess = false;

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
    _adminAccessProvider =
        widget.adminAccessProvider ?? const SupabaseAvatarAdminAccessProvider();
    _avatarShopRepository =
        widget.avatarShopRepository ?? AvatarShopRepository();
    _initHive();
  }

  Future<void> _initHive() async {
    _settingsBox = await Hive.openBox('settings_$_uid');
    var hasAllAccess = false;
    try {
      hasAllAccess = await _adminAccessProvider.hasAllAccess();
    } on Object catch (error) {
      debugPrint('[AvatarShop] 관리자 권한 확인 실패: $error');
    }
    if (!mounted) return;

    _checkDailyReset(_settingsBox);
    _hasAvatarAllAccess = hasAllAccess;
    _settingsChanges = _settingsBox.listenable()..addListener(_loadState);
    _loadState();

    setState(() {
      _avatarShopState = _avatarShopRepository.readState(
        _settingsBox,
        hasAllAccess: _hasAvatarAllAccess,
      );
      _isInitialized = true;
    });
    final pendingGems = _avatarShopRepository.pendingGemSync(_settingsBox);
    if (pendingGems != null) {
      unawaited(_avatarGemSyncQueue.enqueue(pendingGems, _syncAvatarGems));
    }
  }

  @override
  void dispose() {
    if (_isInitialized) _settingsChanges.removeListener(_loadState);
    super.dispose();
  }

  void _checkDailyReset(Box box) {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate =
        box.get('daily_quest_completed_date', defaultValue: '') as String;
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
      _currentTheme =
          _settingsBox.get('current_theme', defaultValue: 'default') as String;

      final dynamic rawThemes =
          _settingsBox.get('unlocked_themes', defaultValue: ['default']);
      _unlockedThemes = List<String>.from(rawThemes as Iterable);

      _qProgress1 =
          _settingsBox.get('quest_progress_1', defaultValue: 0) as int;
      _qProgress2 =
          _settingsBox.get('quest_progress_2', defaultValue: 0) as int;
      _qProgress3 =
          _settingsBox.get('quest_progress_3', defaultValue: 0) as int;

      _qClaimed1 =
          _settingsBox.get('quest_claimed_1', defaultValue: false) as bool;
      _qClaimed2 =
          _settingsBox.get('quest_claimed_2', defaultValue: false) as bool;
      _qClaimed3 =
          _settingsBox.get('quest_claimed_3', defaultValue: false) as bool;
      if (_avatarShopState != null) {
        _avatarShopState = _avatarShopRepository.readState(
          _settingsBox,
          hasAllAccess: _hasAvatarAllAccess,
        );
      }
    });
  }

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  SocialService get _socialService =>
      widget.socialService ?? SocialServiceFactory.create();

  // 퀘스트 완료 처리 보상 지급
  void _claimQuestReward(int questNum) {
    int currentGems = _settingsBox.get('moldo_gems', defaultValue: 0) as int;

    // 미션이 초기화되는 기준과 같은 날짜.
    final day = _settingsBox.get('daily_quest_completed_date') as String;

    // 쓰기가 끊겨도 보낼 것이 남도록 대기열이 먼저다. 수령 표시를 잃고 다시
    // 받아도 같은 연산 ID라 한 번만 간다.
    _settingsBox.putAll({
      pendingPurchasesKey: queuedProgress(
        _settingsBox,
        gems: _questRewardGems,
        day: day,
        opId: 'quest-$day-$questNum',
      ),
      'quest_claimed_$questNum': true,
      'moldo_gems': currentGems + _questRewardGems,
    });

    unawaited(_pushGems());

    AppToast.show(
      context,
      context.locale.languageCode == 'ko'
          ? 'garden_labels.claimed'.tr(args: [_questRewardGems.toString()])
          : 'Claimed 💎 $_questRewardGems for daily quest!',
      type: AppToastType.success,
    );
  }

  /// 실패해도 로컬 잔액이 기준이며, 다음 실행의 프로필 동기화가 다시 올린다.
  /// 서버 프로필을 읽기 전에는 보내지 않는다.
  Future<void> _pushGems() async {
    if (isServerProfileUnread(_settingsBox)) return;
    try {
      await _socialService.updateUserProfile(
        _uid,
        gems: _settingsBox.get('moldo_gems', defaultValue: 0) as int,
      );
    } on Object catch (error) {
      debugPrint('[ServerSync] 젬 동기화 보류: $error');
    }
  }

  // 젬 상점 모달 팝업
  void _showShopDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return ValueListenableBuilder(
          valueListenable: _settingsChanges,
          builder: (context, _, __) {
            final shopItems = [
              {
                'key': 'default',
                'name': context.tr('garden.theme_sunset'),
                'colors': [const Color(0xFFFF5A36), const Color(0xFFFF8566)],
              },
              {
                'key': 'cyber',
                'name': context.tr('garden.theme_neon'),
                'colors': [Colors.cyanAccent, Colors.deepPurpleAccent],
              },
              {
                'key': 'forest',
                'name': context.tr('garden.theme_forest'),
                'colors': [const Color(0xFF03C75A), Colors.tealAccent],
              },
              {
                'key': 'cosmic',
                'name': context.tr('garden.theme_cosmic'),
                'colors': [const Color(0xFF8E75FF), Colors.pinkAccent],
              },
            ];

            return SegaDialog(
              title: context.tr('garden.shop_title'),
              body: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr('garden.shop_desc'),
                      style: SegaTextStyles.bodySmall.copyWith(
                        color: _c.bodySubtle,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: SegaSpacing.sm),
                    // 현재 잔고 보유 젬
                    SegaCard(
                      backgroundColor: _c.neutralPrimarySoft,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            context.tr('garden.gems_label'),
                            style: SegaTextStyles.caption.copyWith(
                              color: _c.body,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '💎 $_gems',
                            style: SegaTextStyles.pixelCaption.copyWith(
                              color: _c.fgCyan,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SegaSpacing.sm),

                    // 상점 아이템 리스트
                    ...shopItems.map((item) {
                      final itemKey = item['key'] as String;
                      final isOwned = _unlockedThemes.contains(itemKey);
                      final isEquipped = _currentTheme == itemKey;
                      final price = GardenEngine.themePrice(itemKey);

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: SegaCard(
                          backgroundColor: isEquipped
                              ? _c.neutralPrimaryMedium
                              : _c.neutralPrimarySoft,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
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
                                  style: SegaTextStyles.caption.copyWith(
                                    color: _c.heading,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // 행동 버튼 (장착 / 구매)
                              SegaButton(
                                label: isEquipped
                                    ? context.tr('garden.equipped_btn')
                                    : isOwned
                                        ? context.tr('garden.equip_btn')
                                        : context.tr('garden.buy_btn',
                                            args: [price.toString()]),
                                variant: isEquipped
                                    ? SegaButtonVariant.tertiary
                                    : isOwned
                                        ? SegaButtonVariant.brand
                                        : SegaButtonVariant.secondary,
                                size: SegaButtonSize.xs,
                                onPressed: isEquipped
                                    ? null
                                    : () async {
                                        if (isOwned) {
                                          // 장착하기
                                          await _settingsBox.put(
                                              'current_theme', itemKey);
                                          if (context.mounted) {
                                            AppToast.show(
                                                context,
                                                context
                                                    .tr('garden.apply_success'),
                                                type: AppToastType.success);
                                          }
                                        } else {
                                          // 구매(해금)하기
                                          // 화면을 연 뒤에 서버 기록이 더해졌을
                                          // 수 있어 저장된 잔액에서 뺀다.
                                          final gems = _settingsBox.get(
                                              'moldo_gems',
                                              defaultValue: 0) as int;
                                          if (gems >= price) {
                                            final updatedGems = gems - price;
                                            final updatedThemes = [
                                              ..._unlockedThemes,
                                              itemKey
                                            ];

                                            await _settingsBox.putAll({
                                              pendingPurchasesKey:
                                                  queuedPurchases(
                                                      _settingsBox, itemKey),
                                              'moldo_gems': updatedGems,
                                              'unlocked_themes': updatedThemes,
                                              'current_theme': itemKey,
                                            });

                                            unawaited(_pushGems());

                                            if (context.mounted) {
                                              AppToast.show(
                                                  context,
                                                  context
                                                      .tr('garden.buy_success'),
                                                  type: AppToastType.success);
                                            }
                                          } else {
                                            if (context.mounted) {
                                              AppToast.show(
                                                  context,
                                                  context.tr(
                                                      'garden.not_enough_gems'),
                                                  type: AppToastType.error);
                                            }
                                          }
                                        }
                                      },
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                SegaButton(
                  key: const ValueKey('garden_avatar_shop_button'),
                  label: context.tr('common.confirm'),
                  variant: SegaButtonVariant.brand,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAvatarShopDialog() {
    final state = _avatarShopState;
    if (state == null) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: _c.black.withValues(alpha: 0.8),
      builder: (_) => ValueListenableBuilder(
        valueListenable: _settingsChanges,
        builder: (_, __, ___) => AvatarShopDialog(
          level: _level,
          initialState: _avatarShopState ?? state,
          onItemAction: _purchaseOrEquipAvatarItem,
          onUnequip: _unequipAvatarSlot,
        ),
      ),
    );
  }

  Future<AvatarShopActionResult> _purchaseOrEquipAvatarItem(
    AvatarDecoration item,
  ) async {
    final result = await _avatarShopRepository.purchaseOrEquip(
      box: _settingsBox,
      itemId: item.id,
      hasAllAccess: _hasAvatarAllAccess,
    );
    if (mounted) {
      setState(() {
        _avatarShopState = result.state;
        _gems = result.state.gems;
      });
    }
    if (result.status == AvatarShopActionStatus.purchased) {
      await _avatarGemSyncQueue.enqueue(result.state.gems, _syncAvatarGems);
    }
    if (result.status != AvatarShopActionStatus.insufficientGems) {
      IosHomeWidgetService.requestSyncForUser(
        uid: _uid,
        fallbackNickname: currentUserDisplayName,
        renderAvatar: true,
      );
      await _syncAvatarProfile();
    }
    return result;
  }

  Future<AvatarShopActionResult> _unequipAvatarSlot(
    AvatarDecorationSlot slot,
  ) async {
    final result = await _avatarShopRepository.unequip(
      box: _settingsBox,
      slot: slot,
      hasAllAccess: _hasAvatarAllAccess,
    );
    if (mounted) setState(() => _avatarShopState = result.state);
    IosHomeWidgetService.requestSyncForUser(
      uid: _uid,
      fallbackNickname: currentUserDisplayName,
      renderAvatar: true,
    );
    await _syncAvatarProfile();
    return result;
  }

  Future<void> _syncAvatarProfile() async {
    // 읽기 전에 고른 장식은 첫 동기화가 서버 장식과 합쳐 올린다.
    if (isServerProfileUnread(_settingsBox)) return;
    try {
      await _socialService.updateUserProfile(
        _uid,
        equippedAvatarItems: AvatarCatalog.encodeEquipped(
          _avatarShopRepository.readEquipped(_settingsBox),
        ),
      );
    } on Object catch (error) {
      debugPrint('[AvatarShop] 캐릭터 동기화 보류: $error');
    }
  }

  Future<void> _syncAvatarGems(int gems) async {
    if (isServerProfileUnread(_settingsBox)) return;
    try {
      // 구매 뒤에 더 벌었을 수 있으므로 지금 잔액을 올린다.
      await _socialService.updateUserProfile(
        _uid,
        gems: _settingsBox.get('moldo_gems', defaultValue: 0) as int,
      );
      await _avatarShopRepository.markGemsSynced(
        box: _settingsBox,
        gems: gems,
      );
    } on Object catch (error) {
      debugPrint('[AvatarShop] 젬 동기화 실패: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return Center(
        child: CircularProgressIndicator(color: _c.brand),
      );
    }

    final maxExp = GardenEngine.neededExp(_level);
    final progress = GardenEngine.expProgress(_level, _exp);

    return AppPageBody(
      primary: [
        // 1. 보유 젬 대시보드 섹션
        SegaCard(
          backgroundColor: _c.neutralPrimaryMedium,
          border: Border.all(color: _c.borderBrand, width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.diamond_rounded, color: _c.fgCyan, size: 24),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('garden.gems_label'),
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.heading,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '💎 $_gems',
                      style: SegaTextStyles.body.copyWith(
                        color: _c.fgCyan,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 14),
                    // 상점 호출 버튼
                    SegaButton(
                      label: context.tr('garden.shop_btn'),
                      variant: SegaButtonVariant.tertiary,
                      size: SegaButtonSize.xs,
                      icon: const Icon(Icons.storefront_rounded, size: 16),
                      onPressed: _showShopDialog,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // 2. 정원 성장 섹션
        SegaCard(
          backgroundColor: _c.neutralPrimaryMedium,
          border: Border.all(color: _c.borderBrand, width: 1),
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              // 성장 단계별 원석 아바타
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _c.neutralPrimarySoft,
                  border: Border.all(
                      color: _c.borderDefault.withValues(alpha: 0.5)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AvatarPreview(
                    level: _level,
                    equipped: _avatarShopState?.equipped ??
                        const <AvatarDecorationSlot, String>{},
                    semanticLabel:
                        context.tr(GardenEngine.levelNameKey(_level)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SegaButton(
                label: context.tr('garden.avatar_shop_btn'),
                variant: SegaButtonVariant.secondary,
                size: SegaButtonSize.xs,
                icon: const Icon(Icons.checkroom_rounded, size: 16),
                onPressed: _showAvatarShopDialog,
              ),
              const SizedBox(height: 16),

              // 레벨 이름
              Text(
                '${context.tr('garden.level_prefix', args: [
                      _level.toString()
                    ])}  |  ${context.tr(GardenEngine.levelNameKey(_level))}',
                style: SegaTextStyles.pixelLabel.copyWith(
                  color: _c.heading,
                ),
              ),
              const SizedBox(height: 8),

              // 레벨 경험치 바
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: _c.neutralPrimarySoft,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(_c.secondaryBrandStrong),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _level >= 5
                        ? 'MAX LEVEL'
                        : context.tr('garden.exp_prefix',
                            args: [_exp.toString(), maxExp.toString()]),
                    style: SegaTextStyles.pixelCaption.copyWith(
                      color: _c.bodySubtle,
                    ),
                  ),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}%',
                    style: SegaTextStyles.pixelCaption.copyWith(
                      color: _c.bodySubtle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      secondary: [
        // 3. 일일 미션 섹션
        SegaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('garden.daily_quests'),
                style: SegaTextStyles.caption.copyWith(
                  color: _c.heading,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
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
                unit: 'garden_labels.count'.tr(),
                isClaimed: _qClaimed2,
              ),
              const SizedBox(height: 8),
              _buildQuestCard(
                questNum: 3,
                title: context.tr('garden.quest_3'),
                progress: _qProgress3,
                target: 1,
                unit: 'garden_labels.count'.tr(),
                isClaimed: _qClaimed3,
              ),
            ],
          ),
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
    final isDone = GardenEngine.isQuestComplete(progress, target);

    return SegaCard(
      backgroundColor: _c.neutralPrimaryStrong,
      border: const Border(),
      shadow: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          // 완료 여부 체크 아이콘
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _c.neutralPrimarySoft,
              border: Border.all(
                color: isDone ? _c.borderBrand : _c.borderDefault,
              ),
            ),
            child: isDone
                ? Icon(Icons.check_rounded, color: _c.borderBrand, size: 14)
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
                  style: SegaTextStyles.caption.copyWith(
                    color: isDone ? _c.heading : _c.body,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                // 진척도
                Text(
                  '$progress / $target$unit',
                  style: SegaTextStyles.pixelCaption.copyWith(
                    color: _c.bodySubtle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // 클레임 버튼
          if (isDone)
            SegaButton(
              label: isClaimed
                  ? context.tr('garden.quest_claimed')
                  : context.tr(
                      'garden.quest_claim',
                      args: ['$_questRewardGems'],
                    ),
              variant:
                  isClaimed ? SegaButtonVariant.ghost : SegaButtonVariant.brand,
              size: SegaButtonSize.xs,
              onPressed: isClaimed ? null : () => _claimQuestReward(questNum),
            ),
        ],
      ),
    );
  }
}
