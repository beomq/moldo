import 'dart:ui';
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';
import 'package:moldo/ui/timer/widget/meditation_therapy_widget.dart';
import 'package:moldo/ui/widget/custom_confirm_dialog.dart';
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
import 'package:moldo/ui/widget/app_toast.dart';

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
  _TimerScreenState createState() => _TimerScreenState();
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
  int? _activeGroupTargetMinutes;
  bool _showDetailedSettings = false;
  String? _activeGroupName;

  @override
  void initState() {
    super.initState();
    _viewModel = TimerViewModel();

    // 만약 widget에서 전달된 설정이 유효하다면(Duration.zero가 아니라면) 우선 세팅
    if (widget.totalStudyTime != Duration.zero) {
      _viewModel.initialize(
        targetStudy: widget.totalStudyTime,
        minBreak: widget.minBreakTime,
        maxBreak: widget.maxBreakTime,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final config = SessionConfig(
          subjectId: _currentCategory,
          focusMinutes: widget.totalStudyTime.inMinutes,
          breakMin: widget.minBreakTime.inMinutes,
          breakMax: widget.maxBreakTime.inMinutes,
          preset: widget.presetType,
        );
        _viewModel.saveSessionConfig(config);
      });
    } else {
      // 0초일 때도 일단 기본 initialize를 돌려서 안전하게 초기화
      _viewModel.initialize(
        targetStudy: const Duration(minutes: 50),
        minBreak: const Duration(minutes: 7),
        maxBreak: const Duration(minutes: 13),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _viewModel.loadSessionConfig();
      });
    }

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

  @override
  void didUpdateWidget(covariant TimerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.totalStudyTime != widget.totalStudyTime ||
        oldWidget.minBreakTime != widget.minBreakTime ||
        oldWidget.maxBreakTime != widget.maxBreakTime) {
      _viewModel.initialize(
        targetStudy: widget.totalStudyTime,
        minBreak: widget.minBreakTime,
        maxBreak: widget.maxBreakTime,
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

    final service =
        isFirebaseInitialized && FirebaseAuth.instance.currentUser != null
            ? FirebaseSocialService()
            : globalMockService;

    await service.updateMyStatus(myStatus);
  }

  Future<void> _loadGroupSettings() async {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    final box = await Hive.openBox('settings_$uid');

    final activeGroupId = box.get('active_group_id') as String?;
    final activeGroupTargetMinutes =
        box.get('active_group_target_minutes') as int?;
    final activeGroupName = box.get('active_group_name') as String?;

    if (activeGroupId != null && activeGroupTargetMinutes != null) {
      if (mounted) {
        setState(() {
          _activeGroupId = activeGroupId;
          _activeGroupTargetMinutes = activeGroupTargetMinutes;
          _activeGroupName = activeGroupName;

          // 모임 룰 적용이 활성화되었을 때만 공동 목표 집중 시간 강제 주입
          if (_viewModel.isGroupRuleApplied) {
            _viewModel.initialize(
              targetStudy: Duration(minutes: activeGroupTargetMinutes),
              minBreak: widget.minBreakTime,
              maxBreak: widget.maxBreakTime,
            );
          }
        });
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
    final service =
        isFirebaseInitialized && FirebaseAuth.instance.currentUser != null
            ? FirebaseSocialService()
            : globalMockService;
    final commentController = TextEditingController();

    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.9),
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF16162A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(
                color: Colors.cyanAccent.withOpacity(0.3), width: 1.5),
          ),
          content: Container(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.cyanAccent.withOpacity(0.1),
                    border: Border.all(color: Colors.cyanAccent, width: 1.5),
                  ),
                  child: const Icon(Icons.bolt_rounded,
                      color: Colors.cyanAccent, size: 36),
                ),
                const SizedBox(height: 16),
                const Text(
                  '몰두 세션 완료!',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '$minutes분 집중 × 집중도 $score점',
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 11),
                ),
                const SizedBox(height: 12),
                Text(
                  '+$points P',
                  style: const TextStyle(
                    color: Colors.cyanAccent,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                    fontFamily: 'MavenPro',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '획득한 몰두 포인트가 모임방 랭킹에 즉시 반영되었습니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white60, fontSize: 10, height: 1.3),
                ),

                // 모임방 소감 한마디 남기기 입력창 (모임방이 연결된 경우에만 노출)
                if (groupId != null) ...[
                  const SizedBox(height: 14),
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 12),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '모임방 소감 한 줄 남기기 🌱',
                      style: TextStyle(
                          color: Colors.grey,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: commentController,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: '예: 알고리즘 5문제 해결! 🚀',
                      hintStyle:
                          TextStyle(color: Colors.grey.shade600, fontSize: 11),
                      filled: true,
                      fillColor: const Color(0xFF0F0F1A),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none),
                    ),
                  ),
                ],

                // 모임 레이드 정보 표시부
                if (groupId != null && damage != null) ...[
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white12, height: 1),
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
                              Text(
                                '게으름 보스 타격! (-$damage HP)',
                                style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12),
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
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!isDefeated)
                                Text(
                                  'HP ${group.bossCurrentHp}/${group.bossMaxHp}',
                                  style: const TextStyle(
                                      color: Colors.grey, fontSize: 10),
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
                                backgroundColor: Colors.white.withOpacity(0.06),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color.lerp(Colors.redAccent,
                                      Colors.orangeAccent, progress)!,
                                ),
                              ),
                            ),
                          ] else ...[
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: Colors.green.withOpacity(0.3)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.stars_rounded,
                                      color: Colors.greenAccent, size: 14),
                                  const SizedBox(width: 6),
                                  Text(
                                    '협동 보상 💎${group.bossRewardGems} 획득 완료!',
                                    style: const TextStyle(
                                        color: Colors.greenAccent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold),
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

                const SizedBox(height: 20),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8E75FF),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 12),
                  ),
                  onPressed: () async {
                    final comment = commentController.text.trim();
                    if (groupId != null && comment.isNotEmpty) {
                      // 1. 개인정보 및 스팸 차단
                      if (ContentFilter.hasRestrictedContent(comment)) {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: const Color(0xFF16162A),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: const BorderSide(
                                  color: Colors.redAccent, width: 1.5),
                            ),
                            title: const Row(
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    color: Colors.redAccent),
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
                              style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                  height: 1.4),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('확인',
                                    style: TextStyle(color: Colors.redAccent)),
                              ),
                            ],
                          ),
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
                  child: const Text('확인',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ),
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
      barrierColor: Colors.black.withOpacity(0.8),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: Colors.white.withOpacity(0.08)),
              ),
              title: Row(
                children: [
                  const Icon(Icons.rocket_launch_rounded,
                      color: Colors.cyanAccent),
                  const SizedBox(width: 8),
                  Text(
                    _activeGroupId != null ? '$_activeGroupName' : '몰두 세션 설정',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_activeGroupId != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF22223B),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '💡 모임 공동 룰 적용 중\n• 집중 시간: $_activeGroupTargetMinutes분 고정',
                          style: const TextStyle(
                              color: Colors.cyanAccent,
                              fontSize: 11,
                              height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      const Text(
                        '어떤 분야에 몰두하실 건가요?',
                        style: TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ['공부', '개발', '독서', '디자인', '기타'].map((cat) {
                          final isSelected = selectedCategory == cat;
                          return InkWell(
                            onTap: () {
                              setState(() {
                                selectedCategory = cat;
                              });
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.cyanAccent.withOpacity(0.15)
                                    : const Color(0xFF22223B),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.cyanAccent
                                      : Colors.white.withOpacity(0.05),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                cat,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.cyanAccent
                                      : Colors.grey.shade300,
                                  fontSize: 12,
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
                    const Text(
                      '지금 할 일 (주제)',
                      style: TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: subjectController,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: '예: 수학 문제집 풀기, 플러터 코딩',
                        hintStyle: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12),
                        filled: true,
                        fillColor: const Color(0xFF0F0F1A),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '한 줄 각오',
                      style: TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: messageController,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: '예: 1시간 동안 딴짓 금지!',
                        hintStyle: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12),
                        filled: true,
                        fillColor: const Color(0xFF0F0F1A),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('취소', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyanAccent,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                  ),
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
                  child: const Text('시작하기',
                      style: TextStyle(fontWeight: FontWeight.bold)),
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

    // 테마별 컬러셋 정의
    List<Color> studyColors = [
      const Color(0xFFFF5A36),
      const Color(0xFFFF8566),
      const Color(0xFFFF5A36)
    ];
    List<Color> breakColors = [
      const Color(0xFF8E75FF),
      const Color(0xFFA594FF),
      const Color(0xFF8E75FF)
    ];
    Color themeColor = const Color(0xFFFF5A36);
    Color themeBreakColor = const Color(0xFF8E75FF);

    if (theme == 'cyber') {
      studyColors = [
        Colors.cyanAccent,
        const Color(0xFF8E75FF),
        Colors.cyanAccent
      ];
      breakColors = [
        const Color(0xFF8E75FF),
        Colors.pinkAccent,
        const Color(0xFF8E75FF)
      ];
      themeColor = Colors.cyanAccent;
      themeBreakColor = const Color(0xFF8E75FF);
    } else if (theme == 'forest') {
      studyColors = [
        const Color(0xFF03C75A),
        Colors.tealAccent,
        const Color(0xFF03C75A)
      ];
      breakColors = [
        Colors.tealAccent,
        Colors.lightGreenAccent,
        Colors.tealAccent
      ];
      themeColor = const Color(0xFF03C75A);
      themeBreakColor = Colors.tealAccent;
    } else if (theme == 'cosmic') {
      studyColors = [
        const Color(0xFF8E75FF),
        Colors.pinkAccent,
        const Color(0xFF8E75FF)
      ];
      breakColors = [
        Colors.pinkAccent,
        Colors.deepOrangeAccent,
        Colors.pinkAccent
      ];
      themeColor = const Color(0xFF8E75FF);
      themeBreakColor = Colors.pinkAccent;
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
    CustomConfirmDialog.show(
      context: context,
      title: 'timer_ui.reset_title'.tr(),
      content: 'timer_ui.reset_desc'.tr(),
      confirmText: 'timer_ui.reset_btn'.tr(),
      isDangerous: true,
      onConfirm: () => _viewModel.reset(),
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
          child: AlertDialog(
            backgroundColor: const Color(0xFF16162A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side:
                  BorderSide(color: Colors.white.withOpacity(0.12), width: 1.5),
            ),
            title: Center(
              child: Text(
                'timer_ui.achievement_title'.tr(),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Lottie.asset(
                  'assets/finish.json',
                  width: 180,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return const Icon(Icons.workspace_premium_rounded,
                        size: 80, color: Colors.cyanAccent);
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'timer_ui.achievement_desc'.tr(),
                  style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                ),
                const SizedBox(height: 4),
                goalAchievement.isNaN
                    ? const Text(
                        '0%',
                        style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            color: Colors.cyanAccent),
                      )
                    : Text(
                        '${goalAchievement.toStringAsFixed(1)}%',
                        style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            color: Colors.cyanAccent),
                      ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.cyanAccent.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.diamond_rounded,
                              color: Colors.cyanAccent, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            '+${_viewModel.lastEarnedGems}',
                            style: const TextStyle(
                              color: Colors.cyanAccent,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'MavenPro',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.deepPurpleAccent.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.bolt_rounded,
                              color: Colors.deepPurpleAccent, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            '+${_viewModel.lastEarnedExp} EXP',
                            style: const TextStyle(
                              color: Colors.deepPurpleAccent,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'MavenPro',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: <Widget>[
              Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(
                      colors: [Colors.deepPurpleAccent, Colors.cyanAccent],
                    ),
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 32, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onGarden();
                    },
                    child: Text(
                      'timer_ui.go_to_garden'.tr(),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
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
      backgroundColor: const Color(0xFF16162A),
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
                        color: Colors.white.withOpacity(0.12), width: 1.5)),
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
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'timer_ui.score_desc'.tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade400,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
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
                                ? Colors.cyanAccent.withOpacity(0.08)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.cyanAccent.withOpacity(0.5)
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
                              Text(
                                item['label'],
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: isSelected
                                      ? Colors.cyanAccent
                                      : Colors.grey.shade400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: const LinearGradient(
                        colors: [Colors.deepPurpleAccent, Colors.cyanAccent],
                      ),
                    ),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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
                        final service = isFirebaseInitialized &&
                                FirebaseAuth.instance.currentUser != null
                            ? FirebaseSocialService()
                            : globalMockService;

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
                      child: Text(
                        'timer_ui.score_submit'.tr(),
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      ),
                    ),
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
      barrierColor: Colors.black.withOpacity(0.85),
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                    color: Colors.cyanAccent.withOpacity(0.3), width: 1.5),
              ),
              content: Container(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    // 트로피 네온 데코레이션
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.yellowAccent.withOpacity(0.1),
                        border:
                            Border.all(color: Colors.yellowAccent, width: 1.5),
                      ),
                      child: const Icon(Icons.emoji_events_rounded,
                          color: Colors.yellowAccent, size: 36),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '일일 몰두 목표 완수! 🏆',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '오늘 설정한 목표인 ${_viewModel.targetGoalMinutes}분을 달성하여\n추가 보너스 혜택이 지급되었습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 11,
                          height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.04),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: Colors.cyanAccent.withOpacity(0.2)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.diamond_rounded,
                                  color: Colors.cyanAccent, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                '+$bonusGems',
                                style: const TextStyle(
                                    color: Colors.cyanAccent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.04),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color:
                                    Colors.deepPurpleAccent.withOpacity(0.2)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.bolt_rounded,
                                  color: Colors.deepPurpleAccent, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                '+$bonusExp EXP',
                                style: const TextStyle(
                                    color: Colors.deepPurpleAccent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 18),
                    const Text(
                      '내일의 몰두 목표는 어떻게 설정할까요? 🌱',
                      style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 14),

                    // 목표 상향 20분
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8E75FF),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 44),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.rocket_launch_rounded, size: 16),
                      label: Text(
                        '목표 20분 높이기 🚀 (${_viewModel.targetGoalMinutes}분 ➡️ ${_viewModel.targetGoalMinutes + 20}분)',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        _viewModel.changeTargetGoalMinutes(
                            _viewModel.targetGoalMinutes + 20);
                        Navigator.pop(context);
                        AppToast.show(context, '내일 목표가 ${_viewModel.targetGoalMinutes}분으로 상향 설정되었습니다! 🔥',
                            type: AppToastType.success);
                      },
                    ),
                    const SizedBox(height: 8),

                    // 목표 유지
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        minimumSize: const Size(double.infinity, 44),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.lock_rounded, size: 16),
                      label: Text(
                        '현재 목표 유지 🔒 (${_viewModel.targetGoalMinutes}분)',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                      },
                    ),
                    const SizedBox(height: 8),

                    // 직접 조율 슬라이더 펼치기
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        setState(() {
                          _showDetailedSettings = true;
                        });
                        AppToast.show(context, '메인 화면의 상세 조율 패널에서 언제든 바꿀 수 있습니다!',
                            type: AppToastType.info);
                      },
                      icon: const Icon(Icons.tune_rounded,
                          color: Colors.cyanAccent, size: 14),
                      label: const Text(
                        '직접 조율하기 ⚙',
                        style: TextStyle(
                            color: Colors.cyanAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _onPresetSelected(String presetId) {
    int focus = 50;
    int breakMin = 5;
    int breakMax = 15;

    if (presetId == 'pomodoro') {
      focus = 25;
      breakMin = 4;
      breakMax = 6;
    } else if (presetId == 'study') {
      focus = 50;
      breakMin = 7;
      breakMax = 13;
    } else if (presetId == 'hyper') {
      focus = 90;
      breakMin = 13;
      breakMax = 23;
    }

    final current =
        _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
    final newConfig = current.copyWith(
      focusMinutes: focus,
      breakMin: breakMin,
      breakMax: breakMax,
      preset: presetId,
    );
    _viewModel.saveSessionConfig(newConfig);
  }

  Widget _buildActionButtons(TimerPhase phase, double goalAchievement) {
    String primaryText = '집중 시작';
    VoidCallback? primaryAction;
    Gradient primaryGradient = const LinearGradient(
        colors: [Colors.deepPurpleAccent, Color(0xFF6C63FF)]);

    String? secondaryText;
    VoidCallback? secondaryAction;

    switch (phase) {
      case TimerPhase.idle:
        primaryText = '바로 시작';
        primaryAction = () => _quickStartStudy();
        primaryGradient = const LinearGradient(
            colors: [Color(0xFFFF6A3D), Color(0xFFFF6A3D)]);
        secondaryText = '주제 설정';
        secondaryAction = () => _startStudyWithDialog();
        break;

      case TimerPhase.focusing:
        primaryText = '일시정지';
        primaryAction = () => _viewModel.pause();
        primaryGradient = const LinearGradient(
            colors: [Color(0xFFFF8A3D), Color(0xFFFF8A3D)]);

        secondaryText = '세션 완료';
        secondaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        break;

      case TimerPhase.pausedFocus:
        primaryText = '집중 재개 ▶️';
        primaryAction = () => _viewModel.resume();
        primaryGradient = const LinearGradient(
            colors: [Colors.deepPurpleAccent, Color(0xFF6C63FF)]);

        secondaryText = '세션 완료';
        secondaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        break;

      case TimerPhase.breakReady:
        primaryText = '휴식 시작';
        primaryAction = () => _viewModel.startBreakTime();
        primaryGradient = const LinearGradient(
            colors: [Color(0xFF8E75FF), Color(0xFF8E75FF)]);

        secondaryText = '세션 완료';
        secondaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        break;

      case TimerPhase.breaking:
        primaryText = '일시정지';
        primaryAction = () => _viewModel.pause();
        primaryGradient = const LinearGradient(
            colors: [Color(0xFFFF8A3D), Color(0xFFFF8A3D)]);

        secondaryText = '세션 완료';
        secondaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        break;

      case TimerPhase.pausedBreak:
        primaryText = '휴식 재개';
        primaryAction = () => _viewModel.resume();
        primaryGradient = const LinearGradient(
            colors: [Color(0xFF8E75FF), Color(0xFF8E75FF)]);

        secondaryText = '세션 완료';
        secondaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        break;

      case TimerPhase.completed:
        primaryText = '세션 완료';
        primaryAction =
            () => _showFocusScoreBottomSheet(context, goalAchievement);
        primaryGradient = const LinearGradient(
            colors: [Color(0xFFFF6A3D), Color(0xFFFF6A3D)]);

        secondaryText = '초기화';
        secondaryAction = () => _showResetConfirmDialog(context);
        break;
    }

    return Column(
      children: [
        Row(
          children: [
            if (secondaryText != null && secondaryAction != null) ...[
              Expanded(
                flex: 2,
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: Colors.white.withOpacity(0.06),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: secondaryAction,
                    child: Text(
                      secondaryText,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontSize: 13),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              flex: 3,
              child: Container(
                height: 54,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: primaryGradient,
                  boxShadow: [
                    BoxShadow(
                      color: (primaryGradient.colors.first).withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: primaryAction,
                  child: Text(
                    primaryText,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontSize: 14),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (phase != TimerPhase.idle && phase != TimerPhase.completed) ...[
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => _showResetConfirmDialog(context),
            icon: const Icon(Icons.refresh_rounded,
                color: Colors.white38, size: 14),
            label: const Text(
              '타이머 리셋하기',
              style: TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummaryCard(SessionConfig config) {
    final isGroup = _viewModel.isGroupRuleApplied && _activeGroupId != null;
    final displayFocus = isGroup
        ? (_activeGroupTargetMinutes ?? config.focusMinutes)
        : config.focusMinutes;

    final breakMin =
        isGroup ? (widget.minBreakTime.inMinutes) : config.breakMin;
    final breakMax =
        isGroup ? (widget.maxBreakTime.inMinutes) : config.breakMax;

    String presetName = '일반 몰두';
    if (config.preset == 'pomodoro') presetName = '뽀모도로';
    if (config.preset == 'study') presetName = '일반 몰두';
    if (config.preset == 'hyper') presetName = '초몰두';
    if (config.preset == 'custom') presetName = '사용자 정의';

    final ruleLabel =
        isGroup ? '${_activeGroupName ?? "모임방"} 공동 룰' : '$presetName 리듬';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFFF6A3D).withOpacity(0.10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: const Color(0xFFFF6A3D).withOpacity(0.22),
              ),
            ),
            child: Text(
              ruleLabel,
              style: const TextStyle(
                color: Color(0xFFFFA17D),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$displayFocus',
                style: const TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  fontFamily: 'MavenPro',
                  height: 0.9,
                  letterSpacing: -3,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 8),
                child: Text(
                  '분',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '지금 시작할 집중 시간입니다.',
            style: TextStyle(
              color: Color(0xFF8F8FA3),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF10101C),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '휴식 범위',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$breakMin-$breakMax분',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 34,
                  color: Colors.white.withOpacity(0.07),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '시작 방식',
                          style: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          '바로 시작',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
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
        final goalAchievement = _viewModel.targetStudyTime.inSeconds > 0
            ? (totalStudy.inSeconds /
                _viewModel.targetStudyTime.inSeconds *
                100)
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
              Container(
                margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.03),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: ListTile(
                  dense: true,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.deepPurpleAccent.withOpacity(0.15),
                    ),
                    child: Text(
                      '${(i / 2 + 1).toInt()}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.cyanAccent),
                    ),
                  ),
                  title: Text(
                    'timer_ui.study_session_duration'
                        .tr(args: [_viewModel.formatDuration(studyDuration)]),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  subtitle: Text(
                    'timer_ui.break_session_duration'
                        .tr(args: [_viewModel.formatDuration(breakDuration)]),
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                  ),
                ),
              ),
            );
          }
          return Column(children: tiles);
        }

        return Scaffold(
          backgroundColor: const Color(0xFF0F0F1A),
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF11111D),
                  Color(0xFF0F0F1A),
                  Color(0xFF0B0B13),
                ],
              ),
            ),
            child: SafeArea(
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
                                style: TextStyle(
                                  color: Colors.grey.shade500,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _viewModel.currentStatus == StudyStatus.studying
                                    ? _getPresetLabels()['studyTitle'] as String
                                    : _getPresetLabels()['breakTitle']
                                        as String,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _showDetailedSettings = !_showDetailedSettings;
                            });
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: _showDetailedSettings
                                ? const Color(0xFFFFA17D)
                                : Colors.white70,
                            minimumSize: const Size(48, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: Text(_showDetailedSettings ? '닫기' : '설정'),
                        ),
                        TextButton(
                          onPressed: widget.onMyPage,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white54,
                            minimumSize: const Size(48, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text('기록'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF16162A),
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.07),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                          vertical: 28.0, horizontal: 22.0),
                      child: Column(
                        children: [
                          if (_viewModel.currentPhase == TimerPhase.idle) ...[
                            AnimatedCrossFade(
                              firstChild: _buildSummaryCard(config),
                              secondChild: TimerSettingPanel(
                                viewModel: _viewModel,
                                onPresetSelected: _onPresetSelected,
                                activeGroupId: _activeGroupId,
                                activeGroupTargetMinutes:
                                    _activeGroupTargetMinutes,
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
                            // 원형 그라데이션 게이지 & 내부 애니메이션/시간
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
                                      baseColor: Colors.white.withOpacity(0.05),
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
                                        style: TextStyle(
                                          fontSize: 13,
                                          color:
                                              _getPresetLabels()['themeColor']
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
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _getPresetLabels()[
                                              'themeBreakColor'] as Color,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ] else ...[
                                      Text(
                                        'timer_ui.status_achieved'.tr(),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Colors.yellowAccent,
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
                                        style: const TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white70,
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
                                const Icon(Icons.flag_rounded,
                                    size: 14, color: Colors.cyanAccent),
                                const SizedBox(width: 4),
                                Text(
                                  'timer_ui.goal_achievement_rate'.tr(args: [
                                    goalAchievement.toStringAsFixed(1)
                                  ]),
                                  style: TextStyle(
                                      color: Colors.grey.shade400,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold),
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
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const GameZoneScreen()),
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16162A),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.08),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '휴식 게임',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      '휴식 중에만 짧게 여는 보조 기능입니다.',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 10,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Text(
                                '열기',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    // 집중력 강화 테라피 패널 호출 배너
                    GestureDetector(
                      onTap: () => _showTherapyBottomSheet(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16162A),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.08),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'therapy.title'.tr(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'therapy.breath_tip'.tr(),
                                    style: TextStyle(
                                      color: Colors.grey.shade400,
                                      fontSize: 10,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Text(
                              '열기',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),

                    // 집중 및 휴식 세션 타임라인 보드
                    Text(
                      'timer.timeline_title'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _viewModel.studyAndBreakTime.isEmpty
                        ? Container(
                            padding: const EdgeInsets.symmetric(vertical: 36),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.02),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: Colors.white.withOpacity(0.06)),
                            ),
                            child: Center(
                              child: Text(
                                'timer.no_timeline_session'.tr(),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 12,
                                    height: 1.4),
                              ),
                            ),
                          )
                        : buildStudyBreakPairs(),
                  ],
                ),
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
        colors: progressColors.map((c) => c.withOpacity(0.15)).toList(),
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
  _BreakTimeRouletteWidgetState createState() =>
      _BreakTimeRouletteWidgetState();
}

class _BreakTimeRouletteWidgetState extends State<BreakTimeRouletteWidget> {
  late Timer _timer;
  int _currentDisplayMinutes = 5;
  int _elapsedTicks = 0;
  final int _totalTicks = 15; // 15번 롤링
  final Random _random = Random();
  bool _isFinished = false;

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
          _isFinished ? '🎰 휴식 당첨 완료!' : '🎰 행운의 휴식 추첨 중...',
          style: const TextStyle(
            color: Colors.cyanAccent,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 12),
        AnimatedScale(
          scale: _isFinished ? 1.1 : 1.0,
          duration: const Duration(milliseconds: 300),
          child: Text(
            '$_currentDisplayMinutes ${'common.minute'.tr()}',
            style: const TextStyle(
              fontSize: 54,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              fontFamily: 'MavenPro',
              shadows: [
                Shadow(
                  color: Colors.cyanAccent,
                  blurRadius: 15,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _isFinished ? '이번 세션은 이만큼 쉴 수 있어요!' : '과연 몇 분이 당첨될까요?',
          style: TextStyle(
            color: Colors.grey.shade400,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class TimerSettingPanel extends StatelessWidget {
  final TimerViewModel viewModel;
  final Function(String) onPresetSelected;
  final String? activeGroupId;
  final int? activeGroupTargetMinutes;
  final String? activeGroupName;

  const TimerSettingPanel({
    super.key,
    required this.viewModel,
    required this.onPresetSelected,
    this.activeGroupId,
    this.activeGroupTargetMinutes,
    this.activeGroupName,
  });

  @override
  Widget build(BuildContext context) {
    final config = viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
    final disabled = viewModel.isGroupRuleApplied && activeGroupId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeGroupId != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: viewModel.isGroupRuleApplied
                  ? Colors.cyanAccent.withOpacity(0.06)
                  : Colors.white.withOpacity(0.02),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: viewModel.isGroupRuleApplied
                    ? Colors.cyanAccent.withOpacity(0.2)
                    : Colors.white.withOpacity(0.05),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.group_rounded,
                            color: Colors.cyanAccent, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          '${activeGroupName ?? "모임방"} 공동 룰 적용',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Switch(
                      value: viewModel.isGroupRuleApplied,
                      activeColor: Colors.cyanAccent,
                      activeTrackColor: Colors.cyanAccent.withOpacity(0.3),
                      inactiveThumbColor: Colors.grey,
                      inactiveTrackColor: Colors.white10,
                      onChanged: (val) {
                        viewModel.setGroupRuleApplied(val);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  viewModel.isGroupRuleApplied
                      ? '• 공동 룰 활성화 상태에서는 집중 시간($activeGroupTargetMinutes분)이 강제 설정되며, 완료 시 모임 보스를 타격합니다.'
                      : '• 공동 룰을 해제하면 개인 집중 설정으로 타이머가 작동하며, 세션 완료 시 모임 보스를 타격하지 않습니다.',
                  style: TextStyle(
                      color: viewModel.isGroupRuleApplied
                          ? Colors.cyanAccent.withOpacity(0.8)
                          : Colors.grey.shade400,
                      fontSize: 10,
                      height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        const Text(
          '⏱️ 집중 리듬 선택',
          style: TextStyle(
              color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        // 프리셋 리듬 카드 리스트
        Row(
          children: [
            Expanded(
                child: _buildPresetCard('pomodoro', '🍅 뽀모도로', '25분 / 5분 내외',
                    config.preset, disabled)),
            const SizedBox(width: 8),
            Expanded(
                child: _buildPresetCard('study', '⚡ 일반 몰두', '50분 / 10분 내외',
                    config.preset, disabled)),
            const SizedBox(width: 8),
            Expanded(
                child: _buildPresetCard('hyper', '🔥 초몰두', '90분 / 18분 내외',
                    config.preset, disabled)),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '🎯 집중 시간 설정',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.bold),
            ),
            Text(
              '${disabled ? activeGroupTargetMinutes : config.focusMinutes}분',
              style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 16,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 1축 집중시간 조절 슬라이더
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: Colors.cyanAccent,
            inactiveTrackColor: Colors.white.withOpacity(0.08),
            disabledActiveTrackColor: Colors.cyanAccent.withOpacity(0.2),
            disabledInactiveTrackColor: Colors.white.withOpacity(0.04),
            trackHeight: 6.0,
            thumbColor: Colors.cyanAccent,
            disabledThumbColor: Colors.grey.shade600,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10.0),
            overlayColor: Colors.cyanAccent.withOpacity(0.12),
          ),
          child: Slider(
            value: (disabled
                ? activeGroupTargetMinutes!.toDouble()
                : config.focusMinutes.toDouble()),
            min: 10.0,
            max: 180.0,
            divisions: 34, // 5분 단위 조율 (10, 15, ..., 180)
            onChanged: disabled
                ? null
                : (val) {
                    final focus = val.toInt();
                    final breakMin = (focus * 0.15).round();
                    final breakMax = (focus * 0.25).round();

                    final newConfig = config.copyWith(
                      focusMinutes: focus,
                      breakMin: breakMin,
                      breakMax: breakMax,
                      preset: 'custom',
                    );
                    viewModel.saveSessionConfig(newConfig);
                  },
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            disabled
                ? '모임 설정 시간 기준 자동 비례 휴식 범위'
                : '비례 랜덤 휴식 범위: ${config.breakMin}분 ~ ${config.breakMax}분',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 11),
          ),
        ),
        const SizedBox(height: 18),
        const Divider(color: Colors.white12, height: 1),
        const SizedBox(height: 12),
        // 자동 휴식 시작 여부 토글 스위치
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.autorenew_rounded,
                    color: Colors.cyanAccent, size: 18),
                const SizedBox(width: 8),
                Text(
                  '집중 완료 시 휴식 즉시 시작',
                  style: TextStyle(color: Colors.grey.shade300, fontSize: 12),
                ),
              ],
            ),
            Switch(
              value: config.autoStartBreak,
              activeColor: Colors.cyanAccent,
              activeTrackColor: Colors.cyanAccent.withOpacity(0.3),
              inactiveThumbColor: Colors.grey,
              inactiveTrackColor: Colors.white10,
              onChanged: (val) {
                final newConfig = config.copyWith(autoStartBreak: val);
                viewModel.saveSessionConfig(newConfig);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPresetCard(String presetId, String title, String subtitle,
      String currentPreset, bool disabled) {
    final isSelected = currentPreset == presetId;
    return GestureDetector(
      onTap: disabled ? null : () => onPresetSelected(presetId),
      child: Opacity(
        opacity: disabled ? 0.4 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? Colors.cyanAccent.withOpacity(0.12)
                : Colors.white.withOpacity(0.02),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? Colors.cyanAccent
                  : Colors.white.withOpacity(0.06),
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              Text(
                title,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.grey.shade300,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  color: isSelected
                      ? Colors.cyanAccent.withOpacity(0.8)
                      : Colors.grey.shade500,
                  fontSize: 9,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
