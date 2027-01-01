import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/ui/widget/sega_text_field.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_badge.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/utils/content_filter.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/ui/widget/section_label.dart';
import 'package:moldo/ui/widget/app_chip.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/live_stream_builder.dart';
import 'package:moldo/ui/social/widget/group_form/weekday_selector.dart';
import 'package:moldo/ui/social/widget/group_form/meet_time_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_goal_time_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_schedule_list.dart';
import 'package:moldo/ui/social/widget/mate_profile_dialog.dart';
import 'package:moldo/ui/my_page/widget/avatar_preview.dart';
import 'package:moldo/ui/social/widget/group_create_dialog.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';

/// 서버 요청을 실행하고 실패하면 이유를 토스트로 알린다. 성공 여부를 반환한다.
Future<bool> runSocialAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
    return true;
  } on Object catch (error) {
    debugPrint('[Social] 요청 실패: $error');
    if (context.mounted) {
      AppToast.show(context, '$error', type: AppToastType.error);
    }
    return false;
  }
}

class SocialFeedScreen extends StatefulWidget {
  const SocialFeedScreen({super.key});

  @override
  State<SocialFeedScreen> createState() => _SocialFeedScreenState();
}

class _SocialFeedScreenState extends State<SocialFeedScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late SocialService _socialService;
  String _selectedCategory = '전체';
  String _myUid = 'local_test_user';
  bool _isJoining = false;

  final List<String> _categories = ['전체', '공부', '개발', '독서', '디자인', '기타'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    _socialService = SocialServiceFactory.create();
    _myUid = currentUserUid;
    debugPrint('[Moldo Social] Service Active (User UID: $_myUid)');
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  void _showCreateGroupDialog() {
    showDialog(
      context: context,
      builder: (context) => GroupCreateDialog(
        onCreated: () {
          setState(() {}); // 리프레시
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: '몰두 모임 스퀘어',
      bottom: TabBar(
        controller: _tabController,
        indicatorColor: _c.tertiaryBrandStrong,
        indicatorWeight: 3,
        labelColor: _c.tertiaryBrandStrong,
        unselectedLabelColor: _c.bodySubtle,
        labelStyle: SegaTextStyles.bodySmall.copyWith(
          fontWeight: FontWeight.bold,
          color: _c.tertiaryBrandStrong,
        ),
        unselectedLabelStyle:
            SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
        tabs: const [
          Tab(text: '모임 둘러보기'),
          Tab(text: '내 모임방'),
        ],
      ),
      body: Column(
        children: [
          // 카테고리 필터
          Container(
            height: 52,
            color: _c.dark,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                  horizontal: SegaSpacing.sm, vertical: 8),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Center(
                    child: AppChip(
                      label: cat,
                      selected: isSelected,
                      accentColor: _c.brand,
                      backgroundColor: Colors.transparent,
                      onTap: () {
                        setState(() {
                          _selectedCategory = cat;
                        });
                      },
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildExploreTab(),
                _buildMyGroupsTab(),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateGroupDialog,
        backgroundColor: _c.brand,
        child: Icon(Icons.group_add_rounded,
            color: _c.heading, semanticLabel: '모임 만들기'),
      ),
    );
  }

  /// 1. 모임 둘러보기 (Explore) 탭
  Widget _buildExploreTab() {
    return LiveStreamBuilder<List<MoldoGroup>>(
      queryKey: _selectedCategory,
      create: () => _socialService.getGroupsStream(category: _selectedCategory),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
              child: CircularProgressIndicator(color: _c.tertiaryBrandStrong));
        }
        if (snapshot.data!.isEmpty) {
          return _buildEmptyWidget('탐색할 모임이 없습니다.');
        }

        final groups = snapshot.data!;

        return RefreshIndicator(
            onRefresh: _socialService.refreshGroups,
            child: AppCardList(
              itemCount: groups.length,
              itemBuilder: (context, index) {
                final group = groups[index];
                final isJoined = group.members.contains(_myUid);
                final isWaiting = group.waitingMembers.contains(_myUid);

                return _GroupCard(
                  group: group,
                  isJoined: isJoined,
                  isWaiting: isWaiting,
                  onJoinTap: () => _handleGroupJoin(group),
                  onEnterTap: () => _enterGroup(group),
                );
              },
            ));
      },
    );
  }

  /// 2. 내 모임 탭
  Widget _buildMyGroupsTab() {
    return LiveStreamBuilder<List<MoldoGroup>>(
      queryKey: _myUid,
      create: () => _socialService.getMyGroupsStream(_myUid),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
              child: CircularProgressIndicator(color: _c.tertiaryBrandStrong));
        }

        final myGroups = snapshot.data!
            .where((g) =>
                _selectedCategory == '전체' || g.category == _selectedCategory)
            .toList();

        if (myGroups.isEmpty) {
          return _buildEmptyWidget('가입한 모임방이 없습니다.\n상단 탭에서 모임을 찾아 가입해 보세요!');
        }

        return RefreshIndicator(
            onRefresh: _socialService.refreshGroups,
            child: AppCardList(
              itemCount: myGroups.length,
              itemBuilder: (context, index) {
                final group = myGroups[index];
                return _GroupCard(
                  group: group,
                  isJoined: true,
                  isWaiting: false,
                  onJoinTap: () {},
                  onEnterTap: () => _enterGroup(group),
                );
              },
            ));
      },
    );
  }

  Widget _buildEmptyWidget(String msg) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.group_off_rounded, size: 40, color: _c.bodySubtle),
          const SizedBox(height: 12),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: SegaTextStyles.caption
                .copyWith(color: _c.bodySubtle, height: 1.4),
          ),
        ],
      ),
    );
  }

  // 모임방 입장 처리
  void _enterGroup(MoldoGroup group) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => GroupDetailBoardScreen(
          groupId: group.groupId,
          socialService: _socialService,
          myUid: _myUid,
        ),
      ),
    );
  }

  // 모임방 가입 로직 (하이브리드 가입 룰 적용 및 최소 레벨 진입 장벽 적용)
  Future<void> _handleGroupJoin(MoldoGroup group) async {
    if (_isJoining) return;
    _isJoining = true;
    try {
      await _joinGroup(group);
    } finally {
      _isJoining = false;
    }
  }

  Future<void> _joinGroup(MoldoGroup group) async {
    // 0) 강퇴 여부 체크
    if (group.kickedMembers.contains(_myUid)) {
      if (mounted) {
        await SegaConfirmDialog.show(
          context: context,
          title: '가입 제한 안내',
          content: '이 모임방에서 강퇴당하여 다시 가입할 수 없습니다. 🚫',
          confirmText: '확인',
          cancelText: '',
          onConfirm: () {},
        );
      }
      return;
    }

    // 0.5) 최소 레벨 제한 체크
    final box = await Hive.openBox('settings_$_myUid');
    final myLevel = box.get('garden_level', defaultValue: 1) as int;

    if (!mounted) return;

    if (myLevel < group.minLevel) {
      if (mounted) {
        await SegaConfirmDialog.show(
          context: context,
          title: '가입 제한 안내',
          content:
              '이 방은 몰두 레벨 Lv.${group.minLevel} 이상만 가입할 수 있습니다.\n현재 레벨: Lv.$myLevel\n\n정원에서 미션을 완료하고 레벨을 더 올린 뒤 도전하세요! 🌱',
          confirmText: '확인',
          cancelText: '',
          onConfirm: () {},
        );
      }
      return;
    }

    if (!group.isApprovalRequired) {
      // 1) 공개방 -> 즉시 가입
      final joined = await runSocialAction(
        context,
        () => _socialService.joinGroupDirectly(group.groupId, _myUid),
      );
      if (!joined || !mounted) return;
      AppToast.show(context, '${group.groupName}에 성공적으로 가입되었습니다! 🎉',
          type: AppToastType.success);
      setState(() {});
    } else {
      // 2) 승인 필요방 -> 초대코드 다이얼로그 노출
      final inviteController = TextEditingController();
      await showDialog<void>(
        context: context,
        builder: (context) => SegaDialog(
          title: '비공개 방 가입 신청',
          kicker: 'INVITE CODE',
          actions: [
            SegaButton(
              label: '승인 신청하기',
              variant: SegaButtonVariant.ghost,
              onPressed: () async {
                Navigator.pop(context);
                final requested = await runSocialAction(
                  this.context,
                  () => _socialService.requestJoinGroup(group.groupId, _myUid),
                );
                if (requested && mounted) {
                  AppToast.show(this.context, '가입 신청을 본냈습니다. 방장의 승인을 기다려주세요.',
                      type: AppToastType.success);
                  setState(() {});
                }
              },
            ),
            SegaButton(
              label: '코드 가입',
              variant: SegaButtonVariant.brand,
              onPressed: () async {
                final code = inviteController.text.trim();
                if (code.isEmpty) return;

                var success = false;
                final completed = await runSocialAction(
                  this.context,
                  () async => success = await _socialService
                      .joinGroupByInviteCode(group.groupId, code, _myUid),
                );
                if (completed && mounted) {
                  Navigator.pop(this.context);
                  if (success) {
                    AppToast.show(
                        this.context, '${group.groupName}에 초대코드로 즉시 가입 완료! 🎉',
                        type: AppToastType.success);
                    setState(() {});
                  } else {
                    AppToast.show(this.context, '올바르지 않은 초대코드입니다. 다시 확인해 주세요.',
                        type: AppToastType.error);
                  }
                }
              },
            ),
          ],
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '초대 코드를 입력하시면 즉시 가입되며,\n코드 없이 신청 시 방장의 승인이 필요합니다.',
                style: SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
              ),
              const SizedBox(height: 14),
              SegaTextField(
                controller: inviteController,
                hint: '초대 코드 입력 (예: DEV123)',
              ),
            ],
          ),
        ),
      );
    }
  }
}

