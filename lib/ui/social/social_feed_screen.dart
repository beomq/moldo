import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/main.dart';
import 'package:moldo/core/utils/content_filter.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/ui/widget/section_label.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/social/widget/group_form/weekday_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_goal_selector.dart';
import 'package:moldo/ui/social/widget/group_form/meet_time_selector.dart';
import 'package:moldo/ui/social/widget/mate_profile_dialog.dart';
import 'package:moldo/ui/social/widget/group_create_dialog.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';

class SocialFeedScreen extends StatefulWidget {
  final VoidCallback? onFocusTimerTabRequested;
  final VoidCallback? onGameTabRequested;

  const SocialFeedScreen(
      {super.key, this.onFocusTimerTabRequested, this.onGameTabRequested});

  @override
  State<SocialFeedScreen> createState() => _SocialFeedScreenState();
}

class _SocialFeedScreenState extends State<SocialFeedScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late SocialService _socialService;
  String _selectedCategory = '전체';
  String _myUid = 'local_test_user';

  final List<String> _categories = ['전체', '공부', '개발', '독서', '디자인', '기타'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    if (isFirebaseInitialized && FirebaseAuth.instance.currentUser != null) {
      _socialService = FirebaseSocialService();
      _myUid = FirebaseAuth.instance.currentUser!.uid;
      debugPrint('[Moldo Social] Firebase Service Active (User UID: $_myUid)');
    } else {
      _socialService = globalMockService;
      debugPrint('[Moldo Social] Mock Service Active (No Firebase User)');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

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
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16162A),
        elevation: 0,
        title: const Text(
          '몰두 모임 스퀘어',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.cyanAccent,
          indicatorWeight: 3,
          labelColor: Colors.cyanAccent,
          unselectedLabelColor: Colors.grey.shade400,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          unselectedLabelStyle:
              const TextStyle(fontWeight: FontWeight.normal, fontSize: 13),
          tabs: const [
            Tab(text: '모임 둘러보기'),
            Tab(text: '내 모임방'),
          ],
        ),
      ),
      body: Column(
        children: [
          // 카테고리 필터
          Container(
            height: 52,
            color: const Color(0xFF16162A).withValues(alpha: 0.5),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedCategory = cat;
                      });
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: isSelected
                            ? const LinearGradient(
                                colors: [Color(0xFF8E75FF), Color(0xFFFF5A36)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                        color: isSelected ? null : const Color(0xFF22223B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? Colors.transparent
                              : Colors.white.withValues(alpha: 0.06),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          color:
                              isSelected ? Colors.white : Colors.grey.shade300,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                      ),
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
        backgroundColor: const Color(0xFF8E75FF),
        child: const Icon(Icons.group_add_rounded, color: Colors.white),
      ),
    );
  }

  /// 1. 모임 둘러보기 (Explore) 탭
  Widget _buildExploreTab() {
    return StreamBuilder<List<MoldoGroup>>(
      stream: _socialService.getGroupsStream(category: _selectedCategory),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.cyanAccent));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyWidget('탐색할 모임이 없습니다.');
        }

        final groups = snapshot.data!;

        return ListView.builder(
          padding: const EdgeInsets.all(16),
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
        );
      },
    );
  }

  /// 2. 내 모임 탭
  Widget _buildMyGroupsTab() {
    return StreamBuilder<List<MoldoGroup>>(
      stream: _socialService.getGroupsStream(category: _selectedCategory),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.cyanAccent));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _buildEmptyWidget('참여 중인 모임이 없습니다.');
        }

        final allGroups = snapshot.data!;
        final myGroups =
            allGroups.where((g) => g.members.contains(_myUid)).toList();

        if (myGroups.isEmpty) {
          return _buildEmptyWidget('가입한 모임방이 없습니다.\n상단 탭에서 모임을 찾아 가입해 보세요!');
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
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
        );
      },
    );
  }

  Widget _buildEmptyWidget(String msg) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.group_off_rounded, size: 40, color: Colors.grey.shade600),
          const SizedBox(height: 12),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Colors.grey.shade500, fontSize: 13, height: 1.4),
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
          onFocusTimerTabRequested: widget.onFocusTimerTabRequested,
          onGameTabRequested: widget.onGameTabRequested,
        ),
      ),
    );
  }

  // 모임방 가입 로직 (하이브리드 가입 룰 적용 및 최소 레벨 진입 장벽 적용)
  void _handleGroupJoin(MoldoGroup group) async {
    // 0) 강퇴 여부 체크
    if (group.kickedMembers.contains(_myUid)) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) {
            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Colors.redAccent, width: 1.5),
              ),
              title: const Row(
                children: [
                  Icon(Icons.block_rounded, color: Colors.redAccent),
                  SizedBox(width: 8),
                  Text('가입 제한 안내',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                ],
              ),
              content: const Text(
                '이 모임방에서 강퇴당하여 다시 가입할 수 없습니다. 🚫',
                style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.4),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인', style: TextStyle(color: Colors.grey)),
                ),
              ],
            );
          },
        );
      }
      return;
    }

    // 0.5) 최소 레벨 제한 체크
    final box = await Hive.openBox('settings_$_myUid');
    final myLevel = box.get('garden_level', defaultValue: 1) as int;

    if (myLevel < group.minLevel) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) {
            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Colors.amber, width: 1.5),
              ),
              title: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.amber),
                  SizedBox(width: 8),
                  Text('가입 제한 안내',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                ],
              ),
              content: Text(
                '이 방은 몰두 레벨 Lv.${group.minLevel} 이상만 가입할 수 있습니다.\n현재 레벨: Lv.$myLevel\n\n정원에서 미션을 완료하고 레벨을 더 올린 뒤 도전하세요! 🌱',
                style: const TextStyle(
                    color: Colors.grey, fontSize: 12, height: 1.4),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인',
                      style: TextStyle(color: Colors.cyanAccent)),
                ),
              ],
            );
          },
        );
      }
      return;
    }

    if (!group.isApprovalRequired) {
      // 1) 공개방 -> 즉시 가입
      _socialService.joinGroupDirectly(group.groupId, _myUid);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${group.groupName}에 성공적으로 가입되었습니다! 🎉',
            style: const TextStyle(
                color: Colors.black, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.cyanAccent,
        ),
      );
      setState(() {});
    } else {
      // 2) 승인 필요방 -> 초대코드 다이얼로그 노출
      final inviteController = TextEditingController();
      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            backgroundColor: const Color(0xFF16162A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
            title: const Text(
              '비공개 방 가입 신청',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '초대 코드를 입력하시면 즉시 가입되며,\n코드 없이 신청 시 방장의 승인이 필요합니다.',
                  style:
                      TextStyle(color: Colors.grey, fontSize: 11, height: 1.3),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: inviteController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '초대 코드 입력 (예: DEV123)',
                    hintStyle:
                        TextStyle(color: Colors.grey.shade600, fontSize: 12),
                    filled: true,
                    fillColor: const Color(0xFF0F0F1A),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  Navigator.pop(context);
                  await _socialService.requestJoinGroup(group.groupId, _myUid);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('가입 신청을 보냈습니다. 방장의 승인을 기다려주세요.')),
                    );
                    setState(() {});
                  }
                },
                child:
                    const Text('승인 신청하기', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyanAccent,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  final code = inviteController.text.trim();
                  if (code.isEmpty) return;

                  final success =
                      await _socialService.joinGroupByInviteCode(code, _myUid);
                  if (mounted) {
                    Navigator.pop(context);
                    if (success) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${group.groupName}에 초대코드로 즉시 가입 완료! 🎉',
                            style: const TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold),
                          ),
                          backgroundColor: Colors.cyanAccent,
                        ),
                      );
                      setState(() {});
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('올바르지 않은 초대코드입니다. 다시 확인해 주세요.'),
                            backgroundColor: Colors.redAccent),
                      );
                    }
                  }
                },
                child: const Text('코드 가입',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isJoined
              ? Colors.cyanAccent.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.06),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: isJoined ? onEnterTap : null,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 타이틀 바: 모임명, 카테고리 칩
              Row(
                children: [
                  Expanded(
                    child: Text(
                      group.groupName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF22223B),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      group.category,
                      style: const TextStyle(color: Colors.grey, fontSize: 10),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 한 줄 설명
              Text(
                group.description,
                style: TextStyle(
                    color: Colors.grey.shade400, fontSize: 12, height: 1.3),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),

              // 하단 행: 시간 정보, 멤버 수, 행동 버튼
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.timer_outlined,
                          color: Colors.cyanAccent, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        group.targetStudyMinutes > 0 ? '하루 목표 ${group.targetStudyMinutes}분' : '자유 집중',
                        style: const TextStyle(
                            color: Colors.cyanAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 12),
                      const Icon(Icons.people_alt_rounded,
                          color: Colors.grey, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '${group.members.length}명 참여 중',
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 11),
                      ),
                      if (group.isApprovalRequired) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.purpleAccent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.lock_outline_rounded,
                                  color: Colors.purpleAccent, size: 9),
                              SizedBox(width: 2),
                              Text(
                                '승인제',
                                style: TextStyle(
                                    color: Colors.purpleAccent,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (group.minLevel > 1) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.3),
                                width: 0.8),
                          ),
                          child: Text(
                            'Lv.${group.minLevel} 이상',
                            style: const TextStyle(
                                color: Colors.amber,
                                fontSize: 9,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ],
                  ),
                  _buildActionButton(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton() {
    if (isJoined) {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2C1E2B),
          foregroundColor: Colors.cyanAccent,
          side: const BorderSide(color: Colors.cyanAccent, width: 1),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          elevation: 0,
        ),
        onPressed: onEnterTap,
        child: const Text('입장하기',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
      );
    } else if (isWaiting) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white10),
        ),
        child: const Text(
          '승인 대기 중',
          style: TextStyle(
              color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
        ),
      );
    } else {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF8E75FF),
          foregroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          elevation: 0,
        ),
        onPressed: onJoinTap,
        child: const Text('모임 가입',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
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
  final VoidCallback? onFocusTimerTabRequested;
  final VoidCallback? onGameTabRequested;

  const GroupDetailBoardScreen({
    super.key,
    required this.groupId,
    required this.socialService,
    required this.myUid,
    this.onFocusTimerTabRequested,
    this.onGameTabRequested,
  });

  @override
  State<GroupDetailBoardScreen> createState() => _GroupDetailBoardScreenState();
}

