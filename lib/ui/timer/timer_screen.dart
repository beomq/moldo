import 'dart:ui';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';
import 'package:moldo/ui/timer/widget/meditation_therapy_widget.dart';
import 'package:moldo/ui/widget/sega_badge.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:moldo/ui/widget/sega_text_field.dart';
import 'package:moldo/ui/widget/custom_time_text.dart';
import 'package:moldo/ui/input/study_time_input_screen.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/main.dart';
import 'package:moldo/core/utils/content_filter.dart';
import 'package:moldo/core/utils/duration_formatter.dart';

class TimerScreen extends StatefulWidget {
  final Function() onMyPage;
  final Function() onGarden;
  final Function(Duration, Duration, Duration, String) onStudyStart;
  final Duration totalStudyTime;
  final Duration minBreakTime;
  final Duration maxBreakTime;
  final String presetType;
  final Function(bool)? onStatusChanged;

  const TimerScreen({
    super.key,
    required this.totalStudyTime,
    required this.minBreakTime,
    required this.maxBreakTime,
    required this.onMyPage,
    required this.onGarden,
    required this.onStudyStart,
    required this.presetType,
    this.onStatusChanged,
  });

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  late final TimerViewModel _viewModel;
  int _accumulatedDays = 0;
  Map<String, dynamic>? _roadmap;
  bool _isLoadingRoadmap = true;
  bool _isLastSocialFocusing = false;
  String _currentCategory = '공부';
  String _currentSubject = '';
  String _currentStatusMessage = '';
  String _lastFocusSubject = '열심히 몰두 중';
  String _lastStatusMessage = '화이팅!';
  String? _activeGroupId;
  int? _activeGroupTargetSeconds;
  bool _showDetailedSettings = false;
  String? _activeGroupName;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  void initState() {
    super.initState();
    _viewModel = TimerViewModel();

    _viewModel.initialize(
      targetStudy: const Duration(minutes: 25),
      minBreak: const Duration(minutes: 5),
      maxBreak: const Duration(minutes: 10),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.totalStudyTime != Duration.zero ||
          widget.minBreakTime != Duration.zero ||
          widget.maxBreakTime != Duration.zero) {
        _applyTimerConfig(
          dailyGoal: widget.totalStudyTime == Duration.zero
              ? null
              : widget.totalStudyTime,
          minBreak:
              widget.minBreakTime == Duration.zero ? null : widget.minBreakTime,
          maxBreak:
              widget.maxBreakTime == Duration.zero ? null : widget.maxBreakTime,
          preset: widget.presetType,
        );
      }
    });

    _viewModel.addListener(_onViewModelChange);
    _loadRoadmapData();
    _loadGroupSettings();
    _loadQuickStartMemo();
  }

  Future<void> _loadRoadmapData() async {
    final days = await _viewModel.getAccumulatedFocusDays();
    final roadmap = await _viewModel.getProgressRoadmap();
    if (mounted) {
      setState(() {
        _accumulatedDays = days;
        _roadmap = roadmap;
        _isLoadingRoadmap = false;
      });
    }
  }

  Future<void> _applyTimerConfig({
    Duration? dailyGoal,
    Duration? minBreak,
    Duration? maxBreak,
    String? preset,
  }) async {
    if (dailyGoal != null && dailyGoal > Duration.zero) {
      await _viewModel.setUserTargetGoal(dailyGoal.inSeconds);
    }
    final current =
        _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
    final config = current.copyWith(
      breakMin: minBreak?.inMinutes ?? current.breakMin,
      breakMax: maxBreak?.inMinutes ?? current.breakMax,
      preset: preset ?? current.preset,
    );
    await _viewModel.saveSessionConfig(config);
    await _loadRoadmapData();
  }

  @override
  void didUpdateWidget(covariant TimerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.totalStudyTime != widget.totalStudyTime ||
        oldWidget.minBreakTime != widget.minBreakTime ||
        oldWidget.maxBreakTime != widget.maxBreakTime) {
      _applyTimerConfig(
        dailyGoal: widget.totalStudyTime == Duration.zero
            ? null
            : widget.totalStudyTime,
        minBreak:
            widget.minBreakTime == Duration.zero ? null : widget.minBreakTime,
        maxBreak:
            widget.maxBreakTime == Duration.zero ? null : widget.maxBreakTime,
        preset: widget.presetType,
      );
      _loadRoadmapData();
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onViewModelChange);
    _viewModel.dispose();
    super.dispose();
  }

  void _onViewModelChange() {
    final isRunning = _viewModel.currentStatus == StudyStatus.studying ||
        _viewModel.currentStatus == StudyStatus.breakTime;
    if (widget.onStatusChanged != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onStatusChanged!(isRunning);
        }
      });
    }

    // 소셜 연동: 타이머가 정지 상태(쉬는 중/완료)로 바뀌면 상태를 업데이트
    if (!isRunning && _isLastSocialFocusing) {
      _isLastSocialFocusing = false;
      _uploadSocialState(isFocusing: false);
    }
  }

  Future<void> _uploadSocialState({
    required bool isFocusing,
    String? category,
    String? focusSubject,
    String? statusMessage,
    String timerState = 'idle',
    int targetDurationMinutes = 0,
    DateTime? currentSessionStartTime,
  }) async {
    if (category != null) _currentCategory = category;
    if (focusSubject != null) _currentSubject = focusSubject;
    if (statusMessage != null) _currentStatusMessage = statusMessage;

    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    final nickname = FirebaseAuth.instance.currentUser?.displayName ?? '테스트 유저';
    final profileUrl = FirebaseAuth.instance.currentUser?.photoURL;

    // 오늘 누적 공부 분 구하기
    int todayFocusMinutes = 0;
    try {
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final todayData = datas.values.firstWhere(
        (d) => d.date == todayStr,
        orElse: () => StudyData(
          date: todayStr,
          totalStudyTime: '00:00:00',
          targetedStudyTime: '00:00:00',
          totalBreakTime: '00:00:00',
          studyAndBreakTime: [],
        ),
      );
      final parts = todayData.totalStudyTime.split(':');
      final hours = int.tryParse(parts[0]) ?? 0;
      final minutes = int.tryParse(parts[1]) ?? 0;
      todayFocusMinutes = hours * 60 + minutes;
    } catch (_) {}

    // 최근 7일 잔디 구하기
    List<int> weeklyGardenData = [0, 0, 0, 0, 0, 0, 0];
    try {
      for (int i = 0; i < 7; i++) {
        final dateStr = DateTime.now()
            .subtract(Duration(days: 6 - i))
            .toIso8601String()
            .substring(0, 10);
        final dayData = datas.values.firstWhere(
          (d) => d.date == dateStr,
          orElse: () => StudyData(
            date: dateStr,
            totalStudyTime: '00:00:00',
            targetedStudyTime: '00:00:00',
            totalBreakTime: '00:00:00',
            studyAndBreakTime: [],
          ),
        );
        final parts = dayData.totalStudyTime.split(':');
        final hours = int.tryParse(parts[0]) ?? 0;
        final minutes = int.tryParse(parts[1]) ?? 0;
        final totalMin = hours * 60 + minutes;

        int intensity = (totalMin / 30).floor();
        if (intensity > 4) intensity = 4;
        weeklyGardenData[i] = intensity;
      }
    } catch (_) {}

    final myStatus = MateStatus(
      uid: uid,
      nickname: nickname,
      profileUrl: profileUrl,
      focusSubject: isFocusing ? _currentSubject : '',
      statusMessage: isFocusing ? _currentStatusMessage : '쉬는 중 ☕',
      category: _currentCategory,
      isFocusing: isFocusing,
      startTime: DateTime.now(),
      todayFocusMinutes: todayFocusMinutes,
      weeklyGardenData: weeklyGardenData,
      reactionCount: 0,
      timerState: timerState,
      targetDurationMinutes: targetDurationMinutes,
      currentSessionStartTime: currentSessionStartTime,
    );

    final service = SocialServiceFactory.create();

    await service.updateMyStatus(myStatus);
  }

  Future<void> _loadGroupSettings() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    final box = await Hive.openBox('settings_$uid');

    final activeGroupId = box.get('active_group_id') as String?;
    final activeGroupTargetSeconds =
        box.get('active_group_target_seconds') as int?;
    final activeGroupName = box.get('active_group_name') as String?;

    if (activeGroupId != null && activeGroupTargetSeconds != null) {
      if (mounted) {
        setState(() {
          _activeGroupId = activeGroupId;
          _activeGroupTargetSeconds = activeGroupTargetSeconds;
          _activeGroupName = activeGroupName;
        });
        // 모임은 하루 총 목표만 동기화한다. 한 번 집중하는 인터벌은 개인 레벨 코칭값을 유지한다.
        if (_viewModel.isGroupRuleApplied) {
          await _viewModel.setUserTargetGoal(activeGroupTargetSeconds);
          await _loadRoadmapData();
        }
      }
    }
  }

  Future<void> _loadQuickStartMemo() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    final box = await Hive.openBox('settings_$uid');
    if (!mounted) return;

    setState(() {
      _currentCategory = box.get(
        'last_focus_category',
        defaultValue: _currentCategory,
      ) as String;
      _lastFocusSubject = box.get(
        'last_focus_subject',
        defaultValue: _lastFocusSubject,
      ) as String;
      _lastStatusMessage = box.get(
        'last_status_message',
        defaultValue: _lastStatusMessage,
      ) as String;
    });
  }

  Future<void> _saveQuickStartMemo({
    required String category,
    required String focusSubject,
    required String statusMessage,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    final box = await Hive.openBox('settings_$uid');
    await box.put('last_focus_category', category);
    await box.put('last_focus_subject', focusSubject);
    await box.put('last_status_message', statusMessage);
  }

  void _showMoldoPointPopup({
    required int minutes,
    required int score,
    required int points,
    String? groupId,
    int? damage,
  }) {
    final service = SocialServiceFactory.create();
    final commentController = TextEditingController();

    showDialog(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.9),
      builder: (context) {
        return SegaDialog(
          kicker: '세션 완료',
          title: '몰두 포인트 획득',
          showCloseButton: true,
          body: SizedBox(
            width: MediaQuery.of(context).size.width * 0.8,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _c.brand.withValues(alpha: 0.1),
                    border: Border.all(color: _c.brand, width: 1.5),
                  ),
                  child: Icon(Icons.bolt_rounded,
                      color: _c.brand, size: 36),
                ),
                const SizedBox(height: 16),
                Text(
                  '몰두 세션 완료!',
                  style: SegaTextStyles.pixelH4.copyWith(color: _c.heading),
                ),
                const SizedBox(height: 6),
                Text(
                  '$minutes분 집중 × 집중도 $score점',
                  style: SegaTextStyles.caption.copyWith(color: _c.bodySubtle),
                ),
                const SizedBox(height: 12),
                Text(
                  '+$points P',
                  style: SegaTextStyles.pixelNumber.copyWith(
                    color: _c.brand,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '획득한 몰두 포인트가 모임방 랭킹에 즉시 반영되었습니다.',
                  textAlign: TextAlign.center,
                  style: SegaTextStyles.caption.copyWith(
                    color: _c.bodySubtle,
                    height: 1.3,
                  ),
                ),

                // 모임방 소감 한마디 남기기 입력창 (모임방이 연결된 경우에만 노출)
                if (groupId != null) ...[
                  const SizedBox(height: 14),
                  Divider(color: _c.borderDefault.withValues(alpha: 0.12), height: 1),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '모임방 소감 한 줄 남기기 🌱',
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.body,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SegaTextField(
                    controller: commentController,
                    hint: '예: 알고리즘 5문제 해결! 🚀',
                  ),
                ],

                // 모임 레이드 정보 표시부
                if (groupId != null && damage != null) ...[
                  const SizedBox(height: 16),
                  Divider(color: _c.borderDefault.withValues(alpha: 0.12), height: 1),
                  const SizedBox(height: 14),
                  StreamBuilder<MoldoGroup>(
                    stream: service.getGroupDetailStream(groupId),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const SizedBox(
                          height: 60,
                          child: Center(
                              child: CircularProgressIndicator(
                                  color: Colors.redAccent, strokeWidth: 2)),
                        );
                      }
                      final group = snapshot.data!;
                      final isDefeated = group.bossCurrentHp <= 0;
                      final progress = isDefeated
                          ? 0.0
                          : (group.bossCurrentHp / group.bossMaxHp)
                              .clamp(0.0, 1.0);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text('💥 ', style: TextStyle(fontSize: 16)),
                              Flexible(
                                child: Text(
                                  '게으름 보스 타격! (-$damage HP)',
                                  style: SegaTextStyles.caption.copyWith(
                                    color: _c.danger,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              const Text(' 💥', style: TextStyle(fontSize: 16)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isDefeated ? '🎉 보스 격파 성공!' : group.bossName,
                                  style: SegaTextStyles.caption.copyWith(
                                    color: _c.heading,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!isDefeated)
                                Text(
                                  'HP ${group.bossCurrentHp}/${group.bossMaxHp}',
                                  style: SegaTextStyles.caption.copyWith(
                                    color: _c.bodySubtle,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (!isDefeated) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                backgroundColor: _c.borderDefault.withValues(alpha: 0.08),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color.lerp(_c.danger, _c.orange, progress)!,
                                ),
                              ),
                            ),
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _c.neutralPrimarySoft,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: _c.successMedium),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.stars_rounded,
                                      color: _c.success, size: 14),
                                  const SizedBox(width: 6),
                                  Text(
                                    '협동 보상 💎${group.bossRewardGems} 획득 완료!',
                                    style: SegaTextStyles.caption.copyWith(
                                      color: _c.success,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            SegaButton(
              label: '확인',
              variant: SegaButtonVariant.brand,
              onPressed: () async {
                final comment = commentController.text.trim();
                if (groupId != null && comment.isNotEmpty) {
                  // 1. 개인정보 및 스팸 차단
                  if (ContentFilter.hasRestrictedContent(comment)) {
                    SegaConfirmDialog.show(
                      context: context,
                      title: '게시 차단 알림 🚫',
                      content:
                          '개인정보(전화번호, 카톡 ID, 이메일) 또는 상업적 홍보 및 음란성 내용이 감지되어 등록할 수 없습니다.',
                      confirmText: '확인',
                      isDangerous: true,
                    );
                    return;
                  }

                  // 2. 비속어 필터링
                  final cleanedComment = ContentFilter.cleanText(comment);

                  final uid = FirebaseAuth.instance.currentUser?.uid ??
                      'local_test_user';
                  final myNickname =
                      FirebaseAuth.instance.currentUser?.displayName ??
                          '테스트 유저';
                  await service.postGuestbookMessage(
                      groupId, uid, myNickname, cleanedComment);
                }
                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }

  void _startStudyWithDialog() async {
    await _loadGroupSettings();

    String selectedCategory = _activeGroupId != null ? _currentCategory : '공부';
    final subjectController = TextEditingController(text: _lastFocusSubject);
    final messageController = TextEditingController(text: _lastStatusMessage);

    if (!mounted) return;

    showDialog(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.8),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return SegaDialog(
              kicker: _activeGroupId != null ? '모임 세션' : '개인 세션',
              title: _activeGroupId != null ? '$_activeGroupName' : '몰두 세션 설정',
              showCloseButton: true,
              body: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_activeGroupId != null) ...[
                      SegaCard(
                        backgroundColor: _c.neutralPrimaryMedium,
                        border: Border.all(color: _c.borderBrand, width: 1),
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          '모임 목표 적용 중\n• 오늘 총 목표: ${formatDurationShort(_activeGroupTargetSeconds ?? 0)}\n• 한 번의 집중 인터벌은 개인 레벨 기준입니다.',
                          style: SegaTextStyles.caption.copyWith(
                            color: _c.heading,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      Text(
                        '어떤 분야에 몰두하실 건가요?',
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.body,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ['공부', '개발', '독서', '디자인', '기타'].map((cat) {
                          final isSelected = selectedCategory == cat;
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                selectedCategory = cat;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? _c.brand
                                    : _c.neutralPrimarySoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? _c.brandStrong
                                      : _c.borderDefault,
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: SegaTextStyles.caption.copyWith(
                                  color: isSelected
                                      ? _c.white
                                      : _c.bodySubtle,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Text(
                      '지금 할 일 (주제)',
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.body,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegaTextField(
                      controller: subjectController,
                      hint: '예: 수학 문제집 풀기, 플러터 코딩',
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '한 줄 각오',
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.body,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegaTextField(
                      controller: messageController,
                      hint: '예: 1시간 동안 딴짓 금지!',
                    ),
                  ],
                ),
              ),
              actions: [
                SegaButton(
                  label: '취소',
                  variant: SegaButtonVariant.ghost,
                  onPressed: () => Navigator.pop(context),
                ),
                SegaButton(
                  label: '시작하기',
                  variant: SegaButtonVariant.brand,
                  onPressed: () {
                    final subject = subjectController.text.trim();
                    final message = messageController.text.trim();
                    final focusSubject =
                        subject.isNotEmpty ? subject : '열심히 몰두 중';
                    final statusMessage = message.isNotEmpty ? message : '화이팅!';
                    Navigator.pop(context);

                    _saveQuickStartMemo(
                      category: selectedCategory,
                      focusSubject: focusSubject,
                      statusMessage: statusMessage,
                    );
                    _startStudySession(
                      category: selectedCategory,
                      focusSubject: focusSubject,
                      statusMessage: statusMessage,
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _startStudySession({
    required String category,
    required String focusSubject,
    required String statusMessage,
  }) {
    _isLastSocialFocusing = true;
    _viewModel.startStudy();

    _uploadSocialState(
      isFocusing: true,
      category: category,
      focusSubject: focusSubject,
      statusMessage: statusMessage,
      timerState: 'focusing',
      targetDurationMinutes: _viewModel.targetStudyTime.inMinutes,
      currentSessionStartTime: DateTime.now(),
    );
  }

  Future<void> _quickStartStudy() async {
    await _loadGroupSettings();
    if (!mounted) return;

    final focusSubject = _activeGroupName != null
        ? '$_activeGroupName 몰두'
        : (_lastFocusSubject.trim().isNotEmpty
            ? _lastFocusSubject.trim()
            : '열심히 몰두 중');
    final statusMessage = _lastStatusMessage.trim().isNotEmpty
        ? _lastStatusMessage.trim()
        : '화이팅!';

    _startStudySession(
      category: _currentCategory,
      focusSubject: focusSubject,
      statusMessage: statusMessage,
    );
  }

  Map<String, dynamic> _getPresetLabels() {
    final theme = _viewModel.currentTheme;

    // 테마별 컬러셋 정의 (Sega Design System 토큰 기반)
    List<Color> studyColors = [
      _c.orange,
      _c.warning,
      _c.orange,
    ];
    List<Color> breakColors = [
      _c.secondaryBrand,
      _c.purple,
      _c.secondaryBrand,
    ];
    Color themeColor = _c.orange;
    Color themeBreakColor = _c.secondaryBrand;

    if (theme == 'cyber') {
      studyColors = [
        _c.brand,
        _c.secondaryBrand,
        _c.brand,
      ];
      breakColors = [
        _c.secondaryBrand,
        _c.pink,
        _c.secondaryBrand,
      ];
      themeColor = _c.brand;
      themeBreakColor = _c.secondaryBrand;
    } else if (theme == 'forest') {
      studyColors = [
        _c.success,
        _c.tertiaryBrand,
        _c.success,
      ];
      breakColors = [
        _c.tertiaryBrand,
        _c.success,
        _c.tertiaryBrand,
      ];
      themeColor = _c.success;
      themeBreakColor = _c.tertiaryBrand;
    } else if (theme == 'cosmic') {
      studyColors = [
        _c.secondaryBrand,
        _c.pink,
        _c.secondaryBrand,
      ];
      breakColors = [
        _c.pink,
        _c.orange,
        _c.pink,
      ];
      themeColor = _c.secondaryBrand;
      themeBreakColor = _c.pink;
    }

    switch (widget.presetType) {
      case 'run':
        return {
          'studyTitle': 'timer_ui.title_run_study'.tr(),
          'breakTitle': 'timer_ui.title_run_break'.tr(),
          'icon': Icons.directions_run_rounded,
          'colors': studyColors,
          'breakColors': breakColors,
          'themeColor': themeColor,
          'themeBreakColor': themeBreakColor,
        };
      case 'meditate':
        return {
          'studyTitle': 'timer_ui.title_meditate_study'.tr(),
          'breakTitle': 'timer_ui.title_meditate_break'.tr(),
          'icon': Icons.spa_rounded,
          'colors': studyColors,
          'breakColors': breakColors,
          'themeColor': themeColor,
          'themeBreakColor': themeBreakColor,
        };
      case 'study':
      default:
        return {
          'studyTitle': 'timer_ui.title_study_study'.tr(),
          'breakTitle': 'timer_ui.title_study_break'.tr(),
          'icon': Icons.local_fire_department_rounded,
          'colors': studyColors,
          'breakColors': breakColors,
          'themeColor': themeColor,
          'themeBreakColor': themeBreakColor,
        };
    }
  }

  void _showResetConfirmDialog(BuildContext context) {
    SegaConfirmDialog.show(
      context: context,
      title: 'timer_ui.reset_title'.tr(),
      content: 'timer_ui.reset_desc'.tr(),
      confirmText: 'timer_ui.reset_btn'.tr(),
      isDangerous: true,
      onConfirm: () => _viewModel.reset(),
    );
  }

  // 집중/휴식 중 '중단' → 휴식(또는 집중 재개) vs 저장 후 종료를 선택받는다.
  void _showInterruptDialog(
      BuildContext context, TimerPhase phase, double goalAchievement) {
    final bool isBreakPhase =
        phase == TimerPhase.breaking || phase == TimerPhase.pausedBreak;
    final String title = isBreakPhase ? '휴식을 중단할까요?' : '집중을 중단할까요?';
    final String continueText = isBreakPhase ? '집중 다시 시작' : '휴식하기';
    final SegaButtonVariant continueVariant =
        isBreakPhase ? SegaButtonVariant.warning : SegaButtonVariant.secondary;

    showDialog(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.8),
      builder: (ctx) => SegaDialog(
        title: title,
        showCloseButton: false,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: SegaTextStyles.pixelH4.copyWith(color: _c.heading),
            ),
            const SizedBox(height: 8),
            Text(
              '지금까지의 집중 기록은 저장돼요.',
              textAlign: TextAlign.center,
              style: SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
            ),
            const SizedBox(height: 24),
            SegaButton(
              label: continueText,
              variant: continueVariant,
              fullWidth: true,
              onPressed: () {
                Navigator.pop(ctx);
                if (isBreakPhase) {
                  _viewModel.startStudy();
                } else {
                  _viewModel.startBreakTime();
                }
              },
            ),
            const SizedBox(height: 10),
            SegaButton(
              label: '타이머 종료',
              variant: SegaButtonVariant.danger,
              fullWidth: true,
              onPressed: () {
                Navigator.pop(ctx);
                _viewModel.pause();
                _showFocusScoreBottomSheet(context, goalAchievement);
              },
            ),
            const SizedBox(height: 4),
            SegaButton(
              label: isBreakPhase ? '계속 휴식' : '계속 집중',
              variant: SegaButtonVariant.ghost,
              size: SegaButtonSize.sm,
              fullWidth: true,
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  }


  void _showSetupBottomSheet(BuildContext context) async {
    final roadmap = await _viewModel.getProgressRoadmap();
    final recommendedDuration = roadmap['recommendedDuration'] as Duration;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StudyTimeInputScreen(
          onStudyStart: widget.onStudyStart,
          recommendedDuration: recommendedDuration,
          initialGoalDuration: Duration(seconds: _viewModel.targetGoalSeconds),
        );
      },
    );
  }

  void _showTherapyBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return const MeditationTherapyWidget();
      },
    );
  }

  void _showAchievementDialog(BuildContext context, double goalAchievement) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: SegaDialog(
            kicker: '달성',
            title: 'timer_ui.achievement_title'.tr(),
            showCloseButton: false,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Lottie.asset(
                  'assets/finish.json',
                  width: 180,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Icon(Icons.workspace_premium_rounded,
                        size: 80, color: _c.brand);
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'timer_ui.achievement_desc'.tr(),
                  style: SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
                ),
                const SizedBox(height: 4),
                goalAchievement.isNaN
                    ? Text(
                        '0%',
                        style: SegaTextStyles.pixelNumber.copyWith(color: _c.brand),
                      )
                    : Text(
                        '${goalAchievement.toStringAsFixed(1)}%',
                        style: SegaTextStyles.pixelNumber.copyWith(color: _c.brand),
                      ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _RewardChip(label: '+${_viewModel.lastEarnedGems}', caption: '젬'),
                    const SizedBox(width: 12),
                    _RewardChip(label: '+${_viewModel.lastEarnedExp}', caption: 'EXP'),
                  ],
                ),
              ],
            ),
            actions: [
              SegaButton(
                label: 'timer_ui.go_to_garden'.tr(),
                variant: SegaButtonVariant.brand,
                fullWidth: true,
                onPressed: () {
                  Navigator.pop(context);
                  widget.onGarden();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showFocusScoreBottomSheet(
      BuildContext context, double goalAchievement) {
    int selectedScore = 3; // 기본값: 보통
    final List<Map<String, dynamic>> emojiScores = [
      {'emoji': '🥱', 'label': 'timer_ui.score_very_bad'.tr(), 'score': 1},
      {'emoji': '😟', 'label': 'timer_ui.score_bad'.tr(), 'score': 2},
      {'emoji': '😐', 'label': 'timer_ui.score_normal'.tr(), 'score': 3},
      {'emoji': '🙂', 'label': 'timer_ui.score_good'.tr(), 'score': 4},
      {'emoji': '🔥', 'label': 'timer_ui.score_perfect'.tr(), 'score': 5},
    ];

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: _c.neutralPrimaryMedium,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Container(
              decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(
                        color: _c.borderDefault.withValues(alpha: 0.2), width: 2)),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'timer_ui.score_title'.tr(),
                    textAlign: TextAlign.center,
                    style: SegaTextStyles.pixelH4.copyWith(color: _c.heading),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'timer_ui.score_desc'.tr(),
                    textAlign: TextAlign.center,
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: _c.bodySubtle,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: emojiScores.map((item) {
                      final bool isSelected = selectedScore == item['score'];
                      return GestureDetector(
                        onTap: () {
                          setModalState(() {
                            selectedScore = item['score'];
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? _c.brand.withValues(alpha: 0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? _c.brand.withValues(alpha: 0.5)
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                item['emoji'],
                                style: const TextStyle(fontSize: 32),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                width: 56,
                                child: Text(
                                  item['label'],
                                  style: SegaTextStyles.caption.copyWith(
                                    fontSize: 11,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: isSelected
                                        ? _c.brand
                                        : _c.bodySubtle,
                                  ),
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                    ),
                  ),
                  const SizedBox(height: 28),
                  SegaButton(
                    label: 'timer_ui.score_submit'.tr(),
                    variant: SegaButtonVariant.brand,
                    size: SegaButtonSize.base,
                    fullWidth: true,
                    onPressed: () async {
                      Navigator.pop(context); // 바텀 시트 닫기
                      final elapsedMinutes =
                          _viewModel.elapsedStudyTime.inMinutes == 0
                              ? 1
                              : _viewModel.elapsedStudyTime.inMinutes;
                      final points = elapsedMinutes * selectedScore;

                      // 모임 보스 레이드 타격 처리
                      final uid = FirebaseAuth.instance.currentUser?.uid ??
                          'local_test_user';
                      final service = SocialServiceFactory.create();

                      if (_activeGroupId != null &&
                          _viewModel.isGroupRuleApplied) {
                        await service.attackBoss(
                            _activeGroupId!, points, uid);
                      }

                      await _viewModel.finishSession(selectedScore);

                      _isLastSocialFocusing = false;
                      await _uploadSocialState(
                        isFocusing: false,
                        timerState: 'breaking',
                        targetDurationMinutes:
                            _viewModel.currentBreakDuration.inMinutes,
                        currentSessionStartTime: DateTime.now(),
                      );

                      if (mounted) {
                        _showMoldoPointPopup(
                          minutes: elapsedMinutes,
                          score: selectedScore,
                          points: points,
                          groupId: _viewModel.isGroupRuleApplied
                              ? _activeGroupId
                              : null,
                          damage:
                              _viewModel.isGroupRuleApplied ? points : null,
                        );
                      }
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showDailyGoalAchievedDialog(int bonusGems, int bonusExp) {
    showDialog(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.82),
      barrierDismissible: false,
      builder: (context) {
        return SegaDialog(
          kicker: '목표 달성',
          title: '오늘 목표를 채웠어요',
          showCloseButton: false,
          body: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _c.quaternaryBrand.withValues(alpha: 0.12),
                    border: Border.all(
                      color: _c.quaternaryBrand.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    '완',
                    style: SegaTextStyles.pixelH4.copyWith(
                      color: _c.quaternaryBrand,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '오늘 목표를 채웠어요',
                  style: SegaTextStyles.pixelH4.copyWith(color: _c.heading),
                ),
                const SizedBox(height: 8),
                Text(
                  '${formatDurationShort(_viewModel.targetGoalSeconds)} 목표를 달성했습니다. 보상은 지급됐고, 원하면 같은 레벨 인터벌로 계속 몰두할 수 있어요.',
                  textAlign: TextAlign.center,
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: _c.bodySubtle,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _RewardChip(label: '+$bonusGems', caption: '젬'),
                    const SizedBox(width: 10),
                    _RewardChip(label: '+$bonusExp', caption: 'EXP'),
                  ],
                ),
                const SizedBox(height: 22),
              ],
            ),
          ),
          actions: [
            SegaButton(
              label: '계속 몰두하기',
              variant: SegaButtonVariant.brand,
              fullWidth: true,
              onPressed: () {
                Navigator.pop(context);
                _viewModel.reset();
                _quickStartStudy();
              },
            ),
            SegaButton(
              label: '오늘은 마무리',
              variant: SegaButtonVariant.ghost,
              fullWidth: true,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionButtons(TimerPhase phase, double goalAchievement) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    String primaryText = '집중 시작';
    VoidCallback? primaryAction;
    SegaButtonVariant primaryVariant = SegaButtonVariant.brand;

    late String secondaryText;
    late VoidCallback secondaryAction;
    late SegaButtonVariant secondaryVariant;

    switch (phase) {
      case TimerPhase.idle:
        primaryText = '바로 시작';
        primaryAction = () => _quickStartStudy();
        primaryVariant = SegaButtonVariant.brand;
        secondaryText = '주제 설정';
        secondaryAction = () => _startStudyWithDialog();
        secondaryVariant = isLight
            ? SegaButtonVariant.brand
            : SegaButtonVariant.dark;
        break;

      case TimerPhase.focusing:
        primaryText = '일시정지';
        primaryAction = () => _viewModel.pause();
        primaryVariant = SegaButtonVariant.warning;

        secondaryText = '중단';
        secondaryAction =
            () => _showInterruptDialog(context, phase, goalAchievement);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.pausedFocus:
        primaryText = '집중 재개 ▶️';
        primaryAction = () => _viewModel.resume();
        primaryVariant = SegaButtonVariant.brand;

        secondaryText = '중단';
        secondaryAction =
            () => _showInterruptDialog(context, phase, goalAchievement);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.breakReady:
        primaryText = '휴식 시작';
        primaryAction = () => _viewModel.startBreakTime();
        primaryVariant = SegaButtonVariant.secondary;

        secondaryText = '중단';
        secondaryAction =
            () => _showInterruptDialog(context, phase, goalAchievement);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.breaking:
        primaryText = '일시정지';
        primaryAction = () => _viewModel.pause();
        primaryVariant = SegaButtonVariant.warning;

        secondaryText = '중단';
        secondaryAction =
            () => _showInterruptDialog(context, phase, goalAchievement);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.pausedBreak:
        primaryText = '휴식 재개';
        primaryAction = () => _viewModel.resume();
        primaryVariant = SegaButtonVariant.secondary;

        secondaryText = '중단';
        secondaryAction =
            () => _showInterruptDialog(context, phase, goalAchievement);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.completed:
        primaryText = '세션 완료';
        primaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        primaryVariant = SegaButtonVariant.brand;

        secondaryText = '초기화';
        secondaryAction = () => _showResetConfirmDialog(context);
        secondaryVariant = SegaButtonVariant.dark;
        break;
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 2,
              child: SegaButton(
                label: secondaryText,
                variant: secondaryVariant,
                size: SegaButtonSize.base,
                fullWidth: true,
                onPressed: secondaryAction,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: SegaButton(
                label: primaryText,
                variant: primaryVariant,
                size: SegaButtonSize.base,
                fullWidth: true,
                onPressed: primaryAction,
              ),
            ),
          ],
        ),
        if (phase != TimerPhase.idle && phase != TimerPhase.completed) ...[
          const SizedBox(height: 10),
          SegaButton(
            label: '리셋',
            variant: SegaButtonVariant.ghost,
            size: SegaButtonSize.xs,
            icon: const Icon(Icons.refresh_rounded, size: 12),
            onPressed: () => _showResetConfirmDialog(context),
          ),
        ],
      ],
    );
  }

  Widget _buildSummaryCard(SessionConfig config) {
    final isGroup = _viewModel.isGroupRuleApplied && _activeGroupId != null;
    final displayFocus = config.focusMinutes;

    final breakMin = config.breakMin;
    final breakMax = config.breakMax;

    String presetName = '일반 몰두';
    if (config.preset == 'pomodoro') presetName = '뽀모도로';
    if (config.preset == 'study') presetName = '일반 몰두';
    if (config.preset == 'hyper') presetName = '초몰두';
    if (config.preset == 'custom') presetName = '사용자 정의';

    final ruleLabel = isGroup
        ? '${_activeGroupName ?? "모임방"} 하루 목표 적용'
        : '$presetName · 성장 코칭';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegaBadge(
            label: ruleLabel,
            variant: SegaBadgeVariant.warning,
            pill: true,
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$displayFocus',
                style: SegaTextStyles.pixelNumber.copyWith(
                  color: _c.heading,
                  height: 0.9,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 8),
                child: Text(
                  '분',
                  style: SegaTextStyles.h5.copyWith(
                    color: _c.body,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '레벨이 정한 한 번의 집중 인터벌입니다.',
            style: SegaTextStyles.caption.copyWith(
              color: _c.bodySubtle,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: SegaCard(
                  backgroundColor: _c.neutralPrimaryStrong,
                  border: const Border(),
                  shadow: false,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '오늘 총 목표',
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.bodySubtle,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatDurationShort(_viewModel.targetGoalSeconds),
                        style: SegaTextStyles.h6.copyWith(
                          color: _c.heading,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SegaCard(
                  backgroundColor: _c.neutralPrimaryStrong,
                  border: const Border(),
                  shadow: false,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '랜덤 휴식',
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.bodySubtle,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$breakMin-$breakMax분',
                        style: SegaTextStyles.h6.copyWith(
                          color: _c.heading,
                        ),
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


  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final config =
            _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
        // 설정이 완료되지 않은 상태(0초)로 진입 시, 설정 유도 Empty State 화면 노출
        final totalStudy = _viewModel.getTotalStudyTime();
        final dailyGoalDuration =
            Duration(seconds: _viewModel.targetGoalSeconds);
        final goalAchievement = dailyGoalDuration.inSeconds > 0
            ? (totalStudy.inSeconds / dailyGoalDuration.inSeconds * 100)
            : 0.0;

        // 공부 시간이 다 되어 세션이 최종 종료되거나 완료 트리거 작동 시 자동으로 집중도 입력 시트 팝업
        if (_viewModel.currentPhase == TimerPhase.completed &&
            _viewModel.hasFinishedTriggered) {
          _viewModel.hasFinishedTriggered = false; // 플래그를 즉시 소비하여 다중 호출 차단
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showFocusScoreBottomSheet(context, goalAchievement);
          });
        }

        // 일일 몰두 목표 달성 시 보상 및 익일 목표 조율 팝업 트리거
        if (_viewModel.showDailyGoalAchievedEvent) {
          _viewModel.showDailyGoalAchievedEvent = false; // 플래그 즉시 소비
          final gems = _viewModel.dailyGoalBonusGems;
          final exp = _viewModel.dailyGoalBonusExp;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showDailyGoalAchievedDialog(gems, exp);
          });
        }

        Widget buildStudyBreakPairs() {
          List<Widget> tiles = [];
          for (int i = 0; i < _viewModel.studyAndBreakTime.length - 1; i += 2) {
            Duration studyDuration = _viewModel.studyAndBreakTime[i];
            Duration breakDuration = _viewModel.studyAndBreakTime[i + 1];

            tiles.add(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: SegaCard(
                  backgroundColor: _c.neutralPrimaryStrong,
                  border: const Border(),
                  shadow: false,
                  padding: EdgeInsets.zero,
                  child: ListTile(
                  dense: true,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _c.secondaryBrandSoft,
                    ),
                    child: Text(
                      '${(i / 2 + 1).toInt()}',
                      style: SegaTextStyles.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        color: _c.brand,
                      ),
                    ),
                  ),
                  title: Text(
                    'timer_ui.study_session_duration'
                        .tr(args: [_viewModel.formatDuration(studyDuration)]),
                    style: SegaTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.bold,
                      color: _c.heading,
                    ),
                  ),
                  subtitle: Text(
                    'timer_ui.break_session_duration'
                        .tr(args: [_viewModel.formatDuration(breakDuration)]),
                    style: SegaTextStyles.caption.copyWith(
                      color: _c.bodySubtle,
                    ),
                  ),
                ),
              ),
            ),
          );
          }
          return Column(children: tiles);
        }

        return Scaffold(
          backgroundColor: _c.dark,
          body: SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '오늘의 몰두',
                              style: SegaTextStyles.caption.copyWith(
                                color: _c.bodySubtle,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _viewModel.currentStatus == StudyStatus.studying
                                  ? _getPresetLabels()['studyTitle'] as String
                                  : _getPresetLabels()['breakTitle']
                                      as String,
                              style: SegaTextStyles.pixelH4.copyWith(
                                color: _c.heading,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SegaButton(
                        label: _showDetailedSettings ? '닫기' : '설정',
                        variant: _showDetailedSettings
                            ? SegaButtonVariant.warning
                            : SegaButtonVariant.ghost,
                        size: SegaButtonSize.sm,
                        onPressed: () {
                          setState(() {
                            _showDetailedSettings = !_showDetailedSettings;
                          });
                        },
                      ),
                      SegaButton(
                        label: '기록',
                        variant: SegaButtonVariant.ghost,
                        size: SegaButtonSize.sm,
                        onPressed: widget.onMyPage,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  SegaCard(
                    backgroundColor: _c.neutralPrimaryMedium,
                    padding: const EdgeInsets.symmetric(
                        vertical: 28.0, horizontal: 22.0),
                    child: Column(
                      children: [
                        if (_viewModel.currentPhase == TimerPhase.idle) ...[
                          AnimatedCrossFade(
                            firstChild: _buildSummaryCard(config),
                            secondChild: TimerSettingPanel(
                              viewModel: _viewModel,
                              activeGroupId: _activeGroupId,
                              activeGroupTargetSeconds:
                                  _activeGroupTargetSeconds,
                              activeGroupName: _activeGroupName,
                            ),
                            crossFadeState: _showDetailedSettings
                                ? CrossFadeState.showSecond
                                : CrossFadeState.showFirst,
                            duration: const Duration(milliseconds: 300),
                            firstCurve: Curves.easeInOut,
                            secondCurve: Curves.easeInOut,
                            sizeCurve: Curves.easeInOut,
                          ),
                        ] else if (_viewModel.currentPhase ==
                            TimerPhase.breakReady) ...[
                          SizedBox(
                            height: 240,
                            child: Center(
                              child: BreakTimeRouletteWidget(
                                targetDuration: _viewModel.breakTime,
                                onFinished: () {
                                  debugPrint(
                                      '룰렛 롤링 완료! 확정 휴식 시간: ${_viewModel.breakTime.inMinutes}분');
                                },
                              ),
                            ),
                          ),
                        ] else ...[
                          // 원형 그라데이션 게이지 & 낸부 애니메이션/시간
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 240,
                                height: 240,
                                child: CustomPaint(
                                  painter: CircularTimerPainter(
                                    progress: _viewModel.currentPhase ==
                                            TimerPhase.focusing
                                        ? (_viewModel.targetStudyTime
                                                    .inSeconds >
                                                0
                                            ? (1.0 -
                                                (_viewModel.time.inSeconds /
                                                    _viewModel.targetStudyTime
                                                        .inSeconds))
                                            : 0.0)
                                        : (_viewModel.currentPhase ==
                                                TimerPhase.breaking)
                                            ? (_viewModel.currentBreakDuration
                                                        .inSeconds >
                                                    0
                                                ? (1.0 -
                                                    (_viewModel.breakTime
                                                            .inSeconds /
                                                        _viewModel
                                                            .currentBreakDuration
                                                            .inSeconds))
                                                : 0.0)
                                            : 0.0,
                                    baseColor: _c.borderDefault.withValues(alpha: 0.08),
                                    progressColors: _viewModel.currentPhase ==
                                                TimerPhase.focusing ||
                                            _viewModel.currentPhase ==
                                                TimerPhase.pausedFocus
                                        ? _getPresetLabels()['colors']
                                            as List<Color>
                                        : _getPresetLabels()['breakColors']
                                            as List<Color>,
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // 네온 상태 아이콘 & 상태 텍스트 (Lottie 완전 제거)
                                  if (_viewModel.currentPhase ==
                                          TimerPhase.focusing ||
                                      _viewModel.currentPhase ==
                                          TimerPhase.pausedFocus) ...[
                                    Text(
                                      _getPresetLabels()['studyTitle']
                                          as String,
                                      style: SegaTextStyles.caption.copyWith(
                                        color: _getPresetLabels()['themeColor']
                                            as Color,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ] else if (_viewModel.currentPhase ==
                                          TimerPhase.breaking ||
                                      _viewModel.currentPhase ==
                                          TimerPhase.pausedBreak) ...[
                                    Text(
                                      _getPresetLabels()['breakTitle']
                                          as String,
                                      style: SegaTextStyles.caption.copyWith(
                                        color: _getPresetLabels()[
                                            'themeBreakColor'] as Color,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ] else ...[
                                    Text(
                                      'timer_ui.status_achieved'.tr(),
                                      style: SegaTextStyles.caption.copyWith(
                                        color: _c.warning,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),

                                  // 고품격 타이머 텍스트 렌더러
                                  if (_viewModel.currentPhase !=
                                          TimerPhase.idle &&
                                      _viewModel.currentPhase !=
                                          TimerPhase.completed)
                                    CustomTimeText(
                                      time: (_viewModel.currentPhase ==
                                                  TimerPhase.focusing ||
                                              _viewModel.currentPhase ==
                                                  TimerPhase.pausedFocus)
                                          ? _viewModel.time
                                          : _viewModel.breakTime,
                                    )
                                  else
                                    Text(
                                      'timer_ui.status_ready'.tr(),
                                      style: SegaTextStyles.pixelH4.copyWith(
                                        color: _c.body,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          // 목표달성도 미니 캡슐 바
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.flag_rounded,
                                  size: 14, color: _c.brand),
                              const SizedBox(width: 4),
                              Text(
                                'timer_ui.goal_achievement_rate'.tr(args: [
                                  goalAchievement.toStringAsFixed(1)
                                ]),
                                style: SegaTextStyles.caption.copyWith(
                                  color: _c.bodySubtle,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  _buildActionButtons(
                      _viewModel.currentPhase, goalAchievement),

                  const SizedBox(height: 32),

                  // [NEW] 뇌 휴식 게임 포털 배너 (휴식 중일 때만 노출)
                  if (_viewModel.currentPhase == TimerPhase.breaking ||
                      _viewModel.currentPhase == TimerPhase.pausedBreak) ...[
                    SegaCard(
                      backgroundColor: _c.neutralPrimaryMedium,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 16),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const GameZoneScreen()),
                        );
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '휴식 게임',
                                  style: SegaTextStyles.bodySmall.copyWith(
                                    color: _c.heading,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '휴식 중에만 짧게 여는 보조 기능입니다.',
                                  style: SegaTextStyles.caption.copyWith(
                                    color: _c.bodySubtle,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '열기',
                            style: SegaTextStyles.caption.copyWith(
                              color: _c.bodySubtle,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // 집중력 강화 테라피 패널 호출 배너
                  SegaCard(
                    backgroundColor: _c.neutralPrimaryMedium,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    onTap: () => _showTherapyBottomSheet(context),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'therapy.title'.tr(),
                                style: SegaTextStyles.bodySmall.copyWith(
                                  color: _c.heading,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'therapy.breath_tip'.tr(),
                                style: SegaTextStyles.caption.copyWith(
                                  color: _c.bodySubtle,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '열기',
                          style: SegaTextStyles.caption.copyWith(
                            color: _c.bodySubtle,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // 집중 및 휴식 세션 타임라인 보드
                  SegaCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'timer.timeline_title'.tr(),
                          style: SegaTextStyles.bodySmall.copyWith(
                            color: _c.heading,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (_viewModel.studyAndBreakTime.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 36),
                              child: Text(
                                'timer.no_timeline_session'.tr(),
                                textAlign: TextAlign.center,
                                style: SegaTextStyles.caption.copyWith(
                                  color: _c.bodySubtle,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          )
                        else
                          buildStudyBreakPairs(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// 원형 타이머 네온 프로그레스 바 페인터
class CircularTimerPainter extends CustomPainter {
  final double progress;
  final Color baseColor;
  final List<Color> progressColors;

  CircularTimerPainter({
    required this.progress,
    required this.baseColor,
    required this.progressColors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 12) / 2;
    const strokeWidth = 6.0;

    // 배경 원형 트랙
    final paintBase = Paint()
      ..color = baseColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, paintBase);

    // 실제 움직이는 프로그레스 원형 아크
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 1. 은은한 발광 효과 (Glow)
    final paintGlow = Paint()
      ..shader = SweepGradient(
        colors: progressColors.map((c) => c.withValues(alpha: 0.15)).toList(),
        startAngle: -3.141592 / 2,
        endAngle: 3 * 3.141592 / 2,
        tileMode: TileMode.clamp,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth + 4.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    canvas.drawArc(
        rect, -3.141592 / 2, 2 * 3.141592 * progress, false, paintGlow);

    // 2. 메인 프로그레스 선
    final paintProgress = Paint()
      ..shader = SweepGradient(
        colors: progressColors,
        startAngle: -3.141592 / 2,
        endAngle: 3 * 3.141592 / 2,
        tileMode: TileMode.clamp,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawArc(
        rect, -3.141592 / 2, 2 * 3.141592 * progress, false, paintProgress);
  }

  @override
  bool shouldRepaint(covariant CircularTimerPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.baseColor != baseColor ||
        oldDelegate.progressColors != progressColors;
  }
}

class BreakTimeRouletteWidget extends StatefulWidget {
  final Duration targetDuration;
  final VoidCallback onFinished;

  const BreakTimeRouletteWidget({
    super.key,
    required this.targetDuration,
    required this.onFinished,
  });

  @override
  State<BreakTimeRouletteWidget> createState() =>
      _BreakTimeRouletteWidgetState();
}

class _BreakTimeRouletteWidgetState extends State<BreakTimeRouletteWidget> {
  late Timer _timer;
  int _currentDisplayMinutes = 5;
  int _elapsedTicks = 0;
  final int _totalTicks = 15; // 15번 롤링
  final Random _random = Random();
  bool _isFinished = false;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      if (_elapsedTicks < _totalTicks) {
        setState(() {
          _currentDisplayMinutes =
              3 + _random.nextInt(25); // 3 ~ 27 사이의 무작위 값 표시
          _elapsedTicks++;
        });
      } else {
        _timer.cancel();
        setState(() {
          _currentDisplayMinutes = widget.targetDuration.inMinutes == 0
              ? 1
              : widget.targetDuration.inMinutes;
          _isFinished = true;
        });
        widget.onFinished();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _isFinished ? '휴식 시간이 정해졌어요' : '랜덤 휴식 시간을 고르는 중',
          style: SegaTextStyles.bodySmall.copyWith(
            color: _c.brand,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 12),
        AnimatedScale(
          scale: _isFinished ? 1.1 : 1.0,
          duration: const Duration(milliseconds: 300),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$_currentDisplayMinutes',
                style: SegaTextStyles.pixelNumber.copyWith(
                  color: _c.heading,
                  letterSpacing: 0.3,
                  shadows: [
                    Shadow(
                      color: _c.brand,
                      blurRadius: 15,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 12),
                child: Text(
                  'common.minute'.tr(),
                  style: SegaTextStyles.h5.copyWith(
                    color: _c.body,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _isFinished ? '이만큼 쉬고 다시 몰입해요.' : '이번 휴식 길이를 정하고 있어요.',
          style: SegaTextStyles.caption.copyWith(
            color: _c.bodySubtle,
          ),
        ),
      ],
    );
  }
}


class _PresetChip extends StatelessWidget {
  final String label;
  final int seconds;
  final int current;
  final VoidCallback onTap;

  const _PresetChip({
    required this.label,
    required this.seconds,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = current == seconds;
    return GestureDetector(
      onTap: onTap,
      child: SegaBadge(
        label: label,
        variant: isSelected ? SegaBadgeVariant.brand : SegaBadgeVariant.gray,
        pill: true,
      ),
    );
  }
}

class _RewardChip extends StatelessWidget {
  final String label;
  final String caption;

  const _RewardChip({required this.label, required this.caption});

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.neutralPrimarySoft,
        borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
        border: Border.all(color: c.borderDefault.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: SegaTextStyles.pixelCaption.copyWith(
              color: c.heading,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            caption,
            style: SegaTextStyles.caption.copyWith(
              color: c.bodySubtle,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class TimerSettingPanel extends StatelessWidget {
  final TimerViewModel viewModel;
  final String? activeGroupId;
  final int? activeGroupTargetSeconds;
  final String? activeGroupName;

  const TimerSettingPanel({
    super.key,
    required this.viewModel,
    this.activeGroupId,
    this.activeGroupTargetSeconds,
    this.activeGroupName,
  });

  static const int _normalFocusMinSeconds = 5 * 60;
  static const int _normalFocusMaxSeconds = 60 * 60;
  static const int _normalGoalMinSeconds = 30 * 60;
  static const int _normalGoalMaxSeconds = 6 * 60 * 60;

  double _clampedSliderValue(int seconds, int min, int max) {
    return seconds.toDouble().clamp(min.toDouble(), max.toDouble()).toDouble();
  }

  Widget _settingCard({required Widget child, required SegaColorTokens c}) {
    return SegaCard(
      backgroundColor: c.neutralPrimaryMedium,
      padding: const EdgeInsets.all(14),
      child: child,
    );
  }

  Widget _testPresetCard(
      {required bool selected, required bool disabled, required SegaColorTokens c}) {
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: disabled ? null : () => viewModel.applyTimerTestPreset(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: c.neutralPrimaryMedium,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? c.secondaryBrand
                  : c.borderDefault,
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: c.neutralPrimaryMedium,
                  borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
                  border: Border.all(color: c.secondaryBrand, width: 1),
                ),
                child: Text(
                  '테스트',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  disabled ? '모임 룰 해제 후 테스트 설정 사용 가능' : '한 사이클 15초 · 총 목표 1분',
                  style: SegaTextStyles.caption.copyWith(
                    color: selected ? c.heading : c.bodySubtle,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded,
                    color: c.secondaryBrand, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final config = viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
    final disabled = viewModel.isGroupRuleApplied && activeGroupId != null;
    final isTestPreset = config.focusSeconds == 15 &&
        viewModel.targetGoalSeconds == 60 &&
        config.preset == 'test';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeGroupId != null) ...[
          SegaCard(
            backgroundColor: c.neutralPrimaryMedium,
            border: viewModel.isGroupRuleApplied
                ? Border.all(color: c.borderBrand, width: 1)
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.group_rounded,
                              color: c.brand, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${activeGroupName ?? "모임방"} 공동 룰 적용',
                              overflow: TextOverflow.ellipsis,
                              style: SegaTextStyles.bodySmall.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: viewModel.isGroupRuleApplied,
                      activeColor: c.brand,
                      activeTrackColor: c.brandSoft,
                      inactiveThumbColor: c.bodySubtle,
                      inactiveTrackColor: c.neutralPrimarySoft,
                      onChanged: (val) async {
                        await viewModel.setGroupRuleApplied(val);
                        if (val && activeGroupTargetSeconds != null) {
                          await viewModel.changeTargetGoalSeconds(
                              activeGroupTargetSeconds!);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  viewModel.isGroupRuleApplied
                      ? '• 모임은 오늘 총 목표만 적용합니다. 한 사이클 집중 시간은 개인 설정을 유지해요.'
                      : '• 모임 목표를 끄면 개인 목표로 진행합니다. 세션 완료 시 모임 보스를 타격하지 않습니다.',
                  style: SegaTextStyles.caption.copyWith(
                    color: viewModel.isGroupRuleApplied
                        ? c.heading
                        : c.bodySubtle,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        _testPresetCard(selected: isTestPreset, disabled: disabled, c: c),
        const SizedBox(height: 14),
        _settingCard(
          c: c,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '한 사이클 집중',
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    formatDurationShort(config.focusSeconds),
                    style: SegaTextStyles.h5.copyWith(
                      color: c.brand,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '일반 사용자는 분 단위로 조절하고, 초 단위는 위 테스트 프리셋에서만 사용합니다.',
                style: SegaTextStyles.caption.copyWith(
                  color: c.bodySubtle,
                  height: 1.35,
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: c.brand,
                  inactiveTrackColor: c.borderDefault.withValues(alpha: 0.1),
                  trackHeight: 6.0,
                  thumbColor: c.brand,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 10.0),
                  overlayColor: c.brand.withValues(alpha: 0.12),
                ),
                child: Slider(
                  value: _clampedSliderValue(config.focusSeconds,
                      _normalFocusMinSeconds, _normalFocusMaxSeconds),
                  min: _normalFocusMinSeconds.toDouble(),
                  max: _normalFocusMaxSeconds.toDouble(),
                  divisions: 11,
                  onChanged: (val) {
                    final newSeconds = (val / 300).round() * 300;
                    viewModel.changeFocusCycleSeconds(
                      newSeconds,
                      preset: 'custom',
                    );
                  },
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  _PresetChip(
                    label: '25분',
                    seconds: 1500,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(1500,
                        preset: 'study'),
                  ),
                  _PresetChip(
                    label: '30분',
                    seconds: 1800,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(1800,
                        preset: 'study'),
                  ),
                  _PresetChip(
                    label: '45분',
                    seconds: 2700,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(2700,
                        preset: 'study'),
                  ),
                  _PresetChip(
                    label: '50분',
                    seconds: 3000,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(3000,
                        preset: 'study'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _settingCard(
          c: c,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    disabled ? '모임 오늘 목표' : '오늘 총 목표',
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    formatDurationShort(disabled
                        ? (activeGroupTargetSeconds ??
                            viewModel.targetGoalSeconds)
                        : viewModel.targetGoalSeconds),
                    style: SegaTextStyles.h5.copyWith(
                      color: c.brand,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: c.brand,
                  inactiveTrackColor: c.borderDefault.withValues(alpha: 0.1),
                  disabledActiveTrackColor: c.brand.withValues(alpha: 0.28),
                  disabledInactiveTrackColor: c.borderDefault.withValues(alpha: 0.05),
                  trackHeight: 6.0,
                  thumbColor: c.brand,
                  disabledThumbColor: c.bodySubtle,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 10.0),
                  overlayColor: c.brand.withValues(alpha: 0.12),
                ),
                child: Slider(
                  value: _clampedSliderValue(
                    disabled
                        ? (activeGroupTargetSeconds ??
                            viewModel.targetGoalSeconds)
                        : viewModel.targetGoalSeconds,
                    _normalGoalMinSeconds,
                    _normalGoalMaxSeconds,
                  ),
                  min: _normalGoalMinSeconds.toDouble(),
                  max: _normalGoalMaxSeconds.toDouble(),
                  divisions: 66,
                  onChanged: disabled
                      ? null
                      : (val) {
                          viewModel.changeTargetGoalSeconds(
                            (val / 300).round() * 300,
                          );
                        },
                ),
              ),
              if (!disabled)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    _PresetChip(
                      label: '30분',
                      seconds: 1800,
                      current: viewModel.targetGoalSeconds,
                      onTap: () => viewModel.changeTargetGoalSeconds(1800),
                    ),
                    _PresetChip(
                      label: '1시간',
                      seconds: 3600,
                      current: viewModel.targetGoalSeconds,
                      onTap: () => viewModel.changeTargetGoalSeconds(3600),
                    ),
                    _PresetChip(
                      label: '2시간',
                      seconds: 7200,
                      current: viewModel.targetGoalSeconds,
                      onTap: () => viewModel.changeTargetGoalSeconds(7200),
                    ),
                    _PresetChip(
                      label: '3시간',
                      seconds: 10800,
                      current: viewModel.targetGoalSeconds,
                      onTap: () => viewModel.changeTargetGoalSeconds(10800),
                    ),
                    _PresetChip(
                      label: '4시간',
                      seconds: 14400,
                      current: viewModel.targetGoalSeconds,
                      onTap: () => viewModel.changeTargetGoalSeconds(14400),
                    ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  disabled
                      ? '모임에서는 오늘 총 목표만 동기화됩니다.'
                      : '총 목표를 바꿔도 한 사이클 집중 시간은 바뀌지 않습니다.',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.bodySubtle,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _settingCard(
          c: c,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '랜덤 휴식 범위',
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${config.breakMin}분 ~ ${config.breakMax}분',
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.secondaryBrand,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              RangeSlider(
                values: RangeValues(
                  config.breakMin.toDouble(),
                  config.breakMax.toDouble(),
                ),
                min: 1,
                max: 45,
                divisions: 44,
                activeColor: c.secondaryBrand,
                inactiveColor: c.borderDefault.withValues(alpha: 0.1),
                onChanged: (values) {
                  final start = values.start.round();
                  final end = values.end.round();
                  if (start > end) return;
                  viewModel.changeBreakRangeMinutes(start, end);
                },
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  _PresetChip(
                    label: '2~5분',
                    seconds: 2 * 60 + 5,
                    current: config.breakMin * 60 + config.breakMax,
                    onTap: () => viewModel.changeBreakRangeMinutes(2, 5),
                  ),
                  _PresetChip(
                    label: '5~15분',
                    seconds: 5 * 60 + 15,
                    current: config.breakMin * 60 + config.breakMax,
                    onTap: () => viewModel.changeBreakRangeMinutes(5, 15),
                  ),
                  _PresetChip(
                    label: '10~20분',
                    seconds: 10 * 60 + 20,
                    current: config.breakMin * 60 + config.breakMax,
                    onTap: () => viewModel.changeBreakRangeMinutes(10, 20),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SegaCard(
          backgroundColor: c.neutralPrimaryMedium,
          border: Border.all(color: c.borderBrand, width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.autorenew_rounded,
                  color: c.brand, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '집중이 끝나면 랜덤 휴식이 자동으로 시작됩니다.',
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: c.heading,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
