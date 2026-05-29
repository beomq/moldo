import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/main.dart';
import 'package:moldo/ui/widget/section_label.dart';
import 'package:moldo/ui/widget/gradient_button.dart';
import 'package:moldo/ui/widget/app_chip.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/social/widget/group_form/weekday_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_goal_selector.dart';
import 'package:moldo/ui/social/widget/group_form/meet_time_selector.dart';

class GroupCreateDialog extends StatefulWidget {
  final VoidCallback onCreated;

  const GroupCreateDialog({super.key, required this.onCreated});

  @override
  State<GroupCreateDialog> createState() => _GroupCreateDialogState();
}

class _GroupCreateDialogState extends State<GroupCreateDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  
  String _selectedCategory = '공부';
  int _targetStudyMinutes = 50;
  bool _isApprovalRequired = false;
  int _minLevel = 1;

  // 신규 속성 추가
  String _meetTime = 'none';
  int _penaltyGems = 10;
  bool _isSubmitting = false;

  List<int> _meetDays = [];
  final List<String> _categories = ['공부', '개발', '독서', '디자인', '기타'];

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    final myUid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    final groupId = 'group_${DateTime.now().millisecondsSinceEpoch}';
    final inviteCode = MoldoGroup.generateInviteCode();

    final newGroup = MoldoGroup(
      groupId: groupId,
      groupName: _nameController.text.trim(),
      description: _descController.text.trim(),
      category: _selectedCategory,
      isApprovalRequired: _isApprovalRequired,
      inviteCode: inviteCode,
      creatorUid: myUid,
      members: [myUid], // 생성자 본인은 멤버에 바로 추가
      waitingMembers: [],
      targetStudyMinutes: _targetStudyMinutes,
      guestbook: [],
      createdAt: DateTime.now(),
      minLevel: _minLevel,
      bossName: '침대 슬라임 🛌',
      bossMaxHp: 1000,
      bossCurrentHp: 1000,
      bossRewardGems: 100,
      checkedInMembers: [],
      meetTime: _meetTime,
      penaltyGems: _penaltyGems,
      meetDays: _meetDays,
    );

    final service = isFirebaseInitialized && FirebaseAuth.instance.currentUser != null
        ? FirebaseSocialService()
        : globalMockService;

    try {
      await service.createGroup(newGroup).timeout(const Duration(seconds: 5));

      if (mounted) {
        AppToast.show(
          context,
          _isApprovalRequired
              ? '모임방이 개설되었습니다! (초대코드: $inviteCode)'
              : '공개 모임방이 개설되었습니다!',
          type: AppToastType.success,
        );
        Navigator.pop(context);
        widget.onCreated();
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          '모임방 개설에 실패했습니다: $e',
          type: AppToastType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF16162A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08), width: 1.5),
      ),
      title: const Row(
        children: [
          Icon(Icons.group_add_rounded, color: Colors.cyanAccent),
          SizedBox(width: 8),
          Text(
            '새로운 몰두 모임 만들기',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.85,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. 방 이름
                const Text(
                  '모임 이름',
                  style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return '모임 이름을 입력해 주세요.';
                    if (value.length > 20) return '이름은 20자 이내로 설정해 주세요.';
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: '예: 모여서 코딩해요, 아침 6시 미라클',
                    hintStyle: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                    filled: true,
                    fillColor: const Color(0xFF0F0F1A),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),

                // 2. 방 소개
                const Text(
                  '모임 한 줄 소개',
                  style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return '소개글을 입력해 주세요.';
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: '예: 매주 화/목 저녁에 모여 집중하는 방입니다.',
                    hintStyle: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                    filled: true,
                    fillColor: const Color(0xFF0F0F1A),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),

                // 3. 관심 카테고리 선택 (칩 형태)
                const Text(
                  '카테고리',
                  style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _categories
                      .map((cat) => AppChip(
                            label: cat,
                            selected: _selectedCategory == cat,
                            onTap: () => setState(() => _selectedCategory = cat),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 16),

                // 공동 집중 시간 고정 설정 -> 신규 요일/목표 셀렉터 세트로 교체
                const SectionLabel('모임 요일'),
                const SizedBox(height: 8),
                WeekdaySelector(
                  selectedDays: _meetDays,
                  onChanged: (days) => setState(() => _meetDays = days),
                ),
                const SizedBox(height: 16),
                const SectionLabel('일일 집중 목표'),
                const SizedBox(height: 8),
                FocusGoalSelector(
                  minutes: _targetStudyMinutes,
                  onChanged: (m) => setState(() => _targetStudyMinutes = m),
                ),
                const SizedBox(height: 16),

                // 최소 가입 레벨 제한
                const Text(
                  '최소 가입 레벨 제한',
                  style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [1, 2, 3, 4, 5]
                      .map((lv) => AppChip(
                            label: 'Lv.$lv',
                            selected: _minLevel == lv,
                            accentColor: Colors.amber,
                            onTap: () => setState(() => _minLevel = lv),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 16),

                // 5. 공개방 / 비공개방 선택
                const Text(
                  '모임 공개 여부 설정',
                  style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    // 공개 모임방 버튼
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _isApprovalRequired = false;
                          });
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                          decoration: BoxDecoration(
                            color: !_isApprovalRequired ? Colors.cyanAccent.withValues(alpha: 0.12) : const Color(0xFF0F0F1A),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: !_isApprovalRequired ? Colors.cyanAccent : Colors.white.withValues(alpha: 0.05),
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.public_rounded, color: !_isApprovalRequired ? Colors.cyanAccent : Colors.grey, size: 20),
                              const SizedBox(height: 6),
                              Text(
                                '공개 모임방',
                                style: TextStyle(
                                  color: !_isApprovalRequired ? Colors.white : Colors.grey,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                '누구나 즉시 자유 가입',
                                style: TextStyle(color: Colors.grey, fontSize: 9),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // 비공개 모임방 버튼
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _isApprovalRequired = true;
                          });
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                          decoration: BoxDecoration(
                            color: _isApprovalRequired ? Colors.purpleAccent.withValues(alpha: 0.12) : const Color(0xFF0F0F1A),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isApprovalRequired ? Colors.purpleAccent : Colors.white.withValues(alpha: 0.05),
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.lock_rounded, color: _isApprovalRequired ? Colors.purpleAccent : Colors.grey, size: 20),
                              const SizedBox(height: 6),
                              Text(
                                '비공개 모임방',
                                style: TextStyle(
                                  color: _isApprovalRequired ? Colors.white : Colors.grey,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                '방장 승인 또는 초대코드 필요',
                                style: TextStyle(color: Colors.grey, fontSize: 9),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                MeetTimeSelector(
                  meetTime: _meetTime,
                  penaltyGems: _penaltyGems,
                  onMeetTimeChanged: (t) => setState(() => _meetTime = t),
                  onPenaltyChanged: (g) => setState(() => _penaltyGems = g),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('취소', style: TextStyle(color: Colors.grey)),
        ),
        GradientButton(
          label: '방 만들기',
          loading: _isSubmitting,
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
    );
  }
}
