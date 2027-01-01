import 'package:moldo/ui/social/sample_labels.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/ui/timer/goal_target_label.dart';
import 'package:moldo/ui/widget/display_labels.dart';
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
import 'package:moldo/ui/widget/section_label.dart';
import 'package:moldo/ui/widget/app_chip.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/live_stream_builder.dart';
import 'package:moldo/ui/social/widget/group_form/weekday_selector.dart';
import 'package:moldo/ui/social/widget/group_form/meet_time_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_goal_time_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_schedule_list.dart';
import 'package:moldo/ui/social/widget/group_notice_offer.dart';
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
          unawaited(offerGroupNotices(this.context));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'groups.title'.tr(),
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
        tabs: [
          Tab(text: 'groups.explore'.tr()),
          Tab(text: 'groups.mine'.tr()),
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
                      label: categoryLabel(cat),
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
            color: _c.heading, semanticLabel: 'groups.create'.tr()),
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
          return _buildEmptyWidget('groups.empty'.tr());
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
          return _buildEmptyWidget('groups.empty_mine'.tr());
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
      GroupDetailBoardScreen.route(
        groupId: group.groupId,
        socialService: _socialService,
        myUid: _myUid,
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
          title: 'groups.restricted'.tr(),
          content: 'groups.kicked'.tr(),
          confirmText: 'common.confirm'.tr(),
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
          title: 'groups.restricted'.tr(),
          content: 'groups.level'
              .tr(args: [group.minLevel.toString(), myLevel.toString()]),
          confirmText: 'common.confirm'.tr(),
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
      AppToast.show(
          context,
          'groups.joined'.tr(
              args: [sampleLabel(group.groupId, group.groupName).toString()]),
          type: AppToastType.success);
      setState(() {});
      await offerGroupNotices(context);
    } else {
      // 2) 승인 필요방 -> 초대코드 다이얼로그 노출
      final inviteController = TextEditingController();
      await showDialog<void>(
        context: context,
        builder: (context) => SegaDialog(
          title: 'groups.private'.tr(),
          kicker: 'INVITE CODE',
          actions: [
            SegaButton(
              label: 'groups.request'.tr(),
              variant: SegaButtonVariant.ghost,
              onPressed: () async {
                Navigator.pop(context);
                final requested = await runSocialAction(
                  this.context,
                  () => _socialService.requestJoinGroup(group.groupId, _myUid),
                );
                if (requested && mounted) {
                  AppToast.show(this.context, 'groups.requested'.tr(),
                      type: AppToastType.success);
                  setState(() {});
                  await offerGroupNotices(this.context);
                }
              },
            ),
            SegaButton(
              label: 'groups.join_code'.tr(),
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
                        this.context,
                        'groups.invited'.tr(args: [
                          sampleLabel(group.groupId, group.groupName).toString()
                        ]),
                        type: AppToastType.success);
                    setState(() {});
                    await offerGroupNotices(this.context);
                  } else {
                    AppToast.show(this.context, 'groups.invalid_code'.tr(),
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
                'groups.code_help'.tr(),
                style: SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
              ),
              const SizedBox(height: 14),
              SegaTextField(
                controller: inviteController,
                hint: 'groups.code_hint'.tr(),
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
                  sampleLabel(group.groupId, group.groupName),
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
                label: categoryLabel(group.category),
                variant: SegaBadgeVariant.alternative,
                size: SegaBadgeSize.defaultSize,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 한 줄 설명
          Text(
            sampleLabel(group.groupId, group.description),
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
                                ? 'groups.goal'.tr(args: [
                                    focusDurationLabel(group.targetStudySeconds)
                                  ])
                                : 'session_start.free_focus'.tr(),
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
                            'groups.members'
                                .tr(args: [group.members.length.toString()]),
                            style: SegaTextStyles.caption
                                .copyWith(color: c.bodySubtle),
                          ),
                        ),
                      ],
                    ),
                    if (group.isApprovalRequired)
                      SegaBadge(
                        label: 'groups.approval'.tr(),
                        variant: SegaBadgeVariant.secondary,
                        size: SegaBadgeSize.defaultSize,
                        icon: Icon(Icons.lock_outline_rounded, size: 12),
                      ),
                    if (group.minLevel > 1)
                      SegaBadge(
                        label: 'groups.level_min'
                            .tr(args: [group.minLevel.toString()]),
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
        label: 'groups.enter'.tr(),
        variant: SegaButtonVariant.brand,
        size: SegaButtonSize.sm,
        onPressed: onEnterTap,
      );
    } else if (isWaiting) {
      return SegaBadge(
        label: 'groups.pending'.tr(),
        variant: SegaBadgeVariant.gray,
        size: SegaBadgeSize.defaultSize,
      );
    } else {
      return SegaButton(
        label: 'groups.join'.tr(),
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

  /// 방장이 가입 신청 알림을 눌러 들어오면 신청 목록까지 연다.
  final bool opensRequests;

  const GroupDetailBoardScreen({
    super.key,
    required this.groupId,
    required this.socialService,
    required this.myUid,
    this.opensRequests = false,
  });

  static Route<void> route({
    required String groupId,
    required SocialService socialService,
    required String myUid,
    bool opensRequests = false,
  }) =>
      MaterialPageRoute(
        settings: RouteSettings(name: 'group/$groupId'),
        builder: (context) => GroupDetailBoardScreen(
          groupId: groupId,
          socialService: socialService,
          myUid: myUid,
          opensRequests: opensRequests,
        ),
      );

  @override
  State<GroupDetailBoardScreen> createState() => _GroupDetailBoardScreenState();
}

class _GroupDetailBoardScreenState extends State<GroupDetailBoardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _detailTabController;
  final _guestbookController = TextEditingController();
  int _selectedGameTabIndex = 0;
  bool _didPromptReminder = false;
  late bool _opensRequests = widget.opensRequests;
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
            AppToast.show(
                context,
                'groups.meet_soon'.tr(args: [
                  group.meetTime.toString(),
                  group.penaltyGems.toString()
                ]),
                type: AppToastType.error);
          }
        });
      }
    }
  }

  /// 신청 알림으로 들어왔으면 처음 받은 모임 정보로 신청 목록을 한 번만 연다.
  void _openRequestsOnce(MoldoGroup group) {
    if (!_opensRequests) return;
    _opensRequests = false;
    if (group.creatorUid != widget.myUid || group.waitingMembers.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showWaitingMembersDialog(group);
    });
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
                setStateDialog(() => nameError = 'groups.name_required'.tr());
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
              AppToast.show(this.context, 'groups.edited'.tr(),
                  type: AppToastType.success);
            }

            return PopScope(
              canPop: !isSaving,
              child: SegaDialog(
                title: 'groups.edit'.tr(),
                kicker: 'GROUP SETTINGS',
                showCloseButton: !isSaving,
                actions: [
                  SegaButton(
                    label: 'common.cancel'.tr(),
                    variant: SegaButtonVariant.ghost,
                    onPressed: isSaving ? null : () => Navigator.pop(context),
                  ),
                  SegaButton(
                    label:
                        isSaving ? 'profile.saving'.tr() : 'groups.apply'.tr(),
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
                            label: 'groups.name'.tr(),
                            hint: 'groups.name'.tr(),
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
                            label: 'groups.description'.tr(),
                            hint: 'groups.description'.tr(),
                            enabled: !isSaving,
                          ),
                          const SizedBox(height: 14),
                          SectionLabel('groups.days'.tr()),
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
                          SectionLabel('groups.daily'.tr()),
                          const SizedBox(height: 6),
                          FocusGoalTimeSelector(
                            totalSeconds: selectedGoalSeconds,
                            onChanged: (s) =>
                                setStateDialog(() => selectedGoalSeconds = s),
                          ),
                          const SizedBox(height: 14),
                          SectionLabel('groups.schedule'.tr()),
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
      title: 'groups.delete'.tr(),
      content: 'groups.delete_confirm'
          .tr(args: [sampleLabel(group.groupId, group.groupName).toString()]),
      confirmText: 'groups.dissolve'.tr(),
      isDangerous: true,
      onConfirm: () => _exitGroup(
        () => widget.socialService.deleteGroup(group.groupId),
        'groups.dissolved'
            .tr(args: [sampleLabel(group.groupId, group.groupName).toString()]),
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
                        Flexible(
                          child: Text('groups.transfer'.tr(),
                              style: TextStyle(
                                  color: _c.heading,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'groups.transfer_info'.tr(),
                          style: TextStyle(
                              color: _c.bodySubtle, fontSize: 12, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        if (snapshot.connectionState == ConnectionState.waiting)
                          Center(
                              child: CircularProgressIndicator(
                                  color: _c.tertiaryBrandStrong))
                        else if (otherMates.isEmpty)
                          Text('groups.loading'.tr(),
                              style:
                                  TextStyle(color: _c.bodySubtle, fontSize: 11))
                        else
                          DropdownButtonFormField<String>(
                            isExpanded: true,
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
                            hint: Text('groups.select'.tr(),
                                style: TextStyle(
                                    color: _c.bodySubtle, fontSize: 12)),
                            style: TextStyle(color: _c.heading, fontSize: 12),
                            items: otherMates.map((mate) {
                              return DropdownMenuItem<String>(
                                value: mate.uid,
                                child:
                                    Text(sampleLabel(mate.uid, mate.nickname)),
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
                        child: Text('common.cancel'.tr(),
                            style: TextStyle(color: _c.bodySubtle)),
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
                                },
                                    'groups.left_transfer'.tr(args: [
                                      sampleLabel(
                                              group.groupId, group.groupName)
                                          .toString()
                                    ]));
                              },
                        child: Text('groups.leave_transfer'.tr(),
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
              ? 'groups.last_member'.tr()
              : 'groups.leave_text'.tr(args: [
                  sampleLabel(group.groupId, group.groupName).toString()
                ]);
          final actionBtnText =
              isCreator ? 'groups.delete_leave'.tr() : 'groups.leave'.tr();

          return SegaConfirmDialog(
            title: isCreator
                ? 'groups.leave_title'.tr()
                : 'groups.exit_title'.tr(),
            content: exitMsg,
            confirmText: actionBtnText,
            isDangerous: true,
            onConfirm: () => _exitGroup(
              () => isCreator
                  ? widget.socialService.deleteGroup(group.groupId)
                  : widget.socialService
                      .leaveGroup(group.groupId, widget.myUid),
              isCreator
                  ? 'groups.closed'.tr(args: [
                      sampleLabel(group.groupId, group.groupName).toString()
                    ])
                  : 'groups.left'.tr(args: [
                      sampleLabel(group.groupId, group.groupName).toString()
                    ]),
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
          title: 'groups.blocked'.tr(),
          content: 'groups.blocked_reason'.tr(),
          confirmText: 'common.confirm'.tr(),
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
                      if (sampleLabel(mate.uid, mate.nickname).isNotEmpty)
                        mate.uid: sampleLabel(mate.uid, mate.nickname),
                  };
                  return SegaDialog(
                    title: 'groups.manage'.tr(),
                    kicker: 'MEMBERS',
                    showCloseButton: true,
                    actions: [
                      SegaButton(
                        label: 'groups.close'.tr(),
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
                                      'groups.requests'.tr(args: [
                                        waitingList.length.toString()
                                      ]),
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
                                      'groups.participants'.tr(args: [
                                        membersList.length.toString()
                                      ]),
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
                                          'groups.no_requests'.tr(),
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
                                                  ? 'groups.applicant_number'
                                                      .tr(args: [
                                                      index.toString()
                                                    ])
                                                  : 'groups.applicant'.tr());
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
                                                      child: Text(
                                                          'groups.reject'.tr(),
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
                                                      child: Text(
                                                          'groups.approve'.tr(),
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
                                          ? 'groups.me'.tr()
                                          : names[memberUid] ??
                                              (memberUid
                                                      .startsWith('mock_user_')
                                                  ? 'groups.member_number'.tr(
                                                      args: [index.toString()])
                                                  : 'groups.teammate'.tr());
                                      if (isCreator) {
                                        memberNickname += 'groups.owner'.tr();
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
                                                tooltip: 'groups.kick'.tr(),
                                                onPressed: () async {
                                                  SegaConfirmDialog.show(
                                                    context: context,
                                                    title: 'groups.kick_title'
                                                        .tr(),
                                                    content:
                                                        'groups.kick_text'.tr(),
                                                    confirmText:
                                                        'groups.remove'.tr(),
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
        _openRequestsOnce(group);
        final isCreator = group.creatorUid == widget.myUid;

        return AppScaffold(
          title: sampleLabel(group.groupId, group.groupName),
          actions: [
            if (isCreator)
              TextButton(
                onPressed: () => _showWaitingMembersDialog(group),
                child: Text(
                  group.waitingMembers.isEmpty
                      ? 'groups.approve'.tr()
                      : 'groups.approve_number'
                          .tr(args: [group.waitingMembers.length.toString()]),
                  style: TextStyle(
                    color: _c.brand,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            PopupMenuButton<String>(
              color: _c.neutralPrimaryMedium,
              tooltip: 'groups.menu_hint'.tr(),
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
                    child: Text('groups.settings'.tr(),
                        style: TextStyle(color: _c.heading)),
                  ),
                if (isCreator)
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('groups.delete'.tr(),
                        style: TextStyle(color: _c.danger)),
                  ),
                PopupMenuItem(
                  value: 'leave',
                  child: Text('groups.leave_group'.tr(),
                      style: TextStyle(color: _c.body)),
                ),
              ],
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'groups.menu'.tr(),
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
        tabs: [
          Tab(text: 'groups.live'.tr()),
          Tab(text: 'groups.boss'.tr()),
          Tab(text: 'groups.notes'.tr()),
          Tab(text: 'groups.ranking'.tr()),
          Tab(text: 'groups.scores'.tr()),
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
    final names = weekdayLabels;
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
                'groups.attendance'.tr(),
                style: TextStyle(
                  color: _c.heading,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(
                'groups.counts'.tr(
                    args: [attendanceCount.toString(), passCount.toString()]),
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
                    ? 'groups.meet_daily'.tr(args: [
                        group.meetTime.toString(),
                        group.penaltyGems.toString()
                      ])
                    : 'groups.meet_days'.tr(args: [
                        group.meetTime.toString(),
                        _weekdayBadge(group.meetDays).toString(),
                        group.penaltyGems.toString()
                      ]),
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
              'groups.check_first'.tr(),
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
                        ? 'groups.member_number'.tr(args: [index.toString()])
                        : (memberUid == widget.myUid
                            ? 'groups.me'.tr()
                            : 'groups.member'.tr());
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message:
                            'groups.present'.tr(args: [nickname.toString()]),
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
                        ? 'groups.pass_number'.tr(args: [index.toString()])
                        : (memberUid == widget.myUid
                            ? 'groups.me'.tr()
                            : 'groups.member'.tr());
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      child: Tooltip(
                        message: 'groups.away'.tr(args: [nickname.toString()]),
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
                isCheckedIn ? 'groups.checked'.tr() : 'groups.passed'.tr(),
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
                      label: 'groups.pass'.tr(),
                      variant: SegaButtonVariant.brand,
                      size: SegaButtonSize.sm,
                      fullWidth: true,
                      onPressed: () async {
                        SegaConfirmDialog.show(
                          context: context,
                          title: 'groups.pass_title'.tr(),
                          content: 'groups.pass_info'.tr(),
                          confirmText: 'groups.post'.tr(),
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
                    label: isLate ? 'groups.late'.tr() : 'groups.check'.tr(),
                    variant: isLate
                        ? SegaButtonVariant.danger
                        : SegaButtonVariant.success,
                    size: SegaButtonSize.sm,
                    fullWidth: true,
                    onPressed: () async {
                      if (isLate && group.penaltyGems > 0) {
                        SegaConfirmDialog.show(
                          context: context,
                          title: 'groups.late_title'.tr(),
                          content: 'groups.late_body'.tr(args: [
                            group.meetTime.toString(),
                            group.penaltyGems.toString()
                          ]),
                          confirmText: 'groups.late'.tr(),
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
                          hasBossDefeated
                              ? 'groups.won'.tr()
                              : monsterLabel(group.bossName),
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
                            'groups.reward'
                                .tr(args: [group.bossRewardGems.toString()]),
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
                          ? 'groups.waiting'.tr()
                          : 'groups.damage'.tr(),
                      style: TextStyle(color: _c.bodySubtle, fontSize: 10),
                    ),
                  ],
                ),
              ),
              if (hasBossDefeated && isCreator)
                SegaButton(
                  label: 'groups.summon'.tr(),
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
                Text('groups.hp'.tr(),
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
              label: 'groups.play'.tr(),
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
          Text(sampleLabel(group.groupId, group.description),
              style: TextStyle(color: _c.bodySubtle, fontSize: 11.5)),
          if (group.focusSchedules.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'groups.schedule_info'.tr(args: [
                (group.meetDays.isEmpty
                        ? 'groups.daily_meet'.tr()
                        : _weekdayBadge(group.meetDays))
                    .toString(),
                group.focusSchedules.join(', ').toString()
              ]),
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
                    ? 'groups.goal'.tr(
                        args: [focusDurationLabel(group.targetStudySeconds)])
                    : 'session_start.free_focus'.tr(),
                variant: SegaBadgeVariant.tertiary,
                size: SegaBadgeSize.defaultSize,
              ),
              SegaBadge(
                label:
                    'groups.count'.tr(args: [group.members.length.toString()]),
                variant: SegaBadgeVariant.alternative,
                size: SegaBadgeSize.defaultSize,
              ),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: group.inviteCode));
                  AppToast.show(context, 'groups.copied'.tr(),
                      type: AppToastType.success);
                },
                child: SegaBadge(
                  label:
                      'groups.invite'.tr(args: [group.inviteCode.toString()]),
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
                'groups.guestbook'.tr(),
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
                    hint: 'groups.post_hint'.tr(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SegaButton(
                label: 'groups.post'.tr(),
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
                    'groups.first'.tr(),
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
                final author = gb['uid'] as String? ?? '';
                final nickname = author == 'system'
                    ? 'groups.system'.tr()
                    : sampleLabel(author, gb['nickname'] as String? ?? '');
                final reportCount = gb['reportCount'] ?? 0;
                final isBlind = reportCount >= 3;
                final messageText = isBlind
                    ? 'groups.hidden'.tr()
                    : sampleLabel(author, gb['message'] as String? ?? '');

                return SegaCard(
                  backgroundColor: _c.neutralPrimaryMedium,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '$nickname: ',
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
                          tooltip: 'groups.report_hint'.tr(),
                          onPressed: () async {
                            SegaConfirmDialog.show(
                              context: context,
                              title: 'groups.report_title'.tr(),
                              content: 'groups.report_body'.tr(),
                              confirmText: 'groups.report'.tr(),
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
                                  AppToast.show(
                                      this.context, 'groups.reported'.tr(),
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
              child: Text('groups.no_members'.tr(),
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
                    semanticLabel: 'profile.avatar'.tr(args: [
                      sampleLabel(mate.uid, mate.nickname).toString()
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sampleLabel(mate.uid, mate.nickname),
                            style: TextStyle(
                                color: _c.heading,
                                fontSize: 13,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(
                          sampleLabel(mate.uid, mate.focusSubject).isNotEmpty
                              ? sampleLabel(mate.uid, mate.focusSubject)
                              : 'groups.idle'.tr(),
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
                      Text('groups.focused'.tr(args: [points.toString()]),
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
            ? 'groups.slasher_game'.tr()
            : (_selectedGameTabIndex == 1
                ? 'groups.stroop_game'.tr()
                : 'groups.breathe_game'.tr());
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
                        'groups.best'.tr(),
                        style: TextStyle(
                            color: _c.body,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    SegaButton(
                      label: 'groups.games'.tr(),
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
                      _buildGameTabButton(
                          0, 'groups.slash'.tr(), _c.tertiaryBrandStrong),
                      _buildGameTabButton(
                          1, 'groups.stroop'.tr(), _c.secondaryBrand),
                      _buildGameTabButton(
                          2, 'groups.breathe'.tr(), _c.tertiaryBrand),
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
                        'groups.no_score'.tr(args: [gameTitle.toString()]),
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
                    final nickname = mate == null
                        ? 'groups.former'.tr()
                        : sampleLabel(mate.uid, mate.nickname);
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
                            semanticLabel: 'profile.avatar'
                                .tr(args: [nickname.toString()]),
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
                            'groups.points'.tr(args: [score.toString()]),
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
        timeLabel = 'groups.remaining'.tr(args: [
          m.toString().padLeft(2, '0').toString(),
          s.toString().padLeft(2, '0').toString()
        ]);
        progress = (totalSeconds - remainingSeconds) / totalSeconds;
      } else {
        isOverTime = true;
        final overSeconds = elapsed.inSeconds - totalSeconds;
        final m = overSeconds ~/ 60;
        final s = overSeconds % 60;
        timeLabel = 'groups.over'.tr(args: [
          m.toString().padLeft(2, '0').toString(),
          s.toString().padLeft(2, '0').toString()
        ]);

        final achievedPercentage = (elapsed.inSeconds / totalSeconds) * 100;
        percentageLabel = 'groups.achieved'
            .tr(args: [achievedPercentage.toStringAsFixed(0).toString()]);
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
                    semanticLabel: 'profile.avatar'.tr(args: [
                      sampleLabel(mate.uid, mate.nickname).toString()
                    ]),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                sampleLabel(mate.uid, mate.nickname),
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
                    ? '${focusDurationLabel(groupFocusedSeconds)} / ${focusDurationLabel(widget.groupTargetSeconds)}'
                    : focusDurationLabel(groupFocusedSeconds),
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
                    ? 'groups.other'.tr()
                    : switch (mate.timerState) {
                        'focusing' =>
                          sampleLabel(mate.uid, mate.focusSubject).isNotEmpty
                              ? sampleLabel(mate.uid, mate.focusSubject)
                              : 'groups.focused_state'.tr(),
                        'breaking' => 'groups.break'.tr(),
                        'paused' => 'session_start.paused'.tr(),
                        _ => 'groups.waiting_state'.tr(),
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