class _GroupDetailBoardScreenState extends State<GroupDetailBoardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _detailTabController;
  final _guestbookController = TextEditingController();
  int _selectedGameTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _detailTabController = TabController(length: 5, vsync: this);
    _checkMeetTimeAndPromptReminders();
  }

  @override
  void dispose() {
    _detailTabController.dispose();
    _guestbookController.dispose();
    super.dispose();
  }

  void _checkMeetTimeAndPromptReminders() async {
    try {
      final groupStream =
          widget.socialService.getGroupDetailStream(widget.groupId);
      final group = await groupStream.first;
      if (group.meetTime == 'none' || !isMeetDayToday(group.meetDays, DateTime.now())) return;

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
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  margin: const EdgeInsets.all(16),
                  backgroundColor: const Color(0xFF8E75FF),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  duration: const Duration(seconds: 5),
                  content: Row(
                    children: [
                      const Icon(Icons.alarm_on_rounded, color: Colors.white),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('⏰ 모임 약속 리마인더 알림',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: Colors.white)),
                            Text(
                                '약속 시각 [${group.meetTime}] 임박! 지각 벌금 💎${group.penaltyGems}이 부과될 수 있으니 얼른 출석하세요!',
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
          });
        }
      }
    } catch (_) {}
  }

  void _showGroupSettingsDialog(MoldoGroup group) {
    final nameController = TextEditingController(text: group.groupName);
    final descController = TextEditingController(text: group.description);
    String selectedMeetTime = group.meetTime;
    int selectedPenalty = group.penaltyGems;
    List<int> selectedMeetDays = List<int>.from(group.meetDays);
    int selectedGoal = group.targetStudyMinutes;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.08), width: 1.5),
              ),
              title: const Row(
                children: [
                  Icon(Icons.settings_rounded, color: Colors.cyanAccent),
                  SizedBox(width: 8),
                  Text('모임 규칙 및 설정 수정',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                ],
              ),
              content: SizedBox(
                width: MediaQuery.of(context).size.width * 0.85,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. 방 이름
                      const Text('모임 이름',
                          style: TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: nameController,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: '모임 이름',
                          filled: true,
                          fillColor: const Color(0xFF0F0F1A),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // 2. 방 설명
                      const Text('모임 소개글',
                          style: TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: descController,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: '모임 소개글',
                          filled: true,
                          fillColor: const Color(0xFF0F0F1A),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none),
                        ),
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
                      const SectionLabel('일일 집중 목표 (생성 시 확정)'),
                      const SizedBox(height: 6),
                      FocusGoalSelector(
                        minutes: selectedGoal,
                        onChanged: (_) {},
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
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('취소', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    Navigator.pop(context); // 닫기
                    await widget.socialService.updateGroupSettings(
                      group.groupId,
                      name: nameController.text.trim(),
                      description: descController.text.trim(),
                      meetTime: selectedMeetTime,
                      penaltyGems: selectedPenalty,
                      meetDays: selectedMeetDays,
                    );
                    if (mounted) {
                      AppToast.show(context, '모임 설정 및 규칙이 변경되었습니다.', type: AppToastType.success);
                    }
                  },
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8E75FF), Colors.cyanAccent],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 8),
                      constraints:
                          const BoxConstraints(minWidth: 80, minHeight: 32),
                      child: const Text('변경 적용',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12)),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDeleteConfirmDialog(MoldoGroup group) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF16162A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.redAccent, width: 1.2),
          ),
          title: const Row(
            children: [
              Icon(Icons.delete_forever_rounded, color: Colors.redAccent),
              SizedBox(width: 8),
              Text('모임 해체',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            '정말로 [${group.groupName}] 모임을 해체하시겠습니까?\n해체 시 모임 정보와 방명록 등 모든 데이터가 완전히 삭제됩니다.',
            style:
                const TextStyle(color: Colors.grey, fontSize: 12, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style:
                  ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () async {
                Navigator.pop(context); // 다이얼로그 닫기
                Navigator.pop(context); // 상세 대시보드 먼저 닫기 (초기 화면으로 복구)

                widget.socialService.deleteGroup(group.groupId).then((_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('${group.groupName} 모임이 해체되었습니다.')),
                    );
                  }
                }).catchError((e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('모임 해체 실패: $e'),
                          backgroundColor: Colors.redAccent),
                    );
                  }
                });
              },
              child: const Text('해체하기',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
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

          return StreamBuilder<List<MateStatus>>(
            stream:
                widget.socialService.getGroupMembersStatusStream(group.members),
            builder: (context, snapshot) {
              final List<MateStatus> mates = snapshot.data ?? [];
              final otherMates =
                  mates.where((m) => m.uid != widget.myUid).toList();

              return StatefulBuilder(
                builder: (context, setStateDialog) {
                  return AlertDialog(
                    backgroundColor: const Color(0xFF16162A),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side:
                          const BorderSide(color: Colors.redAccent, width: 1.2),
                    ),
                    title: const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            color: Colors.redAccent),
                        SizedBox(width: 8),
                        Text('방장 권한 위임 후 나가기',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          '방장은 모임을 그냥 나갈 수 없습니다.\n새로운 방장으로 위임할 메이트를 아래에서 선택해 주세요.',
                          style: TextStyle(
                              color: Colors.grey, fontSize: 12, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        if (snapshot.connectionState == ConnectionState.waiting)
                          const Center(
                              child: CircularProgressIndicator(
                                  color: Colors.cyanAccent))
                        else if (otherMates.isEmpty)
                          const Text('위임할 수 있는 다른 멤버 정보 로딩 중...',
                              style: TextStyle(
                                  color: Colors.white30, fontSize: 11))
                        else
                          DropdownButtonFormField<String>(
                            value: selectedMemberUid,
                            dropdownColor: const Color(0xFF16162A),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: const Color(0xFF0F0F1A),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            hint: const Text('위임할 메이트 선택',
                                style: TextStyle(
                                    color: Colors.grey, fontSize: 12)),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12),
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
                        child: const Text('취소',
                            style: TextStyle(color: Colors.grey)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: selectedMemberUid == null
                              ? Colors.grey.shade800
                              : Colors.redAccent,
                        ),
                        onPressed: selectedMemberUid == null
                            ? null
                            : () async {
                                Navigator.pop(context); // 다이얼로그 닫기
                                Navigator.pop(context); // 상세 대시보드 먼저 닫기

                                try {
                                  // 1. 방장 위임
                                  await widget.socialService.delegateCreator(
                                      group.groupId,
                                      widget.myUid,
                                      selectedMemberUid!);
                                  // 2. 방 나가기
                                  await widget.socialService
                                      .leaveGroup(group.groupId, widget.myUid);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(
                                              '방장 권한을 위임하고 ${group.groupName}에서 퇴장했습니다.')),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text('퇴장 중 오류가 발생했습니다: $e'),
                                          backgroundColor: Colors.redAccent),
                                    );
                                  }
                                }
                              },
                        child: const Text('위임 후 나가기',
                            style: TextStyle(
                                color: Colors.white,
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

          return AlertDialog(
            backgroundColor: const Color(0xFF16162A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.redAccent, width: 1.2),
            ),
            title: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Colors.redAccent),
                const SizedBox(width: 8),
                Text(isCreator ? '모임 해체 및 나가기' : '모임방 나가기',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold)),
              ],
            ),
            content: Text(
              exitMsg,
              style: const TextStyle(
                  color: Colors.grey, fontSize: 12, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('취소', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style:
                    ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                onPressed: () async {
                  Navigator.pop(context); // 다이얼로그 닫기
                  Navigator.pop(context); // 상세 대시보드 먼저 닫기

                  // 백그라운드 처리
                  Future<void> actionFuture = isCreator
                      ? widget.socialService.deleteGroup(group.groupId)
                      : widget.socialService
                          .leaveGroup(group.groupId, widget.myUid);

                  actionFuture.then((_) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(isCreator
                                ? '${group.groupName} 모임이 해체 및 종료되었습니다.'
                                : '${group.groupName}에서 정상 탈퇴 처리되었습니다.')),
                      );
                    }
                  }).catchError((e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text('처리 중 오류가 발생했습니다: $e'),
                            backgroundColor: Colors.redAccent),
                      );
                    }
                  });
                },
                child: Text(actionBtnText,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
            ],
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
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF16162A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.redAccent, width: 1.5),
            ),
            title: const Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                SizedBox(width: 8),
                Text('게시 차단 알림 🚫',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold)),
              ],
            ),
            content: const Text(
              '개인정보(전화번호, 카톡 ID, 이메일) 또는 상업적 홍보 및 음란성 내용이 감지되어 등록할 수 없습니다.',
              style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.4),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child:
                    const Text('확인', style: TextStyle(color: Colors.redAccent)),
              ),
            ],
          ),
        );
      }
      return;
    }

    // 2. 비속어 마스킹 필터링
    final cleanedText = ContentFilter.cleanText(text);

    final myNickname =
        FirebaseAuth.instance.currentUser?.displayName ?? '테스트 유저';
    await widget.socialService.postGuestbookMessage(
      group.groupId,
      widget.myUid,
      myNickname,
      cleanedText,
    );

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
            return StreamBuilder<MoldoGroup>(
              stream: widget.socialService.getGroupDetailStream(widget.groupId),
              builder: (context, snapshot) {
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());
                final currentGroup = snapshot.data!;
                final waitingList = currentGroup.waitingMembers;
                final membersList = currentGroup.members;

                return AlertDialog(
                  backgroundColor: const Color(0xFF16162A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side:
                        BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  title: Row(
                    children: [
                      const Icon(Icons.people_outline,
                          color: Colors.cyanAccent),
                      const SizedBox(width: 8),
                      const Text(
                        '모임 멤버 관리 👑',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  content: SizedBox(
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
                                onTap: () => setModalState(() => activeTab = 0),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: activeTab == 0
                                            ? Colors.cyanAccent
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    '가입 신청 (${waitingList.length})',
                                    style: TextStyle(
                                      color: activeTab == 0
                                          ? Colors.cyanAccent
                                          : Colors.grey,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => activeTab = 1),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: activeTab == 1
                                            ? Colors.cyanAccent
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    '참여 멤버 (${membersList.length})',
                                    style: TextStyle(
                                      color: activeTab == 1
                                          ? Colors.cyanAccent
                                          : Colors.grey,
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
                                  ? const Center(
                                      child: Text(
                                        '승인 대기 중인 유저가 없습니다.',
                                        style: TextStyle(
                                            color: Colors.white30,
                                            fontSize: 11),
                                      ),
                                    )
                                  : ListView.builder(
                                      itemCount: waitingList.length,
                                      itemBuilder: (context, index) {
                                        final waitUid = waitingList[index];
                                        final waitNickname =
                                            waitUid.startsWith('mock_user_')
                                                ? '신청 메이트 $index'
                                                : '신규 몰두러 (신청자)';
                                        return Container(
                                          margin: const EdgeInsets.symmetric(
                                              vertical: 4),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: Colors.white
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
                                                  waitNickname,
                                                  style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11.5),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Row(
                                                children: [
                                                  TextButton(
                                                    onPressed: () async {
                                                      await widget.socialService
                                                          .rejectMember(
                                                              currentGroup
                                                                  .groupId,
                                                              waitUid);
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
                                                          Colors.green,
                                                      padding: const EdgeInsets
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
                                                      await widget.socialService
                                                          .approveMember(
                                                              currentGroup
                                                                  .groupId,
                                                              waitUid);
                                                      setModalState(() {});
                                                    },
                                                    child: const Text('승인',
                                                        style: TextStyle(
                                                            color: Colors.white,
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

                                    String memberNickname =
                                        memberUid.startsWith('mock_user_')
                                            ? '메이트 $index'
                                            : (isMe ? '나' : '팀원 메이트');
                                    if (isCreator) {
                                      memberNickname += ' 👑(방장)';
                                    }

                                    return Container(
                                      margin: const EdgeInsets.symmetric(
                                          vertical: 4),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.02),
                                        borderRadius: BorderRadius.circular(10),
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
                                                    ? Colors.cyanAccent
                                                    : Colors.white,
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
                                              icon: const Icon(
                                                  Icons
                                                      .remove_circle_outline_rounded,
                                                  color: Colors.redAccent,
                                                  size: 18),
                                              padding: EdgeInsets.zero,
                                              constraints:
                                                  const BoxConstraints(),
                                              tooltip: '강퇴하기',
                                              onPressed: () async {
                                                showDialog(
                                                  context: context,
                                                  builder: (ctx) => AlertDialog(
                                                    backgroundColor:
                                                        const Color(0xFF16162A),
                                                    title: const Text(
                                                        '멤버 강퇴 경고 ⚠️',
                                                        style: TextStyle(
                                                            color: Colors
                                                                .redAccent,
                                                            fontSize: 14,
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold)),
                                                    content: const Text(
                                                        '이 멤버를 정말 강퇴하시겠습니까?\n강퇴된 유저는 이 모임방에 다시 가입할 수 없습니다.'),
                                                    actions: [
                                                      TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                  ctx),
                                                          child: const Text(
                                                              '취소',
                                                              style: TextStyle(
                                                                  color: Colors
                                                                      .grey))),
                                                      ElevatedButton(
                                                        style: ElevatedButton
                                                            .styleFrom(
                                                                backgroundColor:
                                                                    Colors
                                                                        .redAccent),
                                                        onPressed: () async {
                                                          Navigator.pop(ctx);
                                                          await widget
                                                              .socialService
                                                              .kickMember(
                                                                  currentGroup
                                                                      .groupId,
                                                                  memberUid);
                                                          setModalState(() {});
                                                        },
                                                        child: const Text('강퇴',
                                                            style: TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold)),
                                                      ),
                                                    ],
                                                  ),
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
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('닫기',
                          style: TextStyle(color: Colors.grey)),
                    ),
                  ],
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
    return StreamBuilder<MoldoGroup>(
      stream: widget.socialService.getGroupDetailStream(widget.groupId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFF0F0F1A),
            body: Center(
                child: CircularProgressIndicator(color: Colors.cyanAccent)),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            backgroundColor: Color(0xFF0F0F1A),
            body: Center(
                child: Text('모임 정보를 찾을 수 없습니다.',
                    style: TextStyle(color: Colors.white))),
          );
        }

        final group = snapshot.data!;
        final isCreator = group.creatorUid == widget.myUid;

        return Scaffold(
          backgroundColor: const Color(0xFF0F0F1A),
          appBar: AppBar(
            backgroundColor: const Color(0xFF16162A),
            elevation: 0,
            title: Text(group.groupName,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
            actions: [
              if (isCreator)
                TextButton(
                  onPressed: () => _showWaitingMembersDialog(group),
                  child: Text(
                    group.waitingMembers.isEmpty
                        ? '승인'
                        : '승인 ${group.waitingMembers.length}',
                    style: const TextStyle(
                      color: Color(0xFF8E75FF),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              PopupMenuButton<String>(
                color: const Color(0xFF22223B),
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
                    const PopupMenuItem(
                      value: 'settings',
                      child:
                          Text('모임 설정', style: TextStyle(color: Colors.white)),
                    ),
                  if (isCreator)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('모임 해체',
                          style: TextStyle(color: Colors.redAccent)),
                    ),
                  const PopupMenuItem(
                    value: 'leave',
                    child:
                        Text('모임 나가기', style: TextStyle(color: Colors.white70)),
                  ),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    '메뉴',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: NestedScrollView(
            physics: const BouncingScrollPhysics(),
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              return [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      // 1. 모임 기본 대시보드 요약부
                      _buildGroupHeaderSummary(group),

                      // 1.2 출석 현황 및 출석체크 (접기에서 완전히 나와 항상 즉시 노출)
                      if (isMeetDayToday(group.meetDays, DateTime.now()))
                        _buildAttendancePanel(group),
                    ],
                  ),
                ),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _StickyTabBarDelegate(
                    TabBar(
                      controller: _detailTabController,
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicatorColor: const Color(0xFF8E75FF),
                      labelColor: const Color(0xFF8E75FF),
                      unselectedLabelColor: Colors.grey,
                      indicatorWeight: 2.5,
                      labelStyle: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold),
                      unselectedLabelStyle: const TextStyle(fontSize: 12),
                      tabs: const [
                        Tab(text: '실시간'),
                        Tab(text: '몬스터'),
                        Tab(text: '한줄 각오'),
                        Tab(text: '몰두 랭킹'),
                        Tab(text: '게임 랭킹'),
                      ],
                    ),
                  ),
                ),
              ];
            },
            body: TabBarView(
              controller: _detailTabController,
              children: [
                _buildLiveGrid(group),
                _buildBossRaidTab(group, isCreator),
                _buildGuestbookTab(group),
                _buildGroupRanking(group),
                _buildGameRankingTab(group),
              ],
            ),
          ),
          bottomNavigationBar: _buildBottomActionFocusBar(group),
        );
      },
    );
  }

  String _weekdayBadge(List<int> days) {
    const names = ['월', '화', '수', '목', '금', '토', '일'];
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
        ? const Color(0xFF03C75A)
        : isExcused
            ? const Color(0xFFA594FF)
            : isLate
                ? Colors.redAccent
                : const Color(0xFF03C75A);
    final attendanceCount = group.checkedInMembers.length;
    final passCount = group.excusedMembers.length;
    final hasAttendanceHistory =
        group.checkedInMembers.isNotEmpty || group.excusedMembers.isNotEmpty;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.22)),
      ),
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
              const Text(
                '오늘 출석',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(
                '출석 $attendanceCount · 패스 $passCount',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 10.5),
              ),
            ],
          ),
          if (group.meetTime != 'none') ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                group.meetDays.isEmpty
                    ? '약속 ⏰${group.meetTime} (매일) / 패널티 💎${group.penaltyGems}'
                    : '약속 ⏰${group.meetTime} (${_weekdayBadge(group.meetDays)}) / 패널티 💎${group.penaltyGems}',
                style: const TextStyle(
                  color: Colors.white70,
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
              style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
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
                          backgroundColor:
                              const Color(0xFF03C75A).withValues(alpha: 0.14),
                          child: Text(
                            nickname.substring(0, 1),
                            style: const TextStyle(
                              color: Color(0xFF6EF0A3),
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
                          backgroundColor:
                              const Color(0xFF8E75FF).withValues(alpha: 0.16),
                          child: Text(
                            nickname.substring(0, 1),
                            style: const TextStyle(
                              color: Color(0xFFA594FF),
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
                if (group.meetTime != 'none' && !isLate && isMeetDayToday(group.meetDays, DateTime.now())) ...[
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFA594FF),
                          side: BorderSide(
                            color:
                                const Color(0xFFA594FF).withValues(alpha: 0.38),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: const Color(0xFF16162A),
                              title: const Text(
                                '오늘 약속 패스',
                                style: TextStyle(
                                  color: Color(0xFFA594FF),
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              content: const Text(
                                '오늘 출석이 어렵다면 미리 패스를 등록할 수 있어요. 지각 벌금은 면제되고 모임 피드에 공유됩니다.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('취소',
                                      style: TextStyle(color: Colors.grey)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF8E75FF),
                                  ),
                                  onPressed: () async {
                                    Navigator.pop(ctx);
                                    await widget.socialService
                                        .excuseMemberFromGroup(
                                      group.groupId,
                                      widget.myUid,
                                    );
                                    setState(() {});
                                  },
                                  child: const Text(
                                    '등록',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                        child: const Text(
                          '오늘 패스',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            isLate ? Colors.redAccent : const Color(0xFF03C75A),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        if (isLate && group.penaltyGems > 0) {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: const Color(0xFF16162A),
                              title: const Text(
                                '지각 출석 확인',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              content: Text(
                                '약속 시각 ${group.meetTime}을 넘겼습니다. 지각으로 ${group.penaltyGems}젬이 차감됩니다. 계속 출석하시겠습니까?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('취소',
                                      style: TextStyle(color: Colors.grey)),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.redAccent,
                                  ),
                                  onPressed: () async {
                                    Navigator.pop(ctx);
                                    await widget.socialService.checkInGroup(
                                      group.groupId,
                                      widget.myUid,
                                      isLate: true,
                                    );
                                    setState(() {});
                                  },
                                  child: const Text(
                                    '지각 출석',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        } else {
                          await widget.socialService.checkInGroup(
                            group.groupId,
                            widget.myUid,
                            isLate: false,
                          );
                          setState(() {});
                        }
                      },
                      child: Text(
                        isLate ? '지각 출석' : '출석',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildBossRaidTab(MoldoGroup group, bool isCreator) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      child: Column(
        children: [
          _buildBossRaidPanel(group, isCreator),
        ],
      ),
    );
  }

  Widget _buildBossRaidPanel(MoldoGroup group, bool isCreator) {
    final hasBossDefeated = group.bossCurrentHp <= 0;
    final progress = hasBossDefeated
        ? 0.0
        : (group.bossCurrentHp / group.bossMaxHp).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasBossDefeated
              ? Colors.green.withValues(alpha: 0.3)
              : Colors.redAccent.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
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
                      ? Colors.green.withValues(alpha: 0.1)
                      : Colors.red.withValues(alpha: 0.1),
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
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '보상 💎${group.bossRewardGems}',
                            style: const TextStyle(
                                color: Colors.amber,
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
                      style:
                          TextStyle(color: Colors.grey.shade500, fontSize: 10),
                    ),
                  ],
                ),
              ),
              if (hasBossDefeated && isCreator)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF03C75A),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () =>
                      widget.socialService.resetBoss(group.groupId),
                  child: const Text('새 소환',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold)),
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
                backgroundColor: Colors.white.withValues(alpha: 0.06),
                valueColor: AlwaysStoppedAnimation<Color>(
                  Color.lerp(Colors.redAccent, Colors.orangeAccent, progress)!,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('게으름 지수 HP',
                    style: TextStyle(color: Colors.grey, fontSize: 9)),
                Text(
                  '${group.bossCurrentHp} / ${group.bossMaxHp}',
                  style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'MavenPro'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent.withValues(alpha: 0.12),
                foregroundColor: Colors.redAccent,
                side: BorderSide(
                    color: Colors.redAccent.withValues(alpha: 0.3), width: 1.0),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              icon: const Icon(Icons.sports_esports_rounded, size: 16),
              label: const Text(
                '두뇌 게임으로 보스 공격',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const GameZoneScreen()),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupHeaderSummary(MoldoGroup group) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: const Color(0xFF16162A).withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(group.description,
              style: TextStyle(color: Colors.grey.shade400, fontSize: 11.5)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.cyanAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      group.targetStudyMinutes > 0 ? '하루 목표 ${group.targetStudyMinutes}분' : '자유 집중',
                      style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF22223B),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '멤버 ${group.members.length}명',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 10),
                    ),
                  ),
                ],
              ),
              // 초대 코드 복사 영역 (방장 혹은 회원 모두 복사 지원)
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: group.inviteCode));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('초대 코드가 클립보드에 복사되었습니다!')),
                  );
                },
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8E75FF).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                        color: const Color(0xFF8E75FF).withValues(alpha: 0.3),
                        width: 0.8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.copy_rounded,
                          color: Color(0xFFA594FF), size: 10),
                      const SizedBox(width: 4),
                      Text(
                        '초대코드: ${group.inviteCode}',
                        style: const TextStyle(
                            color: Color(0xFFA594FF),
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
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
          const Row(
            children: [
              Icon(Icons.chat_bubble_outline_rounded,
                  color: Colors.cyanAccent, size: 14),
              SizedBox(width: 6),
              Text(
                '오늘의 멤버 각오',
                style: TextStyle(
                    color: Colors.white,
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
                  height: 40,
                  child: TextField(
                    controller: _guestbookController,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: '오늘 나의 몰두 각오 한 줄 남기기...',
                      hintStyle: TextStyle(
                          color: Colors.grey.shade600, fontSize: 11.5),
                      filled: true,
                      fillColor: const Color(0xFF16162A),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 40,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8E75FF),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _postGuestbook(group),
                  child: const Text('등록',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 방명록 리스트
          if (guestbookList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 40),
              alignment: Alignment.center,
              child: const Column(
                children: [
                  Icon(Icons.speaker_notes_off_rounded,
                      color: Colors.white24, size: 36),
                  SizedBox(height: 8),
                  Text(
                    '아직 남겨진 각오가 없습니다.\n오늘 첫 마디를 작성해 보세요!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white30, fontSize: 11, height: 1.4),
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

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16162A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.03),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '${gb['nickname']}: ',
                        style: TextStyle(
                          color: isBlind ? Colors.grey : Colors.cyanAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          messageText,
                          style: TextStyle(
                            color:
                                isBlind ? Colors.white30 : Colors.grey.shade300,
                            fontSize: 12,
                            fontStyle:
                                isBlind ? FontStyle.italic : FontStyle.normal,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isBlind)
                        IconButton(
                          icon: const Icon(Icons.report_gmailerrorred_rounded,
                              color: Colors.white24, size: 14),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: '신고하기',
                          onPressed: () async {
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: const Color(0xFF16162A),
                                title: const Text('방명록 신고',
                                    style: TextStyle(
                                        color: Colors.redAccent,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold)),
                                content: const Text(
                                    '이 한마디 글을 부적절한 유해 컨텐츠로 신고하시겠습니까?\n신고가 3회 이상 누적되면 글이 자동으로 블라인드 처리됩니다.'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('취소',
                                          style:
                                              TextStyle(color: Colors.grey))),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.redAccent),
                                    onPressed: () async {
                                      Navigator.pop(ctx);
                                      await widget.socialService
                                          .reportGuestbookMessage(
                                              group.groupId, gb['time']);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                              content: Text('신고가 접수되었습니다.'),
                                              backgroundColor:
                                                  Colors.deepPurpleAccent),
                                        );
                                      }
                                    },
                                    child: const Text('신고',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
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
    return StreamBuilder<List<MateStatus>>(
      stream: widget.socialService.getGroupMembersStatusStream(group.members),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final mates = snapshot.data!;

        if (mates.isEmpty) {
          return const Center(
              child: Text('참여 중인 멤버 정보가 없습니다.',
                  style: TextStyle(color: Colors.grey)));
        }

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.15,
          ),
          itemCount: mates.length,
          itemBuilder: (context, index) {
            final mate = mates[index];
            return _MeteGridItem(
              mate: mate,
              onProfileTap: () {
                showDialog(
                  context: context,
                  barrierColor: Colors.black.withValues(alpha: 0.75),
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
    return StreamBuilder<List<MateStatus>>(
      stream: widget.socialService.getGroupMembersStatusStream(group.members),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final mates = snapshot.data!;

        // 랭킹 산출 (오늘 획득한 포인트 순)
        final rankedMates = List<MateStatus>.from(mates);
        // 임시로, mate_status에 moldoPoint가 생성되지 않았을 수 있으므로
        // `todayFocusMinutes * (mate.reactionCount % 3 + 3)` 와 같이 집중 밀도 기반으로 Mock 몰두 점수를 연산하여 정렬
        // 실제로는 timer_screen 연동 후 점수 필드가 적재되지만 하위 호환을 위해 폴백 보정 적용
        rankedMates.sort((a, b) {
          final aPt = a.todayFocusMinutes * (a.reactionCount % 3 + 3);
          final bPt = b.todayFocusMinutes * (b.reactionCount % 3 + 3);
          return bPt.compareTo(aPt);
        });

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: rankedMates.length,
          itemBuilder: (context, index) {
            final mate = rankedMates[index];
            final rank = index + 1;
            final isMe = mate.uid == widget.myUid;
            final points = mate.todayFocusMinutes *
                (mate.reactionCount % 3 + 3); // 몰두 점수(Moldo Point)

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF16162A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isMe
                      ? Colors.cyanAccent.withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.04),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    alignment: Alignment.center,
                    child: Text(
                      '$rank',
                      style: TextStyle(
                        color: rank <= 3 ? Colors.cyanAccent : Colors.grey,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: const Color(0xFF32324E),
                    backgroundImage: mate.profileUrl != null
                        ? NetworkImage(mate.profileUrl!)
                        : null,
                    child: mate.profileUrl == null
                        ? Text(mate.nickname.substring(0, 1),
                            style: const TextStyle(
                                color: Colors.white, fontSize: 11))
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mate.nickname,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(
                          mate.focusSubject.isNotEmpty
                              ? mate.focusSubject
                              : '대기 중',
                          style: TextStyle(
                              color: Colors.grey.shade500, fontSize: 11),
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
                          style: const TextStyle(
                              color: Colors.cyanAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 13)),
                      Text('${mate.todayFocusMinutes}분 집중',
                          style: TextStyle(
                              color: Colors.grey.shade500, fontSize: 10)),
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

  Widget _buildBottomActionFocusBar(MoldoGroup group) {
    return SafeArea(
      top: false,
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF16162A),
          border: Border(
              top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08), width: 1.5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('모임 룰 동기화',
                      style: TextStyle(color: Colors.grey, fontSize: 10)),
                  const SizedBox(height: 3),
                  Text(
                    group.targetStudyMinutes > 0 ? '하루 목표 ${group.targetStudyMinutes}분 자동' : '자유 집중',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8E75FF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                onPressed: () {
                  // 5) 이 그룹의 룰(집중 target)을 설정 인자로 실어 타이머 화면으로 돌아가 작동하게 만듦
                  Navigator.pop(context); // 탭 페이지로 뒤로가기
                  _syncGroupTimerRules(group);
                  if (widget.onFocusTimerTabRequested != null) {
                    widget.onFocusTimerTabRequested!();
                  }
                },
                icon: const Icon(Icons.rocket_launch_rounded, size: 15),
                label: const Text(
                  '몰두 시작',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 그룹 룰 동기화 메소드
  void _syncGroupTimerRules(MoldoGroup group) async {
    // Hive bio setting 또는 timer settings box e.g. 'active_group_id'와 'active_group_target_minutes'을 주입
    final box = await Hive.openBox('settings_${widget.myUid}');
    await box.put('active_group_id', group.groupId);
    await box.put('active_group_target_minutes', group.targetStudyMinutes);
    await box.put('active_group_name', group.groupName);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${group.groupName} 룰로 집중 타이머가 동기화되었습니다! 타이머를 시작해 보세요! 🚀',
            style: const TextStyle(
                color: Colors.black, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.cyanAccent,
        ),
      );
    }
  }

  Widget _buildGameRankingTab(MoldoGroup group) {
    return StreamBuilder<List<MateStatus>>(
      stream: widget.socialService.getGroupMembersStatusStream(group.members),
      builder: (context, snapshot) {
        if (!snapshot.hasData)
          return const Center(
              child: CircularProgressIndicator(color: Colors.cyanAccent));
        final mates = snapshot.data!;
        final Map<String, MateStatus> mateMap = {for (var m in mates) m.uid: m};

        final gameId = _selectedGameTabIndex == 0
            ? 'slasher'
            : (_selectedGameTabIndex == 1 ? 'stroop' : 'breathe');
        final gameTitle = _selectedGameTabIndex == 0
            ? '잡념 브레이커'
            : (_selectedGameTabIndex == 1 ? '스트루프 컬러 매처' : '평온 호흡 플로우');
        final gameColor = _selectedGameTabIndex == 0
            ? Colors.cyanAccent
            : (_selectedGameTabIndex == 1
                ? Colors.purpleAccent
                : Colors.tealAccent);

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
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        '종목별 최고 점수 랭킹',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E1E38),
                        foregroundColor: Colors.cyanAccent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                      ),
                      icon: const Icon(Icons.sports_esports_rounded, size: 16),
                      label: const Text('게임 존',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold)),
                      onPressed: () {
                        Navigator.pop(context);
                        if (widget.onGameTabRequested != null) {
                          widget.onGameTabRequested!();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFF16162A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _buildGameTabButton(0, '잡념브레이커', Colors.cyanAccent),
                    _buildGameTabButton(1, '스트루프', Colors.purpleAccent),
                    _buildGameTabButton(2, '호흡플로우', Colors.tealAccent),
                  ],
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
                      const Icon(Icons.emoji_events_outlined,
                          color: Colors.white24, size: 40),
                      const SizedBox(height: 8),
                      Text(
                        '아직 \'$gameTitle\'에 도전한\n메이트가 없습니다.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white30, fontSize: 11.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                sliver: SliverList.builder(
                  itemCount: gameRankings.length,
                  itemBuilder: (context, index) {
                    final entry = gameRankings[index];
                    final uid = entry.key;
                    final score = entry.value;
                    final mate = mateMap[uid];
                    final nickname = mate?.nickname ?? '탈퇴한 메이트';
                    final rank = index + 1;
                    final isMe = uid == widget.myUid;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16162A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isMe
                              ? gameColor.withValues(alpha: 0.2)
                              : Colors.white.withValues(alpha: 0.02),
                        ),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '$rank',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: rank <= 3 ? gameColor : Colors.grey,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: const Color(0xFF32324E),
                            backgroundImage: (mate?.profileUrl != null)
                                ? NetworkImage(mate!.profileUrl!)
                                : null,
                            child: (mate?.profileUrl == null)
                                ? Text(nickname.substring(0, 1),
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 10))
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              nickname,
                              style: const TextStyle(
                                  color: Colors.white,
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
                isSelected ? color.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected
                  ? color.withValues(alpha: 0.4)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? color : Colors.grey,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _StickyTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Material(
      color: const Color(0xFF0F0F1A),
      elevation: overlapsContent ? 4 : 0,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF16162A),
          border: Border(
            top: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
        child: tabBar,
      ),
    );
  }

  @override
  bool shouldRebuild(_StickyTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar;
  }
}

/// ---------------------------------------------------------------------------
/// 바둑판(Grid) 멤버 항목 위젯
/// ---------------------------------------------------------------------------
class _MeteGridItem extends StatefulWidget {
  final MateStatus mate;
  final VoidCallback onProfileTap;

  const _MeteGridItem({required this.mate, required this.onProfileTap});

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

  @override
  Widget build(BuildContext context) {
    final mate = widget.mate;

    // 실시간 타이머 흐름 및 초과 집중 정보 연산
    String timeLabel = '';
    double progress = 0.0;
    bool isOverTime = false;
    String percentageLabel = '';

    if (mate.timerState != 'idle' &&
        mate.currentSessionStartTime != null &&
        mate.targetDurationMinutes > 0) {
      final elapsed = DateTime.now().difference(mate.currentSessionStartTime!);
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

    Color ringColor = Colors.grey;
    BoxDecoration cardDecoration;

    if (mate.timerState == 'focusing') {
      if (isOverTime) {
        ringColor = Colors.amber;
        cardDecoration = BoxDecoration(
          color: const Color(0xFF1F1B3A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.amber, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.amber.withValues(alpha: 0.3),
              blurRadius: 8,
              spreadRadius: 2,
            ),
          ],
        );
      } else {
        ringColor = const Color(0xFF8E75FF);
        cardDecoration = BoxDecoration(
          color: const Color(0xFF16162A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: const Color(0xFF8E75FF).withValues(alpha: 0.3),
              width: 1.5),
        );
      }
    } else if (mate.timerState == 'breaking') {
      ringColor = const Color(0xFF03C75A);
      cardDecoration = BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: const Color(0xFF03C75A).withValues(alpha: 0.2), width: 1.5),
      );
    } else {
      cardDecoration = BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: Colors.white.withValues(alpha: 0.04), width: 1.5),
      );
    }

    return InkWell(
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
                    width: 48,
                    height: 48,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 2,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                    ),
                  ),
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFF32324E),
                  backgroundImage: mate.profileUrl != null
                      ? NetworkImage(mate.profileUrl!)
                      : null,
                  child: mate.profileUrl == null
                      ? Text(mate.nickname.substring(0, 1),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold))
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              mate.nickname,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              mate.timerState == 'focusing'
                  ? (mate.focusSubject.isNotEmpty
                      ? mate.focusSubject
                      : '몰입 중 🔥')
                  : (mate.timerState == 'breaking' ? '휴식 중 ☕' : '대기 중 💤'),
              style: TextStyle(
                color: mate.timerState == 'focusing'
                    ? (isOverTime
                        ? Colors.amberAccent
                        : const Color(0xFFA594FF))
                    : (mate.timerState == 'breaking'
                        ? Colors.greenAccent
                        : Colors.grey),
                fontSize: 9.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (timeLabel.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                timeLabel,
                style: TextStyle(
                  color: isOverTime ? Colors.amberAccent : Colors.white70,
                  fontSize: 10,
                  fontFamily: 'MavenPro',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            if (isOverTime && percentageLabel.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                percentageLabel,
                style: const TextStyle(
                  color: Colors.amber,
                  fontSize: 8.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
