import 'package:flutter/material.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';

import 'package:moldo/ui/widget/section_label.dart';
import 'package:moldo/ui/widget/app_chip.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:moldo/ui/widget/sega_text_field.dart';
import 'package:moldo/ui/social/widget/group_form/weekday_selector.dart';
import 'package:moldo/ui/social/widget/group_form/meet_time_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_goal_time_selector.dart';
import 'package:moldo/ui/social/widget/group_form/focus_schedule_list.dart';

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
  int _targetStudySeconds = 3600;
  bool _isApprovalRequired = false;
  int _minLevel = 1;

  String _meetTime = 'none';
  int _penaltyGems = 10;
  bool _isSubmitting = false;

  List<int> _meetDays = [];
  List<String> _focusSchedules = [];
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

    final myUid = currentUserUid;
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
      members: [myUid],
      waitingMembers: [],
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
      targetStudySeconds: _targetStudySeconds,
      focusSchedules: _focusSchedules,
    );

    final service = SocialServiceFactory.create();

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
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return SegaDialog(
      title: '새로운 몰두 모임 만들기',
      kicker: 'CREATE GROUP',
      actions: [
        SegaButton(
          label: '취소',
          variant: SegaButtonVariant.ghost,
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
        ),
        SegaButton(
          label: '방 만들기',
          variant: SegaButtonVariant.brand,
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
      body: SizedBox(
        width: MediaQuery.of(context).size.width * 0.75,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegaTextField(
                  controller: _nameController,
                  label: '모임 이름',
                  hint: '예: 모여서 코딩해요, 아침 6시 미라클',
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return '모임 이름을 입력해 주세요.';
                    }
                    if (value.length > 20) {
                      return '이름은 20자 이내로 설정해 주세요.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                SegaTextField(
                  controller: _descController,
                  label: '모임 한 줄 소개',
                  hint: '예: 매주 화/목 저녁에 모여 집중하는 방입니다.',
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return '소개글을 입력해 주세요.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  '카테고리',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.bodySubtle,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _categories
                      .map((cat) => AppChip(
                            label: cat,
                            selected: _selectedCategory == cat,
                            accentColor: c.brand,
                            onTap: () =>
                                setState(() => _selectedCategory = cat),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 16),
                const SectionLabel('모임 요일'),
                const SizedBox(height: 8),
                WeekdaySelector(
                  selectedDays: _meetDays,
                  onChanged: (days) => setState(() => _meetDays = days),
                ),
                const SizedBox(height: 16),
                const SectionLabel('일일 집중 목표'),
                const SizedBox(height: 8),
                FocusGoalTimeSelector(
                  totalSeconds: _targetStudySeconds,
                  onChanged: (s) => setState(() => _targetStudySeconds = s),
                ),
                const SizedBox(height: 16),
                const SectionLabel('고정 집중 시간대'),
                const SizedBox(height: 8),
                FocusScheduleList(
                  schedules: _focusSchedules,
                  onChanged: (list) => setState(() => _focusSchedules = list),
                ),
                const SizedBox(height: 16),
                Text(
                  '최소 가입 레벨 제한',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.bodySubtle,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [1, 2, 3, 4, 5]
                      .map((lv) => AppChip(
                            label: 'Lv.$lv',
                            selected: _minLevel == lv,
                            accentColor: c.warning,
                            onTap: () => setState(() => _minLevel = lv),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 16),
                Text(
                  '모임 공개 여부 설정',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.bodySubtle,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _isApprovalRequired = false),
                        child: SegaCard(
                          backgroundColor: !_isApprovalRequired
                              ? c.neutralPrimaryMedium
                              : c.neutralPrimaryMedium,
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 8),
                          child: Column(
                            children: [
                              Icon(Icons.public_rounded,
                                  color: !_isApprovalRequired
                                      ? c.tertiaryBrandStrong
                                      : c.bodySubtle,
                                  size: 20),
                              const SizedBox(height: 6),
                              Text(
                                '공개 모임방',
                                style: SegaTextStyles.caption.copyWith(
                                  color:
                                      !_isApprovalRequired ? c.heading : c.body,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '누구나 즉시 자유 가입',
                                  style: SegaTextStyles.caption.copyWith(
                                    color: c.bodySubtle,
                                    fontSize: 12,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _isApprovalRequired = true),
                        child: SegaCard(
                          backgroundColor: _isApprovalRequired
                              ? c.secondaryBrandSofter
                              : c.neutralPrimaryMedium,
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 8),
                          child: Column(
                            children: [
                              Icon(Icons.lock_rounded,
                                  color: _isApprovalRequired
                                      ? c.secondaryBrand
                                      : c.bodySubtle,
                                  size: 20),
                              const SizedBox(height: 6),
                              Text(
                                '비공개 모임방',
                                style: SegaTextStyles.caption.copyWith(
                                  color:
                                      _isApprovalRequired ? c.heading : c.body,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '방장 승인 또는 초대코드 필요',
                                  style: SegaTextStyles.caption.copyWith(
                                    color: c.bodySubtle,
                                    fontSize: 12,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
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
    );
  }
}