/// ---------------------------------------------------------------------------
/// 모임 정보 카드 위젯
/// ---------------------------------------------------------------------------
class _GroupCard extends StatelessWidget {
  final MoldoGroup group;
  final bool isJoined;
  final bool isWaiting;
  final VoidCallback onJoinTap;
  final VoidCallback onEnterTap;

  const _GroupCard({
    required this.group,
    required this.isJoined,
    required this.isWaiting,
    required this.onJoinTap,
    required this.onEnterTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return SegaCard(
      backgroundColor: c.neutralPrimaryMedium,
      onTap: isJoined ? onEnterTap : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 타이틀 바: 모임명, 카테고리 칩
          Row(
            children: [
              Expanded(
                child: Text(
                  group.groupName,
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              SegaBadge(
                label: group.category,
                variant: SegaBadgeVariant.alternative,
                size: SegaBadgeSize.defaultSize,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 한 줄 설명
          Text(
            group.description,
            style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 14),

          // 하단 행: 시간 정보, 멤버 수, 행동 버튼
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.timer_outlined,
                            color: c.tertiaryBrandStrong, size: 14),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            group.targetStudySeconds > 0
                                ? '하루 목표 ${formatDurationShort(group.targetStudySeconds)}'
                                : '자유 집중',
                            style: SegaTextStyles.caption.copyWith(
                                color: c.tertiaryBrandStrong,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.people_alt_rounded,
                            color: c.bodySubtle, size: 14),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${group.members.length}명 참여 중',
                            style: SegaTextStyles.caption
                                .copyWith(color: c.bodySubtle),
                          ),
                        ),
                      ],
                    ),
                    if (group.isApprovalRequired)
                      const SegaBadge(
                        label: '승인제',
                        variant: SegaBadgeVariant.secondary,
                        size: SegaBadgeSize.defaultSize,
                        icon: Icon(Icons.lock_outline_rounded, size: 12),
                      ),
                    if (group.minLevel > 1)
                      SegaBadge(
                        label: 'Lv.${group.minLevel} 이상',
                        variant: SegaBadgeVariant.warning,
                        size: SegaBadgeSize.defaultSize,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildActionButton(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton() {
    if (isJoined) {
      return SegaButton(
        label: '입장하기',
        variant: SegaButtonVariant.brand,
        size: SegaButtonSize.sm,
        onPressed: onEnterTap,
      );
    } else if (isWaiting) {
      return const SegaBadge(
        label: '승인 대기 중',
        variant: SegaBadgeVariant.gray,
        size: SegaBadgeSize.defaultSize,
      );
    } else {
      return SegaButton(
        label: '모임 가입',
        variant: SegaButtonVariant.brand,
        size: SegaButtonSize.sm,
        onPressed: onJoinTap,
      );
    }
  }
}

/// ===========================================================================
/// 3. 모임 상세 대시보드 화면 (모각코 그리드, 몰두랭킹, 미니 방명록)
/// ===========================================================================
class GroupDetailBoardScreen extends StatefulWidget {
  final String groupId;
  final SocialService socialService;
  final String myUid;

  const GroupDetailBoardScreen({
    super.key,
    required this.groupId,
    required this.socialService,
    required this.myUid,
  });

  @override
  State<GroupDetailBoardScreen> createState() => _GroupDetailBoardScreenState();
}

class _GroupDetailBoardScreenState extends State<GroupDetailBoardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _detailTabController;
  final _guestbookController = TextEditingController();
  int _selectedGameTabIndex = 0;
  bool _didPromptReminder = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _detailTabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _detailTabController.dispose();
    _guestbookController.dispose();
    super.dispose();
  }

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  /// 입장 후 처음 받은 모임 정보로 약속 시각이 가까운지 한 번만 알린다.
  void _promptMeetReminderOnce(MoldoGroup group) {
    if (_didPromptReminder) return;
    _didPromptReminder = true;
    if (group.meetTime == 'none' ||
        !isMeetDayToday(group.meetDays, DateTime.now())) {
      return;
    }

    final parts = group.meetTime.split(':');
    if (parts.length != 2) return;
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = int.tryParse(parts[1]) ?? 0;

    final now = DateTime.now();
    final meetDateTime = DateTime(now.year, now.month, now.day, hour, minute);
    final difference = meetDateTime.difference(now).inMinutes;

    if (!group.checkedInMembers.contains(widget.myUid)) {
      if (difference >= -10 && difference <= 5) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            AppToast.show(context,
                '⏰ 모임 약속 리마인더 알림\n약속 시각 [${group.meetTime}] 임박! 지각 벌금 💎${group.penaltyGems}이 부과될 수 있으니 얼른 출석하세요!',
                type: AppToastType.error);
          }
        });
      }
    }
  }

  void _showGroupSettingsDialog(MoldoGroup group) {
    final nameController = TextEditingController(text: group.groupName);
    final descController = TextEditingController(text: group.description);
    String selectedMeetTime = group.meetTime;
    int selectedPenalty = group.penaltyGems;
    List<int> selectedMeetDays = List<int>.from(group.meetDays);
    int selectedGoalSeconds = group.targetStudySeconds;
    List<String> selectedFocusSchedules =
        List<String>.from(group.focusSchedules);
    final nameKey = GlobalKey();
    String? nameError;
    var isSaving = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            Future<void> save() async {
              // 버튼이 다시 그려지기 전에 한 번 더 눌러도 한 번만 보낸다.
              if (isSaving) return;
              final name = nameController.text.trim();
              if (name.isEmpty) {
                setStateDialog(() => nameError = '모임 이름을 입력해 주세요.');
                // 아래까지 내린 채 눌러도 이유가 보이게 한다.
                Scrollable.ensureVisible(
                  nameKey.currentContext!,
                  alignment: 0.5,
                );
                return;
              }
              setStateDialog(() {
                isSaving = true;
                nameError = null;
              });
              final saved = await runSocialAction(
                this.context,
                () => widget.socialService.updateGroupSettings(
                  group.groupId,
                  name: name,
                  description: descController.text.trim(),
                  meetTime: selectedMeetTime,
                  penaltyGems: selectedPenalty,
                  meetDays: selectedMeetDays,
                  targetStudySeconds: selectedGoalSeconds,
                  focusSchedules: selectedFocusSchedules,
                ),
              );
              if (!mounted || !context.mounted) return;
              if (!saved) {
                setStateDialog(() => isSaving = false);
                return;
              }
              Navigator.pop(context);
              AppToast.show(this.context, '모임 설정 및 규칙이 변경되었습니다.',
                  type: AppToastType.success);
            }

            return PopScope(
              canPop: !isSaving,
              child: SegaDialog(
                title: '모임 규칙 및 설정 수정',
                kicker: 'GROUP SETTINGS',
                showCloseButton: !isSaving,
                actions: [
                  SegaButton(
                    label: '취소',
                    variant: SegaButtonVariant.ghost,
                    onPressed: isSaving ? null : () => Navigator.pop(context),
                  ),
                  SegaButton(
                    label: isSaving ? '저장 중' : '변경 적용',
                    variant: SegaButtonVariant.brand,
                    onPressed: isSaving ? null : save,
                  ),
                ],
                body: AbsorbPointer(
                  absorbing: isSaving,
                  child: SizedBox(
                    width: MediaQuery.of(context).size.width * 0.85,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegaTextField(
                            key: nameKey,
                            controller: nameController,
                            label: '모임 이름',
                            hint: '모임 이름',
                            errorText: nameError,
                            enabled: !isSaving,
                            onChanged: (_) {
                              if (nameError == null) return;
                              setStateDialog(() => nameError = null);
                            },
                          ),
                          const SizedBox(height: 14),
                          SegaTextField(
                            controller: descController,
                            label: '모임 소개글',
                            hint: '모임 소개글',
                            enabled: !isSaving,
                          ),
                          const SizedBox(height: 14),
                          const SectionLabel('모임 요일'),
                          const SizedBox(height: 6),
                          WeekdaySelector(
                            selectedDays: selectedMeetDays,
                            onChanged: (days) {
                              setStateDialog(() {
                                selectedMeetDays = days;
                              });
                            },
                          ),
                          const SizedBox(height: 14),
                          const SectionLabel('일일 집중 목표'),
                          const SizedBox(height: 6),
                          FocusGoalTimeSelector(
                            totalSeconds: selectedGoalSeconds,
                            onChanged: (s) =>
                                setStateDialog(() => selectedGoalSeconds = s),
                          ),
                          const SizedBox(height: 14),
                          const SectionLabel('고정 집중 시간대'),
                          const SizedBox(height: 6),
                          FocusScheduleList(
                            schedules: selectedFocusSchedules,
                            onChanged: (list) => setStateDialog(
                                () => selectedFocusSchedules = list),
                          ),
                          const SizedBox(height: 14),
                          MeetTimeSelector(
                            meetTime: selectedMeetTime,
                            penaltyGems: selectedPenalty,
                            onMeetTimeChanged: (t) {
                              setStateDialog(() {
                                selectedMeetTime = t;
                              });
                            },
                            onPenaltyChanged: (p) {
                              setStateDialog(() {
                                selectedPenalty = p;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _exitGroup(
    Future<void> Function() action,
    String success,
  ) async {
    if (_leaving) return;
    final detail = ModalRoute.of(context);
    if (detail == null || !detail.isActive) return;

    _leaving = true;
    final completed = await runSocialAction(context, action);
    _leaving = false;
    if (!completed || !mounted || !detail.isActive) return;

    if (detail.isCurrent) {
      AppToast.show(context, success, type: AppToastType.success);
      Navigator.of(context).pop();
    } else {
      // 응답을 기다리는 동안 연 다른 화면은 닫지 않는다.
      Navigator.of(context).removeRoute(detail);
    }
  }

  void _showDeleteConfirmDialog(MoldoGroup group) {
    SegaConfirmDialog.show(
      context: context,
      title: '모임 해체',
      content:
          '정말로 [${group.groupName}] 모임을 해체하시겠습니까?\n해체 시 모임 정보와 방명록 등 모든 데이터가 완전히 삭제됩니다.',
      confirmText: '해체하기',
      isDangerous: true,
      onConfirm: () => _exitGroup(
        () => widget.socialService.deleteGroup(group.groupId),
        '${group.groupName} 모임이 해체되었습니다.',
      ),
    );
  }

  void _showLeaveConfirmDialog(MoldoGroup group) {
    final isCreator = group.creatorUid == widget.myUid;
    final otherMembers =
        group.members.where((uid) => uid != widget.myUid).toList();

    showDialog(
      context: context,
      builder: (context) {
        if (isCreator && otherMembers.isNotEmpty) {
          // 방장이면서 다른 멤버가 있는 경우 -> 위임하고 나가기 필요
          String? selectedMemberUid;

          return LiveStreamBuilder<List<MateStatus>>(
            queryKey: group.members.join(','),
            create: () =>
                widget.socialService.getGroupMembersStatusStream(group.members),
            builder: (context, snapshot) {
              final List<MateStatus> mates = snapshot.data ?? [];
              final otherMates =
                  mates.where((m) => m.uid != widget.myUid).toList();

              return StatefulBuilder(
                builder: (context, setStateDialog) {
                  return AlertDialog(
                    backgroundColor: _c.neutralPrimaryStrong,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: _c.danger, width: 1.2),
                    ),
                    title: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: _c.danger),
                        const SizedBox(width: 8),
                        Text('방장 권한 위임 후 나가기',
                            style: TextStyle(
                                color: _c.heading,
                                fontSize: 14,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '방장은 모임을 그냥 나갈 수 없습니다.\n새로운 방장으로 위임할 메이트를 아래에서 선택해 주세요.',
                          style: TextStyle(
                              color: _c.bodySubtle, fontSize: 12, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        if (snapshot.connectionState == ConnectionState.waiting)
                          Center(
                              child: CircularProgressIndicator(
                                  color: _c.tertiaryBrandStrong))
                        else if (otherMates.isEmpty)
                          Text('위임할 수 있는 다른 멤버 정보 로딩 중...',
                              style:
                                  TextStyle(color: _c.bodySubtle, fontSize: 11))
                        else
                          DropdownButtonFormField<String>(
                            initialValue: selectedMemberUid,
                            dropdownColor: _c.neutralPrimaryStrong,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: _c.dark,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            hint: Text('위임할 메이트 선택',
                                style: TextStyle(
                                    color: _c.bodySubtle, fontSize: 12)),
                            style: TextStyle(color: _c.heading, fontSize: 12),
                            items: otherMates.map((mate) {
                              return DropdownMenuItem<String>(
                                value: mate.uid,
                                child: Text(mate.nickname),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setStateDialog(() {
                                selectedMemberUid = val;
                              });
                            },
                          ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child:
                            Text('취소', style: TextStyle(color: _c.bodySubtle)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              selectedMemberUid == null ? _c.body : _c.danger,
                        ),
                        onPressed: selectedMemberUid == null
                            ? null
                            : () async {
                                Navigator.pop(context); // 위임 확인창 닫기

                                await _exitGroup(() async {
                                  await widget.socialService.delegateCreator(
                                      group.groupId,
                                      widget.myUid,
                                      selectedMemberUid!);
                                  await widget.socialService
                                      .leaveGroup(group.groupId, widget.myUid);
                                }, '방장 권한을 위임하고 ${group.groupName}에서 퇴장했습니다.');
                              },
                        child: Text('위임 후 나가기',
                            style: TextStyle(
                                color: _c.heading,
                                fontSize: 12,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  );
                },
              );
            },
          );
        } else {
          // 방장이 아니거나, 멤버가 나 한 명뿐인 경우
          final exitMsg = isCreator
              ? '회원님이 유일한 멤버이므로 나가면 모임방이 완전히 해체(삭제)됩니다. 나가시겠습니까?'
              : '${group.groupName} 모임방에서 나가시겠습니까?\n모임 룰 동기화 설정이 해제됩니다.';
          final actionBtnText = isCreator ? '해체 및 나가기' : '나가기';

          return SegaConfirmDialog(
            title: isCreator ? '모임 해체 및 나가기' : '모임방 나가기',
            content: exitMsg,
            confirmText: actionBtnText,
            isDangerous: true,
            onConfirm: () => _exitGroup(
              () => isCreator
                  ? widget.socialService.deleteGroup(group.groupId)
                  : widget.socialService
                      .leaveGroup(group.groupId, widget.myUid),
              isCreator
                  ? '${group.groupName} 모임이 해체 및 종료되었습니다.'
                  : '${group.groupName}에서 정상 탈퇴 처리되었습니다.',
            ),
          );
        }
      },
    );
  }

  void _postGuestbook(MoldoGroup group) async {
    final text = _guestbookController.text.trim();
    if (text.isEmpty) return;

    // 1. 개인정보 및 스팸 차단
    if (ContentFilter.hasRestrictedContent(text)) {
      if (mounted) {
        SegaConfirmDialog.show(
          context: context,
          title: '게시 차단 알림 🚫',
          content:
              '개인정보(전화번호, 카톡 ID, 이메일) 또는 상업적 홍보 및 음란성 내용이 감지되어 등록할 수 없습니다.',
          confirmText: '확인',
          cancelText: '',
          isDangerous: true,
          onConfirm: () {},
        );
      }
      return;
    }

    // 2. 비속어 마스킹 필터링
    final cleanedText = ContentFilter.cleanText(text);

    final myNickname = currentUserDisplayName;
    final posted = await runSocialAction(
      context,
      () => widget.socialService.postGuestbookMessage(
        group.groupId,
        widget.myUid,
        myNickname,
        cleanedText,
      ),
    );

    if (!posted || !mounted) return;
    _guestbookController.clear();
    FocusScope.of(context).unfocus();
  }

  // 방장 전용 대기멤버 승인 관리 팝업
  void _showWaitingMembersDialog(MoldoGroup group) {
    int activeTab = 0; // 0: 가입 신청, 1: 참여 멤버

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return LiveStreamBuilder<MoldoGroup>(
              queryKey: widget.groupId,
              create: () =>
                  widget.socialService.getGroupDetailStream(widget.groupId),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final currentGroup = snapshot.data!;
                final waitingList = currentGroup.waitingMembers;
                final membersList = currentGroup.members;

                final uids = [...waitingList, ...membersList];
                // 이름을 못 읽어도 승인과 내보내기는 남는다.
                Widget dialog(AsyncSnapshot<List<MateStatus>> mates) {
                  final names = {
                    for (final mate in mates.data ?? const <MateStatus>[])
                      if (mate.nickname.isNotEmpty) mate.uid: mate.nickname,
                  };
                  return SegaDialog(
                    title: '모임 멤버 관리 👑',
                    kicker: 'MEMBERS',
                    showCloseButton: true,
                    actions: [
                      SegaButton(
                        label: '닫기',
                        variant: SegaButtonVariant.ghost,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                    body: SizedBox(
                      width: double.maxFinite,
                      height: 320,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 가로 탭 바
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () =>
                                      setModalState(() => activeTab = 0),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: activeTab == 0
                                              ? _c.tertiaryBrandStrong
                                              : Colors.transparent,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      '가입 신청 (${waitingList.length})',
                                      style: TextStyle(
                                        color: activeTab == 0
                                            ? _c.tertiaryBrandStrong
                                            : _c.bodySubtle,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () =>
                                      setModalState(() => activeTab = 1),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: activeTab == 1
                                              ? _c.tertiaryBrandStrong
                                              : Colors.transparent,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      '참여 멤버 (${membersList.length})',
                                      style: TextStyle(
                                        color: activeTab == 1
                                            ? _c.tertiaryBrandStrong
                                            : _c.bodySubtle,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // 탭 콘텐츠 분기
                          Expanded(
                            child: activeTab == 0
                                ? (waitingList.isEmpty
                                    ? Center(
                                        child: Text(
                                          '승인 대기 중인 유저가 없습니다.',
                                          style: TextStyle(
                                              color: _c.bodySubtle,
                                              fontSize: 11),
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: waitingList.length,
                                        itemBuilder: (context, index) {
                                          final waitUid = waitingList[index];
                                          final waitNickname = names[waitUid] ??
                                              (waitUid.startsWith('mock_user_')
                                                  ? '신청 메이트 $index'
                                                  : '신규 몰두러 (신청자)');
                                          return Container(
                                            margin: const EdgeInsets.symmetric(
                                                vertical: 4),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: _c.heading
                                                  .withValues(alpha: 0.02),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    waitNickname,
                                                    style: TextStyle(
                                                        color: _c.heading,
                                                        fontSize: 11.5),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                Row(
                                                  children: [
                                                    TextButton(
                                                      onPressed: () async {
                                                        await runSocialAction(
                                                          context,
                                                          () => widget
                                                              .socialService
                                                              .rejectMember(
                                                                  currentGroup
                                                                      .groupId,
                                                                  waitUid),
                                                        );
                                                        if (!context.mounted) {
                                                          return;
                                                        }
                                                        setModalState(() {});
                                                      },
                                                      child: const Text('거절',
                                                          style: TextStyle(
                                                              color: Colors
                                                                  .redAccent,
                                                              fontSize: 11)),
                                                    ),
                                                    ElevatedButton(
                                                      style: ElevatedButton
                                                          .styleFrom(
                                                        backgroundColor:
                                                            _c.success,
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                horizontal: 10),
                                                        minimumSize:
                                                            const Size(40, 26),
                                                        shape:
                                                            RoundedRectangleBorder(
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            6)),
                                                      ),
                                                      onPressed: () async {
                                                        await runSocialAction(
                                                          context,
                                                          () => widget
                                                              .socialService
                                                              .approveMember(
                                                                  currentGroup
                                                                      .groupId,
                                                                  waitUid),
                                                        );
                                                        if (!context.mounted) {
                                                          return;
                                                        }
                                                        setModalState(() {});
                                                      },
                                                      child: Text('승인',
                                                          style: TextStyle(
                                                              color: _c.heading,
                                                              fontSize: 11)),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ))
                                : ListView.builder(
                                    itemCount: membersList.length,
                                    itemBuilder: (context, index) {
                                      final memberUid = membersList[index];
                                      final isCreator =
                                          memberUid == currentGroup.creatorUid;
                                      final isMe = memberUid == widget.myUid;

                                      String memberNickname = isMe
                                          ? '나'
                                          : names[memberUid] ??
                                              (memberUid
                                                      .startsWith('mock_user_')
                                                  ? '메이트 $index'
                                                  : '팀원 메이트');
                                      if (isCreator) {
                                        memberNickname += ' 👑(방장)';
                                      }

                                      return Container(
                                        margin: const EdgeInsets.symmetric(
                                            vertical: 4),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: _c.heading
                                              .withValues(alpha: 0.02),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                memberNickname,
                                                style: TextStyle(
                                                  color: isMe
                                                      ? _c.tertiaryBrandStrong
                                                      : _c.heading,
                                                  fontSize: 11.5,
                                                  fontWeight: isMe
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            // 자신(방장)은 스스로 강퇴할 수 없음
                                            if (!isMe)
                                              IconButton(
                                                icon: Icon(
                                                    Icons
                                                        .remove_circle_outline_rounded,
                                                    color: _c.danger,
                                                    size: 18),
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(),
                                                tooltip: '강퇴하기',
                                                onPressed: () async {
                                                  SegaConfirmDialog.show(
                                                    context: context,
                                                    title: '멤버 강퇴 경고 ⚠️',
                                                    content:
                                                        '이 멤버를 정말 강퇴하시겠습니까?\n강퇴되는 유저는 이 모임방에 다시 가입할 수 없습니다.',
                                                    confirmText: '강퇴',
                                                    isDangerous: true,
                                                    onConfirm: () async {
                                                      await runSocialAction(
                                                        this.context,
                                                        () => widget
                                                            .socialService
                                                            .kickMember(
                                                                currentGroup
                                                                    .groupId,
                                                                memberUid),
                                                      );
                                                    },
                                                  );
                                                },
                                              ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return LiveStreamBuilder<List<MateStatus>>(
                  queryKey: uids.join(','),
                  create: () =>
                      widget.socialService.getGroupMembersStatusStream(uids),
                  builder: (context, mates) => dialog(mates),
                  errorBuilder: (context, error, retry) =>
                      dialog(const AsyncSnapshot.nothing()),
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LiveStreamBuilder<MoldoGroup>(
      queryKey: widget.groupId,
      create: () => widget.socialService.getGroupDetailStream(widget.groupId),
      errorBuilder: (context, error, retry) => AppScaffold(
        title: '',
        body: LoadFailureView(message: '$error', onRetry: retry),
      ),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return AppScaffold(
            title: '',
            body: Center(
                child:
                    CircularProgressIndicator(color: _c.tertiaryBrandStrong)),
          );
        }
        final group = snapshot.data!;
        _promptMeetReminderOnce(group);
        final isCreator = group.creatorUid == widget.myUid;

        return AppScaffold(
          title: group.groupName,
          actions: [
            if (isCreator)
              TextButton(
                onPressed: () => _showWaitingMembersDialog(group),
                child: Text(
                  group.waitingMembers.isEmpty
                      ? '승인'
                      : '승인 ${group.waitingMembers.length}',
                  style: TextStyle(
                    color: _c.brand,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            PopupMenuButton<String>(
              color: _c.neutralPrimaryMedium,
              tooltip: '모임 메뉴',
              onSelected: (value) {
                switch (value) {
                  case 'settings':
                    _showGroupSettingsDialog(group);
                    break;
                  case 'delete':
                    _showDeleteConfirmDialog(group);
                    break;
                  case 'leave':
                    _showLeaveConfirmDialog(group);
                    break;
                }
              },
              itemBuilder: (context) => [
                if (isCreator)
                  PopupMenuItem(
                    value: 'settings',
                    child: Text('모임 설정', style: TextStyle(color: _c.heading)),
                  ),
                if (isCreator)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('모임 해체', style: TextStyle(color: _c.danger)),
                  ),
                PopupMenuItem(
                  value: 'leave',
                  child: Text('모임 나가기', style: TextStyle(color: _c.body)),
                ),
              ],
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  '메뉴',
                  style: TextStyle(
                    color: _c.body,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
          body: SafeArea(child: _buildDetailBody(group, isCreator)),
        );
      },
    );
  }

  /// 넓은 화면에서는 모임 정보를 왼쪽에 두고 탭을 오른쪽에 둔다.
  Widget _buildDetailBody(MoldoGroup group, bool isCreator) {
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 모임 기본 대시보드 요약부
        _buildGroupHeaderSummary(group),

        // 1.2 출석 현황 및 출석체크 (접기에서 완전히 나와 항상 즉시 노출)
        if (isMeetDayToday(group.meetDays, DateTime.now()))
          Padding(
              padding: const EdgeInsets.fromLTRB(SegaSpacing.sm, SegaSpacing.sm,
                  SegaSpacing.sm, SegaSpacing.xs),
              child: _buildAttendancePanel(group)),
      ],
    );
    final tabBar = _DetailTabBar(
      tabBar: TabBar(
        controller: _detailTabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        indicatorColor: _c.brand,
        labelColor: _c.brand,
        unselectedLabelColor: _c.bodySubtle,
        indicatorWeight: 2.5,
        labelStyle: SegaTextStyles.bodySmall
            .copyWith(fontWeight: FontWeight.bold, color: _c.brand),
        unselectedLabelStyle:
            SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
        tabs: const [
          Tab(text: '실시간'),
          Tab(text: '몬스터'),
          Tab(text: '한줄 각오'),
          Tab(text: '몰두 랭킹'),
          Tab(text: '게임 랭킹'),
        ],
      ),
    );
    final tabView = TabBarView(
      controller: _detailTabController,
      children: [
        _buildLiveGrid(group),
        _buildBossRaidTab(group, isCreator),
        _buildGuestbookTab(group),
        _buildGroupRanking(group),
        _buildGameRankingTab(group),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = AppPageBody.fitsTwoColumns(constraints.maxWidth);
        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppPageBody.maxWidthFor(twoColumns: twoColumns),
            ),
            child: twoColumns
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: SegaSpacing.md,
                    children: [
                      Expanded(child: SingleChildScrollView(child: summary)),
                      Expanded(
                        child: Column(
                          children: [tabBar, Expanded(child: tabView)],
                        ),
                      ),
                    ],
                  )
                : NestedScrollView(
                    physics: const BouncingScrollPhysics(),
                    headerSliverBuilder: (context, _) => [
                      SliverToBoxAdapter(child: summary),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _StickyTabBarDelegate(tabBar),
                      ),
                    ],
                    body: tabView,
                  ),
          ),
        );
      },
    );
  }

  String _weekdayBadge(List<int> days) {
    final names = ['월', '화', '수', '목', '금', '토', '일'];
    final sorted = List<int>.from(days)..sort();
    return sorted.map((d) => names[d - 1]).join('·');
  }

  Widget _buildAttendancePanel(MoldoGroup group) {
    final isCheckedIn = group.checkedInMembers.contains(widget.myUid);
    final isExcused = group.excusedMembers.contains(widget.myUid);

    var isLate = false;
    if (group.meetTime != 'none') {
      final parts = group.meetTime.split(':');
      if (parts.length == 2) {
        final hour = int.tryParse(parts[0]) ?? 0;
        final minute = int.tryParse(parts[1]) ?? 0;
        final now = DateTime.now();
        final limit = DateTime(now.year, now.month, now.day, hour, minute);
        isLate = now.isAfter(limit);
      }
    }

    final accentColor = isCheckedIn
        ? _c.success
        : isExcused
            ? _c.fgBrand
            : isLate
                ? _c.danger
                : _c.success;
    final attendanceCount = group.checkedInMembers.length;
    final passCount = group.excusedMembers.length;
    final hasAttendanceHistory =
        group.checkedInMembers.isNotEmpty || group.excusedMembers.isNotEmpty;

    return SegaCard(
      backgroundColor: _c.neutralPrimaryMedium,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '오늘 출석',
                style: TextStyle(
                  color: _c.heading,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(
                '출석 $attendanceCount · 패스 $passCount',
                style: TextStyle(color: _c.bodySubtle, fontSize: 10.5),
              ),
            ],
          ),
          if (group.meetTime != 'none') ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: _c.heading.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                group.meetDays.isEmpty
                    ? '약속 ⏰${group.meetTime} (매일) / 패널티 💎${group.penaltyGems}'
                    : '약속 ⏰${group.meetTime} (${_weekdayBadge(group.meetDays)}) / 패널티 💎${group.penaltyGems}',
                style: TextStyle(
                  color: _c.body,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (!hasAttendanceHistory)
            Text(
              '아직 출석한 멤버가 없습니다. 지금 바로 체크할 수 있어요.',
              style: TextStyle(color: _c.bodySubtle, fontSize: 11),
            )
          else
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ...group.checkedInMembers.map((memberUid) {
                    final index = group.checkedInMembers.indexOf(memberUid) + 1;
                    final nickname = memberUid.startsWith('mock_user_')
                        ? '메이트 $index'
                        : (memberUid == widget.myUid ? '나' : '팀원');
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message: '$nickname 출석',
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: _c.success.withValues(alpha: 0.14),
                          child: Text(
                            nickname.substring(0, 1),
                            style: TextStyle(
                              color: _c.successStrong,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  ...group.excusedMembers.map((memberUid) {
                    final index = group.excusedMembers.indexOf(memberUid) + 1;
                    final nickname = memberUid.startsWith('mock_user_')
                        ? '패스 $index'
                        : (memberUid == widget.myUid ? '나' : '팀원');
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message: '$nickname 패스',
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: _c.brand.withValues(alpha: 0.16),
                          child: Text(
                            nickname.substring(0, 1),
                            style: TextStyle(
                              color: _c.fgBrand,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (isCheckedIn || isExcused)
            Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accentColor.withValues(alpha: 0.28)),
              ),
              child: Text(
                isCheckedIn ? '출석 완료' : '오늘 패스 완료',
                style: TextStyle(
                  color: accentColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            Row(
              children: [
                if (group.meetTime != 'none' &&
                    !isLate &&
                    isMeetDayToday(group.meetDays, DateTime.now())) ...[
                  Expanded(
                    child: SegaButton(
                      label: '오늘 패스',
                      variant: SegaButtonVariant.brand,
                      size: SegaButtonSize.sm,
                      fullWidth: true,
                      onPressed: () async {
                        SegaConfirmDialog.show(
                          context: context,
                          title: '오늘 약속 패스',
                          content:
                              '오늘 출석이 어렵다면 미리 패스를 등록할 수 있어요. 지각 벌금은 면제되고 모임 피드에 공유됩니다.',
                          confirmText: '등록',
                          onConfirm: () async {
                            await runSocialAction(
                              context,
                              () => widget.socialService.excuseMemberFromGroup(
                                group.groupId,
                                widget.myUid,
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SegaButton(
                    label: isLate ? '지각 출석' : '출석',
                    variant: isLate
                        ? SegaButtonVariant.danger
                        : SegaButtonVariant.success,
                    size: SegaButtonSize.sm,
                    fullWidth: true,
                    onPressed: () async {
                      if (isLate && group.penaltyGems > 0) {
                        SegaConfirmDialog.show(
                          context: context,
                          title: '지각 출석 확인',
                          content:
                              '약속 시각 ${group.meetTime}을 넘겼습니다. 지각으로 ${group.penaltyGems}젬이 차감됩니다. 계속 출석하시겠습니까?',
                          confirmText: '지각 출석',
                          isDangerous: true,
                          onConfirm: () async {
                            await runSocialAction(
                              context,
                              () => widget.socialService.checkInGroup(
                                group.groupId,
                                widget.myUid,
                                isLate: true,
                              ),
                            );
                          },
                        );
                      } else {
                        await runSocialAction(
                          context,
                          () => widget.socialService.checkInGroup(
                            group.groupId,
                            widget.myUid,
                            isLate: false,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _openGameZone(MoldoGroup group) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => GameZoneScreen(
          groupId: group.groupId,
          socialService: widget.socialService,
        ),
      ),
    );
  }

  Widget _buildBossRaidTab(MoldoGroup group, bool isCreator) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(SegaSpacing.sm),
      child: _buildBossRaidPanel(group, isCreator),
    );
  }

  Widget _buildBossRaidPanel(MoldoGroup group, bool isCreator) {
    final hasBossDefeated = group.bossCurrentHp <= 0;
    final progress = hasBossDefeated
        ? 0.0
        : (group.bossCurrentHp / group.bossMaxHp).clamp(0.0, 1.0);

    return SegaCard(
      backgroundColor: _c.neutralPrimaryMedium,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: hasBossDefeated
                      ? _c.success.withValues(alpha: 0.1)
                      : _c.danger.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    hasBossDefeated
                        ? '🎉'
                        : (group.bossName.split(' ').length > 1
                            ? group.bossName.split(' ').last
                            : '👾'),
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          hasBossDefeated ? '보스 퇴치 성공!' : group.bossName,
                          style: TextStyle(
                              color: _c.heading,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: _c.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '보상 💎${group.bossRewardGems}',
                            style: TextStyle(
                                color: _c.warning,
                                fontSize: 9,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasBossDefeated
                          ? '새로운 게으름 몬스터 소환 대기 중..'
                          : '모임원의 몰두 포인트가 보스에게 데미지로 들어갑니다.',
                      style: TextStyle(color: _c.bodySubtle, fontSize: 10),
                    ),
                  ],
                ),
              ),
              if (hasBossDefeated && isCreator)
                SegaButton(
                  label: '새 소환',
                  variant: SegaButtonVariant.success,
                  size: SegaButtonSize.xs,
                  onPressed: () => runSocialAction(
                    context,
                    () => widget.socialService.resetBoss(group.groupId),
                  ),
                ),
            ],
          ),
          if (!hasBossDefeated) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: _c.heading.withValues(alpha: 0.06),
                valueColor: AlwaysStoppedAnimation<Color>(
                  Color.lerp(_c.danger, _c.orange, progress)!,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('게으름 지수 HP',
                    style: TextStyle(color: _c.bodySubtle, fontSize: 9)),
                Text(
                  '${group.bossCurrentHp} / ${group.bossMaxHp}',
                  style: TextStyle(
                      color: _c.danger,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'MavenPro'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SegaButton(
              label: '두뇌 게임 하기',
              variant: SegaButtonVariant.danger,
              size: SegaButtonSize.sm,
              icon: const Icon(Icons.sports_esports_rounded, size: 16),
              fullWidth: true,
              onPressed: () => _openGameZone(group),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupHeaderSummary(MoldoGroup group) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: _c.neutralPrimaryStrong.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(group.description,
              style: TextStyle(color: _c.bodySubtle, fontSize: 11.5)),
          if (group.focusSchedules.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '고정 집중 시간대 '
              '${group.meetDays.isEmpty ? '매일' : _weekdayBadge(group.meetDays)} '
              '${group.focusSchedules.join(', ')}',
              style: TextStyle(color: _c.body, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SegaBadge(
                label: group.targetStudySeconds > 0
                    ? '하루 목표 ${formatDurationShort(group.targetStudySeconds)}'
                    : '자유 집중',
                variant: SegaBadgeVariant.tertiary,
                size: SegaBadgeSize.defaultSize,
              ),
              SegaBadge(
                label: '멤버 ${group.members.length}명',
                variant: SegaBadgeVariant.alternative,
                size: SegaBadgeSize.defaultSize,
              ),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: group.inviteCode));
                  AppToast.show(context, '초대 코드가 클립보드에 복사되었습니다!',
                      type: AppToastType.success);
                },
                child: SegaBadge(
                  label: '초대코드: ${group.inviteCode}',
                  variant: SegaBadgeVariant.brand,
                  size: SegaBadgeSize.defaultSize,
                  icon: const Icon(Icons.copy_rounded, size: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGuestbookTab(MoldoGroup group) {
    final guestbookList = group.guestbook.reversed.toList();

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.chat_bubble_outline_rounded,
                  color: _c.tertiaryBrandStrong, size: 14),
              const SizedBox(width: 6),
              Text(
                '오늘의 멤버 각오',
                style: TextStyle(
                    color: _c.heading,
                    fontSize: 13,
                    fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 한줄 방명록 작성창
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: SegaTextField(
                    controller: _guestbookController,
                    hint: '오늘 나의 몰두 각오 한 줄 남기기...',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SegaButton(
                label: '등록',
                variant: SegaButtonVariant.brand,
                size: SegaButtonSize.sm,
                onPressed: () => _postGuestbook(group),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 방명록 리스트
          if (guestbookList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 40),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.speaker_notes_off_rounded,
                      color: _c.bodySubtle, size: 36),
                  const SizedBox(height: 8),
                  Text(
                    '아직 남겨진 각오가 없습니다.\n오늘 첫 마디를 작성해 보세요!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: _c.bodySubtle, fontSize: 11, height: 1.4),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: guestbookList.length,
              itemBuilder: (context, index) {
                final gb = guestbookList[index];
                final reportCount = gb['reportCount'] ?? 0;
                final isBlind = reportCount >= 3;
                final messageText = isBlind
                    ? '신고 누적으로 블라인드 처리된 메시지입니다.'
                    : (gb['message'] ?? '');

                return SegaCard(
                  backgroundColor: _c.neutralPrimaryMedium,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '${gb['nickname']}: ',
                        style: SegaTextStyles.caption.copyWith(
                          color:
                              isBlind ? _c.bodySubtle : _c.tertiaryBrandStrong,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          messageText,
                          style: SegaTextStyles.caption.copyWith(
                            color: isBlind ? _c.bodySubtle : _c.body,
                            fontStyle:
                                isBlind ? FontStyle.italic : FontStyle.normal,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isBlind)
                        IconButton(
                          icon: Icon(Icons.report_gmailerrorred_rounded,
                              color: _c.bodySubtle, size: 14),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: '신고하기',
                          onPressed: () async {
                            SegaConfirmDialog.show(
                              context: context,
                              title: '방명록 신고',
                              content:
                                  '이 한마디 글을 부적절한 유해 컨텐츠로 신고하시겠습니까?\n신고가 3회 이상 누적되면 글이 자동으로 블라인드 처리됩니다.',
                              confirmText: '신고',
                              isDangerous: true,
                              onConfirm: () async {
                                final reported = await runSocialAction(
                                  this.context,
                                  () => widget.socialService
                                      .reportGuestbookMessage(
                                    group.groupId,
                                    '${gb['id'] ?? gb['time']}',
                                  ),
                                );
                                if (reported && mounted) {
                                  AppToast.show(this.context, '신고가 접수되었습니다.',
                                      type: AppToastType.success);
                                }
                              },
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildLiveGrid(MoldoGroup group) {
    return LiveStreamBuilder<List<MateStatus>>(
      queryKey: group.members.join(','),
      create: () =>
          widget.socialService.getGroupMembersStatusStream(group.members),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final mates = snapshot.data!;

        if (mates.isEmpty) {
          return Center(
              child: Text('참여 중인 멤버 정보가 없습니다.',
                  style: TextStyle(color: _c.bodySubtle)));
        }

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.05,
          ),
          itemCount: mates.length,
          itemBuilder: (context, index) {
            final mate = mates[index];
            return _MeteGridItem(
              mate: mate,
              groupId: group.groupId,
              groupTargetSeconds: group.targetStudySeconds,
              onProfileTap: () {
                showDialog(
                  context: context,
                  barrierColor: _c.black.withValues(alpha: 0.75),
                  builder: (context) => MateProfileDialog(mate: mate),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildGroupRanking(MoldoGroup group) {
    return LiveStreamBuilder<List<MateStatus>>(
      queryKey: group.members.join(','),
      create: () =>
          widget.socialService.getGroupMembersStatusStream(group.members),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final mates = snapshot.data!;

        // 랭킹 산출 (오늘 획득한 포인트 순)
        final now = DateTime.now();
        final today = now.toIso8601String().substring(0, 10);
        final rankedMates = [for (final mate in mates) mate.asOf(now)];
        rankedMates.sort((a, b) {
          return b.focusMinutesOn(today).compareTo(a.focusMinutesOn(today));
        });

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: rankedMates.length,
          itemBuilder: (context, index) {
            final mate = rankedMates[index];
            final rank = index + 1;
            final points = mate.focusMinutesOn(today); // 몰두 포인트 = 집중한 분

            return SegaCard(
              backgroundColor: _c.neutralPrimaryMedium,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    alignment: Alignment.center,
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        color:
                            rank <= 3 ? _c.tertiaryBrandStrong : _c.bodySubtle,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StoneAvatar(
                    level: mate.avatarLevel,
                    equipped: mate.equippedAvatar,
                    size: 32,
                    backgroundColor: _c.neutralPrimaryMedium,
                    semanticLabel: '${mate.nickname} 원석 캐릭터',
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mate.nickname,
                            style: TextStyle(
                                color: _c.heading,
                                fontSize: 13,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(
                          mate.focusSubject.isNotEmpty
                              ? mate.focusSubject
                              : '대기 중',
                          style: TextStyle(color: _c.bodySubtle, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('$points P',
                          style: TextStyle(
                              color: _c.tertiaryBrandStrong,
                              fontWeight: FontWeight.bold,
                              fontSize: 13)),
                      Text('$points분 집중',
                          style: TextStyle(color: _c.bodySubtle, fontSize: 10)),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildGameRankingTab(MoldoGroup group) {
    return LiveStreamBuilder<List<MateStatus>>(
      queryKey: group.members.join(','),
      create: () =>
          widget.socialService.getGroupMembersStatusStream(group.members),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
              child: CircularProgressIndicator(color: _c.tertiaryBrandStrong));
        }
        final mates = snapshot.data!;
        final Map<String, MateStatus> mateMap = {for (var m in mates) m.uid: m};

        final gameId = _selectedGameTabIndex == 0
            ? 'slasher'
            : (_selectedGameTabIndex == 1 ? 'stroop' : 'breathe');
        final gameTitle = _selectedGameTabIndex == 0
            ? '잡념 브레이커'
            : (_selectedGameTabIndex == 1 ? '스트루프 컬러 매처' : '평온 호흡 플로우');
        final gameColor = _selectedGameTabIndex == 0
            ? _c.tertiaryBrandStrong
            : (_selectedGameTabIndex == 1
                ? _c.secondaryBrand
                : _c.tertiaryBrand);

        final List<MapEntry<String, int>> gameRankings = [];
        group.gameScores.forEach((uid, scoresMap) {
          if (scoresMap is Map && scoresMap.containsKey(gameId)) {
            final score = scoresMap[gameId] as int;
            gameRankings.add(MapEntry(uid, score));
          }
        });

        gameRankings.sort((a, b) => b.value.compareTo(a.value));

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: SegaSpacing.sm, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '종목별 최고 점수 랭킹',
                        style: TextStyle(
                            color: _c.body,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    SegaButton(
                      label: '게임 존',
                      variant: SegaButtonVariant.tertiary,
                      size: SegaButtonSize.xs,
                      icon: const Icon(Icons.sports_esports_rounded, size: 14),
                      onPressed: () => _openGameZone(group),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: SegaSpacing.sm),
                child: SegaCard(
                  backgroundColor: _c.neutralPrimaryMedium,
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      _buildGameTabButton(0, '잡념브레이커', _c.tertiaryBrandStrong),
                      _buildGameTabButton(1, '스트루프', _c.secondaryBrand),
                      _buildGameTabButton(2, '호흡플로우', _c.tertiaryBrand),
                    ],
                  ),
                ),
              ),
            ),
            if (gameRankings.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.emoji_events_outlined,
                          color: _c.bodySubtle, size: 40),
                      const SizedBox(height: 8),
                      Text(
                        '아직 \'$gameTitle\'에 도전한\n메이트가 없습니다.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: _c.bodySubtle, fontSize: 11.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                    horizontal: SegaSpacing.sm, vertical: 12),
                sliver: SliverList.builder(
                  itemCount: gameRankings.length,
                  itemBuilder: (context, index) {
                    final entry = gameRankings[index];
                    final uid = entry.key;
                    final score = entry.value;
                    final mate = mateMap[uid];
                    final nickname = mate?.nickname ?? '탈퇴한 메이트';
                    final rank = index + 1;

                    return SegaCard(
                      backgroundColor: _c.neutralPrimaryMedium,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '$rank',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: rank <= 3 ? gameColor : _c.bodySubtle,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          StoneAvatar(
                            level: mate?.avatarLevel ?? 1,
                            equipped: mate?.equippedAvatar ?? const {},
                            size: 28,
                            backgroundColor: _c.neutralPrimaryMedium,
                            semanticLabel: '$nickname 원석 캐릭터',
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              nickname,
                              style: TextStyle(
                                  color: _c.heading,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '$score 점',
                            style: TextStyle(
                                color: gameColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildGameTabButton(int index, String label, Color color) {
    final isSelected = _selectedGameTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedGameTabIndex = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color:
                isSelected ? color.withValues(alpha: 0.15) : Colors.transparent,
            border: Border.all(
              color: isSelected ? color : Colors.transparent,
              width: 2,
            ),
          ),
          child: Text(
            label,
            style: SegaTextStyles.caption.copyWith(
              color: isSelected ? color : _c.bodySubtle,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final _DetailTabBar tabBar;

  _StickyTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.height;

  @override
  double get maxExtent => tabBar.height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Material(
      color: c.dark,
      elevation: overlapsContent ? 4 : 0,
      shadowColor: c.black.withValues(alpha: 0.35),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_StickyTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar;
  }
}

/// 모임방 탭바. 위아래에 옅은 선을 둔다.
class _DetailTabBar extends StatelessWidget {
  const _DetailTabBar({required this.tabBar});

  final TabBar tabBar;

  double get height => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.neutralPrimaryStrong,
          border: Border(
            top: BorderSide(color: c.heading.withValues(alpha: 0.06)),
            bottom: BorderSide(color: c.heading.withValues(alpha: 0.08)),
          ),
        ),
        child: tabBar,
      ),
    );
  }
}

/// ---------------------------------------------------------------------------
/// 바둑판(Grid) 멤버 항목 위젯
/// ---------------------------------------------------------------------------
class _MeteGridItem extends StatefulWidget {
  final MateStatus mate;
  final String groupId;
  final int groupTargetSeconds;
  final VoidCallback onProfileTap;

  const _MeteGridItem({
    required this.mate,
    required this.groupId,
    required this.groupTargetSeconds,
    required this.onProfileTap,
  });

  @override
  State<_MeteGridItem> createState() => _MeteGridItemState();
}

class _MeteGridItemState extends State<_MeteGridItem> {
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final mate = widget.mate.asOf(now);
    final isDifferentActivity =
        mate.timerState != 'idle' && !mate.targetsGroup(widget.groupId);
    final todayKey = now.toIso8601String().substring(0, 10);
    final groupFocusedSeconds = mate.groupFocusDate == todayKey
        ? (mate.groupFocusSeconds?[widget.groupId] ?? 0)
        : 0;

    // 실시간 타이머 흐름 및 초과 집중 정보 연산
    String timeLabel = '';
    double progress = 0.0;
    bool isOverTime = false;
    String percentageLabel = '';

    if (mate.timerState != 'idle' &&
        mate.currentSessionStartTime != null &&
        mate.targetDurationMinutes > 0) {
      final elapsed = now.difference(mate.currentSessionStartTime!);
      final totalSeconds = mate.targetDurationMinutes * 60;
      final remainingSeconds = totalSeconds - elapsed.inSeconds;

      if (remainingSeconds > 0) {
        final m = remainingSeconds ~/ 60;
        final s = remainingSeconds % 60;
        timeLabel =
            '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')} 남음';
        progress = (totalSeconds - remainingSeconds) / totalSeconds;
      } else {
        isOverTime = true;
        final overSeconds = elapsed.inSeconds - totalSeconds;
        final m = overSeconds ~/ 60;
        final s = overSeconds % 60;
        timeLabel =
            '+${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')} 초과';

        final achievedPercentage = (elapsed.inSeconds / totalSeconds) * 100;
        percentageLabel = '${achievedPercentage.toStringAsFixed(0)}% 달성 🔥';
        progress = 1.0;
      }
    }

    Color ringColor = _c.bodySubtle;
    BoxDecoration cardDecoration;

    if (mate.timerState == 'focusing') {
      if (isOverTime) {
        ringColor = _c.warning;
        cardDecoration = BoxDecoration(
          color: _c.neutralPrimaryMedium,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _c.warning, width: 2),
          boxShadow: [
            BoxShadow(
              color: _c.warning.withValues(alpha: 0.3),
              blurRadius: 8,
              spreadRadius: 2,
            ),
          ],
        );
      } else {
        ringColor = _c.brand;
        cardDecoration = BoxDecoration(
          color: _c.neutralPrimaryStrong,
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: _c.brand.withValues(alpha: 0.3), width: 1.5),
        );
      }
    } else if (mate.timerState == 'breaking') {
      ringColor = _c.success;
      cardDecoration = BoxDecoration(
        color: _c.neutralPrimaryStrong,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: _c.success.withValues(alpha: 0.2), width: 1.5),
      );
    } else {
      cardDecoration = BoxDecoration(
        color: _c.neutralPrimaryStrong,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: _c.heading.withValues(alpha: 0.04), width: 1.5),
      );
    }

    return Opacity(
      opacity: isDifferentActivity ? 0.45 : 1,
      child: InkWell(
        onTap: widget.onProfileTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: cardDecoration,
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  if (mate.timerState != 'idle' && progress > 0)
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 2,
                        backgroundColor: _c.heading.withValues(alpha: 0.06),
                        valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                      ),
                    ),
                  StoneAvatar(
                    level: mate.avatarLevel,
                    equipped: mate.equippedAvatar,
                    size: 36,
                    backgroundColor: _c.neutralPrimaryMedium,
                    semanticLabel: '${mate.nickname} 원석 캐릭터',
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                mate.nickname,
                style: TextStyle(
                    color: _c.heading,
                    fontWeight: FontWeight.bold,
                    fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                widget.groupTargetSeconds > 0
                    ? '${formatDurationShort(groupFocusedSeconds)} / ${formatDurationShort(widget.groupTargetSeconds)}'
                    : formatDurationShort(groupFocusedSeconds),
                style: TextStyle(
                  color: _c.bodySubtle,
                  fontSize: 9,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                isDifferentActivity
                    ? '다른 활동 중'
                    : switch (mate.timerState) {
                        'focusing' => mate.focusSubject.isNotEmpty
                            ? mate.focusSubject
                            : '몰입 중 🔥',
                        'breaking' => '휴식 중 ☕',
                        'paused' => '일시정지',
                        _ => '대기 중 💤',
                      },
                style: TextStyle(
                  color: mate.timerState == 'focusing'
                      ? (isOverTime ? _c.warning : _c.fgBrand)
                      : (mate.timerState == 'breaking'
                          ? _c.success
                          : _c.bodySubtle),
                  fontSize: 9.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (timeLabel.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  timeLabel,
                  style: TextStyle(
                    color: isOverTime ? _c.warning : _c.body,
                    fontSize: 10,
                    fontFamily: 'MavenPro',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
              if (isOverTime && percentageLabel.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text(
                  percentageLabel,
                  style: TextStyle(
                    color: _c.warning,
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
