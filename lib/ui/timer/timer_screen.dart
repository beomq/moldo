import 'package:moldo/ui/social/sample_labels.dart';
import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/ui/timer/goal_target_label.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';
import 'package:moldo/ui/timer/widget/meditation_therapy_widget.dart';
import 'package:moldo/ui/widget/sega_badge.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/data/model/weekly_routine.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/notification_permission_flow.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/core/sentry_service.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/group_focus_store.dart';
import 'package:moldo/timer/group_goal_store.dart';
import 'package:moldo/timer/personal_goal_store.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/timer/timer_snapshot.dart';
import 'package:moldo/timer/session_recommendation.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/ui/timer/widget/session_start_sheet.dart';
import 'package:moldo/ui/timer/widget/timer_dial.dart';

class TimerScreen extends StatefulWidget {
  final Function() onMyPage;
  final Function() onGarden;
  final Function(Duration, Duration, Duration, String) onStudyStart;
  final Duration totalStudyTime;
  final Duration minBreakTime;
  final Duration maxBreakTime;
  final String presetType;
  final bool isActive;
  final Function(bool)? onStatusChanged;
  final int openStartSettingsRequest;

  const TimerScreen({
    super.key,
    required this.totalStudyTime,
    required this.minBreakTime,
    required this.maxBreakTime,
    required this.onMyPage,
    required this.onGarden,
    required this.onStudyStart,
    required this.presetType,
    this.isActive = true,
    this.onStatusChanged,
    this.openStartSettingsRequest = 0,
  });

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  late final TimerViewModel _viewModel;
  String get _uid => _viewModel.getUserUid();
  bool get _isCurrent => mounted && _viewModel.isCurrentUser;
  bool _isLastSocialFocusing = false;
  TimerPhase? _lastSocialPhase;
  List<SessionGoal> _sessionGoals = const [];
  SessionStartChoice? _sessionChoice;
  SessionStartPlan? _activeSessionPlan;
  String? _activeSettlementId;
  String? _activeRewardDay;
  bool _isCompletingSession = false;
  TimerSnapshot? _settlingTimer;
  bool _isStartingSession = false;
  bool _isRecoveringSession = true;
  String? _lastSnapshotPhase;
  int _lastSnapshotMinute = -1;
  DateTime? _lastSnapshotDeadline;
  int _snapshotGeneration = 0;
  String _recommendedGoalId = 'default';
  Future<void> _socialStateTail = Future.value();
  Future<void> _syncOutboxTail = Future.value();
  Future<void>? _groupGoalRefresh;
  int _lastHandledWidgetStartSettingsRequest = 0;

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
      if (widget.minBreakTime != Duration.zero ||
          widget.maxBreakTime != Duration.zero) {
        _applyTimerConfig(
          minBreak:
              widget.minBreakTime == Duration.zero ? null : widget.minBreakTime,
          maxBreak:
              widget.maxBreakTime == Duration.zero ? null : widget.maxBreakTime,
          preset: widget.presetType,
        );
      }
    });

    _viewModel.addListener(_onViewModelChange);
    _viewModel.secondTicks.addListener(_onSecondTick);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _recoverInterruptedSession();
        await _refreshGoalState();
      } finally {
        if (mounted) {
          setState(() => _isRecoveringSession = false);
          unawaited(_drainSyncOutboxes());
          _handleWidgetStartSettingsRequest();
        }
      }
    });
  }

  Future<void> _drainSyncOutboxes() async {
    final operation = _syncOutboxTail.then((_) => _drainSyncOutboxesNow());
    _syncOutboxTail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  Future<void> _drainSyncOutboxesNow() async {
    final profileSynced = await _viewModel.drainProfileSyncOutbox();
    if (!profileSynced || !_isCurrent) return;
    await _drainAttendanceOutbox();
    if (!_isCurrent) return;
    await _drainBossAttackOutbox();
    // 다른 멤버가 격파한 보스의 보상도 여기서 받는다.
    if (_isCurrent) await SocialServiceFactory.create().syncGemGrants(_uid);
  }

  /// 모임으로 집중할 때 달성률에 쓸 내 하루 목표. 자유 집중에는 달성률이 없다.
  int? _dailyGoalFor(SessionGoal goal) =>
      goal.type == SessionGoalType.group && goal.targetSeconds > 0
          ? _viewModel.targetGoalSeconds
          : null;

  void _applyActiveGoal(
    SessionGoal goal, {
    required String day,
    required int? dailyGoalSeconds,
  }) {
    _viewModel.applyActiveSessionGoal(
      goal.targetSeconds,
      isOneTime: goal.type == SessionGoalType.direct,
      day: day,
      dailyGoalSeconds: dailyGoalSeconds,
      groupGoal: goal.type == SessionGoalType.group ? goal : null,
    );
  }

  Future<void> _persistActiveSession({bool force = false}) async {
    final plan = _activeSessionPlan;
    final settlementId = _activeSettlementId;
    final rewardDay = _activeRewardDay;
    final generation = _snapshotGeneration;
    if (plan == null || settlementId == null || rewardDay == null) return;
    final phase = _viewModel.currentPhase.name;
    if (phase == TimerPhase.idle.name ||
        (phase == TimerPhase.completed.name && !force)) {
      return;
    }
    final minute = _viewModel.elapsedStudyTime.inMinutes;
    if (!force &&
        _lastSnapshotPhase == phase &&
        _lastSnapshotDeadline == _viewModel.phaseDeadline &&
        _lastSnapshotMinute == minute) {
      return;
    }
    _lastSnapshotPhase = phase;
    _lastSnapshotDeadline = _viewModel.phaseDeadline;
    _lastSnapshotMinute = minute;
    final userId = _uid;
    final snapshot = ActiveSessionSnapshot(
      userId: userId,
      settlementId: settlementId,
      rewardDay: rewardDay,
      timer: _settlingTimer ??
          _viewModel.snapshot(isSettling: _isCompletingSession),
      primaryGoal: plan.primaryGoal,
      targetGroups: plan.targetGroups,
      dailyGoalSeconds: _viewModel.activeSessionDailyGoalSeconds,
    );
    final box = await Hive.openBox('settings_$userId');
    if (_snapshotGeneration != generation ||
        _activeSettlementId != settlementId) {
      return;
    }
    await activeSessionStore.save(
      box,
      snapshot,
    );
  }

  Future<void> _recoverInterruptedSession() async {
    final box = await Hive.openBox('settings_$_uid');
    final snapshot = await activeSessionStore.read(box, userId: _uid);
    if (snapshot == null || !_isCurrent) return;
    await _viewModel.ready;
    if (!_isCurrent) return;
    final decision = decideSessionRecovery(snapshot.timer, now: DateTime.now());
    if (decision.action == RecoveryAction.discardAndClose) {
      _viewModel.clearRecoveredArtifacts();
      await activeSessionStore.clear(
        box,
        settlementId: snapshot.settlementId,
      );
      unawaited(
        _uploadSocialState(
          isFocusing: false,
          timerState: 'idle',
          targetGroupIds: const {},
        ).onError((error, stackTrace) {
          debugPrint('[SessionRecovery] idle 동기화 실패: $error');
        }),
      );
      return;
    }

    final plan = snapshot.plan;
    _activeSessionPlan = plan;
    _activeSettlementId = snapshot.settlementId;
    _activeRewardDay = snapshot.rewardDay;
    _snapshotGeneration++;
    _applyActiveGoal(
      plan.primaryGoal,
      day: snapshot.rewardDay,
      // 이 값을 저장하기 전의 앱에서 시작한 집중은 지금의 하루 목표로 센다.
      dailyGoalSeconds:
          snapshot.dailyGoalSeconds ?? _dailyGoalFor(plan.primaryGoal),
    );
    // 목표를 적용할 때의 타이머는 아직 대기 상태라, 그 뒤부터 모임에 알린다.
    _isLastSocialFocusing = true;
    _lastSocialPhase = null;
    // 모임 시간까지 더하고 꺼진 집중은 이미 끝낸 것이다. 이어 가면 그 시간을 두 번
    // 세므로 남은 정산만 마친다.
    final isSettling =
        groupFocusStore.settled(box).contains(snapshot.settlementId);
    if (decision.action == RecoveryAction.resume && !isSettling) {
      _viewModel.restore(snapshot.timer);
      await _persistActiveSession(force: true);
      return;
    }
    // 복구 중에 다시 꺼져도 처음 끝낸 시각과 정산 표시를 유지한다.
    if (snapshot.timer.isSettling) _settlingTimer = snapshot.timer;
    _viewModel.restoreForSettlement(snapshot.timer, decision.creditedFocus);
    await _completeSession();
  }

  /// 저장된 목표로 바로 준비하고, 모임 목표는 뒤에서 새로 받는다.
  ///
  /// [groupWait]만큼은 새 모임 목록을 기다린다.
  Future<void> _refreshGoalState({Duration groupWait = Duration.zero}) async {
    await _viewModel.loadSettings();
    await _loadSessionChoices();
    if (!_isCurrent) return;
    final refresh = _groupGoalRefresh ??=
        _refreshGroupGoals().whenComplete(() => _groupGoalRefresh = null);
    if (groupWait > Duration.zero) {
      await refresh.timeout(groupWait, onTimeout: () {});
    }
  }

  Future<void> _refreshGroupGoals() async {
    final uid = _uid;
    try {
      final groups = await SocialServiceFactory.create()
          .getMyGroupsStream(uid)
          .first
          .timeout(const Duration(seconds: 8));
      if (!_isCurrent) return;
      final box = await Hive.openBox('settings_$uid');
      final isChanged = await groupGoalStore.write(
        box,
        groups.map(
          (group) => GroupGoal(
            groupId: group.groupId,
            title: sampleLabel(group.groupId, group.groupName),
            targetSeconds: group.targetStudySeconds,
            meetDays: group.meetDays,
          ),
        ),
      );
      if (isChanged) await _loadSessionChoices();
    } on Object catch (error) {
      debugPrint('[SessionGoal] 모임 목표 새로고침 실패: $error');
    }
  }

  Future<void> _loadSessionChoices() async {
    if (!_isCurrent) return;
    final defaultGoalTitle = context.tr('session_start.default_goal');
    final directGoalTitle = context.tr('session_start.direct_goal');
    final uid = _uid;
    final settingsBox = await Hive.openBox('settings_$uid');
    await settingsBox.deleteAll(const [
      'active_group_id',
      'active_group_target_seconds',
      'active_group_target_minutes',
      'active_group_name',
      'is_group_rule_applied',
    ]);
    final defaultSeconds = await personalGoalStore.read(settingsBox);
    final goals = <SessionGoal>[
      SessionGoal(
        id: 'default',
        type: SessionGoalType.defaultGoal,
        title: defaultGoalTitle,
        targetSeconds: defaultSeconds,
      ),
    ];

    final routineBox = await Hive.openBox('weekly_routines_$uid');
    final routineValue = routineBox.get(DateTime.now().weekday);
    if (routineValue is Map) {
      final routine =
          WeeklyRoutine.fromMap(Map<String, dynamic>.from(routineValue));
      if (routine.title.trim().isNotEmpty && routine.targetMinutes >= 15) {
        goals.add(
          SessionGoal(
            id: 'weekly',
            type: SessionGoalType.weeklyPlan,
            title: routine.title,
            targetSeconds: routine.targetMinutes * 60,
          ),
        );
      }
    }

    final groupGoals = groupGoalStore.read(settingsBox);
    goals.addAll(groupGoals.map((goal) => goal.toSessionGoal()));
    goals.add(
      SessionGoal(
        id: 'direct',
        type: SessionGoalType.direct,
        title: directGoalTitle,
        targetSeconds: 30 * 60,
      ),
    );

    SessionStartChoice? savedChoice;
    final saved = settingsBox.get('last_session_start_choice_v1');
    if (saved is Map) {
      try {
        savedChoice = SessionStartChoice.fromMap(saved);
      } on Object {
        savedChoice = null;
      }
    }
    final resolved = SessionStartResolver.resolve(
      goals: goals,
      savedChoice: savedChoice,
    );
    final today = DateTime.now();
    final dayKey = today.toIso8601String().substring(0, 10);
    final todayFocus = await _viewModel.getGoalFocusForDay(dayKey);
    final groupFocus = groupFocusStore.read(settingsBox, dayKey);
    final focusedSecondsByGoal = <String, int>{
      for (final goal in goals)
        goal.id: goal.type == SessionGoalType.group
            ? groupFocus[goal.groupId] ?? 0
            : todayFocus.inSeconds,
    };
    final scheduledGroupIds = groupGoals
        .where((goal) => isMeetDayToday(goal.meetDays, today))
        .map((goal) => goal.groupId)
        .toSet();
    final recentBoundary = today.subtract(const Duration(days: 7));
    final historyBox = await Hive.openBox<StudyData>(uid);
    final recentSessionSeconds = historyBox.values.where((data) {
      final date = DateTime.tryParse(data.date);
      return date != null && !date.isBefore(recentBoundary);
    }).expand((data) sync* {
      for (var index = 0; index < data.studyAndBreakTime.length; index += 2) {
        final seconds = data.studyAndBreakTime[index].inSeconds;
        if (seconds >= 15 * 60) yield seconds;
      }
    }).toList(growable: false);
    final recommendation = recommendSession(
      goals: goals,
      savedGoalId: resolved.selectedGoalId,
      focusedSecondsByGoal: focusedSecondsByGoal,
      scheduledGroupIds: scheduledGroupIds,
      recentSessionSeconds: recentSessionSeconds,
    );
    final recommendedGoal = goals.firstWhere(
      (goal) => goal.id == recommendation.goalId,
      // 추천할 것이 없어도 지난번에 고른 짧은 모임으로 바로 시작하지는 않는다.
      orElse: () => goals.firstWhere(
        (goal) =>
            goal.id == resolved.selectedGoalId &&
            goal.targetSeconds >= RewardEngine.minimumTargetSeconds,
        orElse: () => goals.first,
      ),
    );
    final orderedGoals = recommendation.goalId == null
        ? goals
        : [
            recommendedGoal,
            ...goals.where((goal) => goal.id != recommendedGoal.id),
          ];
    final recommendedChoice = SessionStartChoice(
      selectedGoalId: recommendedGoal.id,
      targetGroupIds: {
        ...resolved.targetGroupIds,
        if (recommendedGoal.groupId case final groupId?) groupId,
      },
    );
    if (!_isCurrent) return;
    unawaited(
      prepareMorningReminder(
        settingsBox,
        goalTitle: recommendedGoal.title,
        focusSeconds: recommendation.focusSeconds,
      ),
    );
    setState(() {
      _sessionGoals = orderedGoals;
      _sessionChoice = recommendedChoice;
      _recommendedGoalId = recommendation.goalId ?? '';
    });
  }

  Future<void> _applyTimerConfig({
    Duration? minBreak,
    Duration? maxBreak,
    String? preset,
  }) async {
    final current =
        _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
    final config = current.copyWith(
      breakMin: minBreak?.inMinutes ?? current.breakMin,
      breakMax: maxBreak?.inMinutes ?? current.breakMax,
      preset: preset ?? current.preset,
    );
    await _viewModel.saveSessionConfig(config);
  }

  void _handleWidgetStartSettingsRequest() {
    final request = widget.openStartSettingsRequest;
    if (request <= _lastHandledWidgetStartSettingsRequest) return;
    _lastHandledWidgetStartSettingsRequest = request;
    if (!mounted ||
        !widget.isActive ||
        _isRecoveringSession ||
        _isStartingSession ||
        _isCompletingSession ||
        _activeSettlementId != null ||
        _viewModel.currentPhase != TimerPhase.idle) {
      return;
    }
    _startStudyWithDialog();
  }

  @override
  void didUpdateWidget(covariant TimerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openStartSettingsRequest != widget.openStartSettingsRequest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleWidgetStartSettingsRequest();
      });
    }
    if (!oldWidget.isActive && widget.isActive) {
      unawaited(_refreshGoalState());
    }
    if (oldWidget.minBreakTime != widget.minBreakTime ||
        oldWidget.maxBreakTime != widget.maxBreakTime) {
      _applyTimerConfig(
        minBreak:
            widget.minBreakTime == Duration.zero ? null : widget.minBreakTime,
        maxBreak:
            widget.maxBreakTime == Duration.zero ? null : widget.maxBreakTime,
        preset: widget.presetType,
      );
    }
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onViewModelChange);
    _viewModel.secondTicks.removeListener(_onSecondTick);
    _viewModel.dispose();
    super.dispose();
  }

  void _onSecondTick() => unawaited(_persistActiveSession());

  void _onViewModelChange() {
    unawaited(_persistActiveSession());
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
      return;
    }

    // 끝내려고 멈춘 것은 알리지 않는다. 곧 정산이 끝난 상태를 보낸다.
    if (!_isLastSocialFocusing || _isCompletingSession) return;
    // 룰렛이 끝나고 실제 휴식이 시작돼야 마감 시각이 정해진다.
    if (_viewModel.currentPhase == TimerPhase.breakReady) return;

    // 모임에는 집중과 휴식, 멈춤을 나눠 알린다. 잠금 중에 저절로 넘어간 단계는
    // 앱이 깨어날 때 반영된다.
    final paused = _viewModel.isPause;
    final resting = _viewModel.currentStatus == StudyStatus.breakTime;
    final phase = paused
        ? TimerPhase.pausedFocus
        : resting
            ? TimerPhase.breaking
            : TimerPhase.focusing;
    if (phase == _lastSocialPhase) return;
    _lastSocialPhase = phase;
    if (paused) {
      // 1.0.14까지의 앱은 모르는 상태도 시작 시각과 길이가 있으면 시계를 돌리므로
      // 멈춘 동안에는 둘을 보내지 않는다.
      unawaited(
        _uploadSocialState(
          isFocusing: false,
          timerState: 'paused',
          targetGroupIds: _activeSessionPlan?.targetGroupIds,
        ),
      );
    } else {
      final clock = _socialClock(resting: resting);
      unawaited(
        _uploadSocialState(
          isFocusing: !resting,
          category: '기타',
          timerState: resting ? 'breaking' : 'focusing',
          targetDurationMinutes: clock.minutes,
          currentSessionStartTime: clock.start,
          targetGroupIds: _activeSessionPlan?.targetGroupIds,
        ),
      );
    }
  }

  // 모임은 정수 분만 받는다. 무작위 휴식이나 짧은 집중도 같은 시각에
  // 끝나도록 분은 올리고, 실제 마감에서 그만큼 거슬러 시작 시각을 정한다.
  ({int minutes, DateTime start}) _socialClock({required bool resting}) {
    final total =
        resting ? _viewModel.currentBreakDuration : _viewModel.targetStudyTime;
    final shared = Duration(minutes: (total.inSeconds + 59) ~/ 60);
    return (
      minutes: shared.inMinutes,
      start: _viewModel.phaseDeadline!.subtract(shared),
    );
  }

  Future<void> _uploadSocialState({
    required bool isFocusing,
    String? category,
    String? focusSubject,
    String? statusMessage,
    String timerState = 'idle',
    int targetDurationMinutes = 0,
    DateTime? currentSessionStartTime,
    Set<String>? targetGroupIds,
  }) {
    final operation = _socialStateTail.then(
      (_) => _uploadSocialStateNow(
        isFocusing: isFocusing,
        category: category,
        focusSubject: focusSubject,
        statusMessage: statusMessage,
        timerState: timerState,
        targetDurationMinutes: targetDurationMinutes,
        currentSessionStartTime: currentSessionStartTime,
        targetGroupIds: targetGroupIds,
      ),
    );
    _socialStateTail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  Future<void> _uploadSocialStateNow({
    required bool isFocusing,
    String? category,
    String? focusSubject,
    String? statusMessage,
    String timerState = 'idle',
    int targetDurationMinutes = 0,
    DateTime? currentSessionStartTime,
    Set<String>? targetGroupIds,
  }) async {
    if (!_isCurrent) return;
    final resolvedFocusSubject =
        focusSubject ?? _activeSessionPlan?.primaryGoal.title ?? '';
    final resolvedStatusMessage = statusMessage ??
        context.tr(switch (timerState) {
          'focusing' => 'session_start.focusing',
          'paused' => 'session_start.paused',
          _ => 'session_start.resting',
        });
    final uid = _uid;

    // 같은 날의 목표·자유 집중을 모두 합친 뒤 분으로 바꾼다. 달력 날짜를 써서
    // 일광 절약 시간이 바뀌어도 최근 7일에 같은 날이 두 번 들어가지 않게 한다.
    final now = DateTime.now();
    final focusByDay = {
      for (var ago = 6; ago >= 0; ago--)
        _viewModel.formatDate(DateTime(now.year, now.month, now.day - ago)):
            Duration.zero,
    };
    for (final record in UserSession.studies.values) {
      final total = focusByDay[record.date];
      if (total == null) continue;
      final focused = tryParseStudyDuration(record.totalStudyTime);
      if (focused == null || focused.isNegative) continue;
      focusByDay[record.date] = total + focused;
    }
    final weeklyFocusMinutes = [
      for (final day in focusByDay.values) day.inMinutes,
    ];
    final weeklyGardenData = [
      for (final minutes in weeklyFocusMinutes) (minutes ~/ 30).clamp(0, 4),
    ];
    final todayKey = focusByDay.keys.last;
    final settingsBox = await Hive.openBox('settings_$uid');
    if (!_isCurrent) return;
    final nickname = settingsBox.get(
      'nickname',
      defaultValue: currentUserDisplayName,
    ) as String;
    final avatarLevel = settingsBox.get('garden_level', defaultValue: 1) as int;
    final equippedAvatar = AvatarShopRepository().readEquipped(settingsBox);
    final groupFocusSeconds = groupFocusStore.read(settingsBox, todayKey);

    final myStatus = MateStatus(
      uid: uid,
      nickname: nickname,
      profileUrl: null,
      focusSubject: isFocusing ? resolvedFocusSubject : '',
      statusMessage: resolvedStatusMessage,
      category: category ?? '기타',
      isFocusing: isFocusing,
      startTime: DateTime.now(),
      todayFocusMinutes: weeklyFocusMinutes.last,
      weeklyGardenData: weeklyGardenData,
      weeklyFocusMinutes: weeklyFocusMinutes,
      reactionCount: 0,
      avatarLevel: avatarLevel,
      equippedAvatar: equippedAvatar,
      timerState: timerState,
      targetDurationMinutes: targetDurationMinutes,
      currentSessionStartTime: currentSessionStartTime,
      targetGroupIds: targetGroupIds?.toList(growable: false),
      groupFocusSeconds: groupFocusSeconds,
      groupFocusDate: todayKey,
    );

    final service = SocialServiceFactory.create();

    try {
      await service.updateMyStatus(myStatus);
    } on Object catch (error) {
      debugPrint('[Social] 상태 전송 실패: $error');
    }
  }

  Future<Map<String, int>> _recordGroupFocus(
    Set<String> groupIds,
    Duration focused,
    String settlementId,
    String rewardDay,
  ) async {
    final box = await Hive.openBox('settings_$_uid');
    final totals = groupFocusStore.read(box, rewardDay);
    final processed = groupFocusStore.settled(box);
    if (!processed.add(settlementId)) return totals;
    for (final groupId in groupIds) {
      totals[groupId] = (totals[groupId] ?? 0) + focused.inSeconds;
    }
    await box.putAll({
      GroupFocusStore.keyFor(rewardDay): totals,
      GroupFocusStore.settlementsKey: processed
          .toList(growable: false)
          .skip(max(0, processed.length - 500))
          .toList(growable: false),
    });
    return totals;
  }

  Future<void> _syncAttendance(
    Iterable<String> groupIds,
    String settlementId,
    String attendanceDay, {
    bool defer = true,
  }) async {
    final pending = groupIds.toSet();
    if (pending.isEmpty) return;
    final box = await Hive.openBox('settings_$_uid');
    final key = 'attendance_outbox_v1_$settlementId';
    await box.put(key, {
      'groupIds': pending.toList(growable: false),
      'attendanceDay': attendanceDay,
    });
    if (defer) {
      unawaited(_drainSyncOutboxes());
      return;
    }
    if (!await _viewModel.drainProfileSyncOutbox()) return;
    final service = SocialServiceFactory.create();
    for (final groupId in pending.toList()) {
      if (!_isCurrent) return;
      try {
        await service.checkInGroup(
          groupId,
          _uid,
          isLate: false,
          attendanceDay: attendanceDay,
        );
        if (!_isCurrent) return;
        pending.remove(groupId);
        await box.put(key, {
          'groupIds': pending.toList(growable: false),
          'attendanceDay': attendanceDay,
        });
      } on Object catch (error) {
        debugPrint('[Attendance] 동기화 보류: $error');
        if (error is SocialException && error.isPermanent) {
          pending.remove(groupId);
        }
      }
    }
    if (pending.isEmpty) {
      await box.delete(key);
    }
  }

  Future<void> _drainAttendanceOutbox() async {
    final box = await Hive.openBox('settings_$_uid');
    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith('attendance_outbox_v1_'))
        .toList(growable: false);
    for (final key in keys) {
      if (!_isCurrent) return;
      final raw = box.get(key);
      if (raw is! Map) continue;
      final payload = Map<dynamic, dynamic>.from(raw);
      await _syncAttendance(
        List<String>.from(payload['groupIds'] as Iterable),
        key.substring('attendance_outbox_v1_'.length),
        payload['attendanceDay'] as String,
        defer: false,
      );
    }
  }

  Future<void> _queueBossAttacks({
    required Box<dynamic> box,
    required String settlementId,
    required Iterable<String> groupIds,
    required int damage,
  }) async {
    final groups = groupIds.toSet();
    if (groups.isEmpty) return;
    await box.put('boss_attack_outbox_v1_$settlementId', {
      'groupIds': groups.toList(growable: false),
      'damage': damage,
    });
    unawaited(_drainSyncOutboxes());
  }

  Future<void> _drainBossAttackOutbox() async {
    final box = await Hive.openBox('settings_$_uid');
    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith('boss_attack_outbox_v1_'))
        .toList(growable: false);
    final service = SocialServiceFactory.create();
    for (final key in keys) {
      final raw = box.get(key);
      if (raw is! Map) continue;
      final payload = Map<dynamic, dynamic>.from(raw);
      final settlementId = key.substring('boss_attack_outbox_v1_'.length);
      final pending = Set<String>.from(payload['groupIds'] as Iterable);
      for (final groupId in pending.toList()) {
        if (!_isCurrent) return;
        try {
          await service.attackBoss(
            groupId,
            payload['damage'] as int,
            _uid,
            settlementId: settlementId,
          );
          if (!_isCurrent) return;
          pending.remove(groupId);
          await box.put(key, {
            'groupIds': pending.toList(growable: false),
            'damage': payload['damage'],
          });
        } on Object catch (error) {
          debugPrint('[BossOutbox] $groupId 동기화 보류: $error');
          if (error is SocialException && error.isPermanent) {
            pending.remove(groupId);
          }
        }
      }
      if (pending.isEmpty) {
        await box.delete(key);
      }
    }
  }

  void _showSessionOutcomeDialog({
    required Duration focused,
    required RewardSettlementResult reward,
    required List<SessionGoalOutcome> outcomes,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.9),
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: SegaDialog(
          kicker: context.tr('session_result.kicker'),
          title: context.tr(
            'session_result.title',
            args: [focusDurationLabel(focused.inSeconds)],
          ),
          showCloseButton: false,
          body: SizedBox(
            width: MediaQuery.sizeOf(context).width * 0.82,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: SegaSpacing.sm,
                  runSpacing: SegaSpacing.sm,
                  children: [
                    _RewardChip(
                      label: '+${reward.earnedExp}',
                      caption: 'EXP',
                    ),
                    _RewardChip(
                      label: '+${reward.earnedGems}',
                      caption: 'focus_ui.gems'.tr(),
                    ),
                    _RewardChip(
                      label: '+${reward.earnedFocusPoints}',
                      caption: 'focus_ui.points'.tr(),
                    ),
                  ],
                ),
                const SizedBox(height: SegaSpacing.md),
                for (final outcome in outcomes) ...[
                  _SessionOutcomeRow(outcome: outcome),
                  const SizedBox(height: SegaSpacing.sm),
                ],
              ],
            ),
          ),
          actions: [
            SegaButton(
              label: context.tr('common.confirm'),
              variant: SegaButtonVariant.brand,
              onPressed: () {
                Navigator.pop(context);
                _viewModel.clearActiveSessionGoal();
                setState(() {
                  _activeSessionPlan = null;
                  _activeSettlementId = null;
                  _activeRewardDay = null;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<SessionStartResult?> _chooseSession() async {
    try {
      // 모임을 고르는 화면이라 새 목록을 잠깐 기다린다.
      await _refreshGoalState(groupWait: const Duration(seconds: 1));
      // 마지막에 정한 집중 시간을 다 읽기 전에 기본값으로 열지 않는다.
      await _viewModel.ready;
    } on Object catch (error, stackTrace) {
      unawaited(SentryService.captureException(error, stackTrace: stackTrace));
      if (!mounted) return null;
      AppToast.show(
        context,
        'focus_ui.load_failed'.tr(),
        type: AppToastType.error,
        action: (
          label: 'focus_ui.retry'.tr(),
          onPressed: () {
            if (mounted && _viewModel.currentPhase == TimerPhase.idle) {
              _startStudyWithDialog();
            }
          },
        ),
      );
      return null;
    }
    if (!mounted || _sessionGoals.isEmpty || _sessionChoice == null) {
      return null;
    }

    return showDialog<SessionStartResult>(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.8),
      builder: (_) => SessionStartSheet(
        goals: _sessionGoals,
        initialChoice: _sessionChoice!,
        initialConfig:
            _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig(),
        recommendedGoalId: _recommendedGoalId,
      ),
    );
  }

  Future<void> _startStudyWithDialog() async {
    if (_isStartingSession ||
        _isCompletingSession ||
        _activeSettlementId != null ||
        _viewModel.currentPhase != TimerPhase.idle) {
      return;
    }
    _isStartingSession = true;
    try {
      final result = await _chooseSession();
      if (result == null || !mounted) return;
      final choice = SessionStartResolver.resolve(
        goals: result.goals,
        savedChoice: result.choice,
      );
      final plan = SessionStartResolver.buildPlan(
        goals: result.goals,
        choice: choice,
      );
      await _viewModel.saveSessionConfig(result.config);
      if (choice.shouldPersist) {
        final box = await Hive.openBox('settings_$_uid');
        await box.put('last_session_start_choice_v1', choice.toMap());
      }
      final rememberedChoice = rememberedChoiceAfterSession(
        previous: _sessionChoice,
        current: choice,
      );
      if (!mounted) return;
      setState(() {
        if (choice.shouldPersist) {
          _sessionGoals = result.goals;
          _sessionChoice = rememberedChoice;
        }
      });
      await _startStudySession(plan, startLockHeld: true);
    } finally {
      _isStartingSession = false;
    }
  }

  Future<void> _prepareNotificationPermission() async {
    final manager = NotificationManager();
    final isGranted = await manager.areNotificationsEnabled();
    final box = await Hive.openBox('settings_$_uid');
    final isAppEnabled =
        box.get('realtime_notification_enabled', defaultValue: true) as bool;
    final hasPrompted = box.get('notification_permission_prompted',
        defaultValue: false) as bool;
    final canAlarmExactly = await manager.canScheduleExactAlarms();
    final hasWarnedLateAlarm =
        box.get('late_alarm_warned', defaultValue: false) as bool;
    final action = notificationPermissionAction(
      hasPrompted: hasPrompted,
      isGranted: isGranted,
      isAppEnabled: isAppEnabled,
      shouldWarnLateAlarm: !canAlarmExactly && !hasWarnedLateAlarm,
    );

    if (!mounted) return;
    if (action == NotificationPermissionAction.proceed) {
      await _warnIfAlarmRejected(manager);
      return;
    }

    if (action == NotificationPermissionAction.warnAppDisabled) {
      AppToast.show(
        context,
        'focus_ui.live_off'.tr(),
        type: AppToastType.info,
      );
      return;
    }

    if (action == NotificationPermissionAction.warnSystemDisabled) {
      AppToast.show(
        context,
        'focus_ui.alerts_off'.tr(),
        type: AppToastType.info,
      );
      return;
    }

    if (action == NotificationPermissionAction.warnLateAlarm) {
      await _warnLateAlarm(box);
      return;
    }

    final shouldEnable = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => SegaDialog(
            kicker: 'focus_ui.alert_name'.tr(),
            title: 'focus_ui.alert_title'.tr(),
            body: Text(
              canAlarmExactly
                  ? 'focus_ui.alerts_body'.tr()
                  : 'focus_ui.alarm_body'.tr(),
            ),
            actions: [
              SegaButton(
                label: 'focus_ui.skip_alert'.tr(),
                variant: SegaButtonVariant.ghost,
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
              SegaButton(
                label: 'focus_ui.enable_alert'.tr(),
                variant: SegaButtonVariant.brand,
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ],
          ),
        ) ??
        false;
    await box.put('notification_permission_prompted', true);
    if (!shouldEnable) {
      return;
    }

    final granted = await manager.requestPermissions();
    if (!mounted) return;
    if (!granted) {
      AppToast.show(
        context,
        'focus_ui.alerts_off'.tr(),
        type: AppToastType.info,
      );
      return;
    }
    // 권한을 받기 전에 예약한 아침 알림은 iOS가 버리므로 다시 예약한다.
    unawaited(_loadSessionChoices());
    unawaited(refreshGroupNotices());
    if (!await manager.canScheduleExactAlarms()) await _warnLateAlarm(box);
    await _warnIfAlarmRejected(manager);
  }

  Future<void> _warnIfAlarmRejected(NotificationManager manager) async {
    if (await manager.acceptsScheduledAlarms()) return;
    unawaited(
      SentryService.captureException(
        StateError('iOS가 알림 예약을 받지 않음'),
      ),
    );
    if (!mounted) return;
    AppToast.show(
      context,
      'focus_ui.alert_error'.tr(),
      type: AppToastType.error,
    );
  }

  /// 시작할 때마다 방해하지 않도록 한 번만 알린다.
  Future<void> _warnLateAlarm(Box<dynamic> box) async {
    await box.put('late_alarm_warned', true);
    if (!mounted) return;
    AppToast.show(
      context,
      'focus_ui.alert_late'.tr(),
      type: AppToastType.info,
    );
  }

  Future<void> _startStudySession(
    SessionStartPlan plan, {
    bool startLockHeld = false,
  }) async {
    if ((!startLockHeld && _isStartingSession) ||
        (startLockHeld && !_isStartingSession) ||
        _isCompletingSession ||
        _activeSettlementId != null ||
        _viewModel.currentPhase != TimerPhase.idle) {
      return;
    }
    if (!startLockHeld) _isStartingSession = true;
    try {
      await _prepareNotificationPermission();
      if (!_isCurrent ||
          _activeSettlementId != null ||
          _viewModel.currentPhase != TimerPhase.idle) {
        return;
      }
      _activeSessionPlan = plan;
      _snapshotGeneration++;
      _activeSettlementId = '${_uid}_${DateTime.now().microsecondsSinceEpoch}';
      final startDay = DateTime.now().toIso8601String().substring(0, 10);
      _activeRewardDay = startDay;
      _applyActiveGoal(
        plan.primaryGoal,
        day: startDay,
        dailyGoalSeconds: _dailyGoalFor(plan.primaryGoal),
      );
      _isLastSocialFocusing = true;
      _lastSocialPhase = TimerPhase.focusing;
      _viewModel.startStudy();
      final clock = _socialClock(resting: false);
      await _persistActiveSession(force: true);
      await _viewModel.rememberGoalForDay(startDay);
      unawaited(
        _uploadSocialState(
          isFocusing: true,
          category: '기타',
          focusSubject: plan.primaryGoal.title,
          statusMessage: plan.primaryGoal.targetSeconds > 0
              ? 'focus_ui.working_toward'.tr(
                  args: [focusDurationLabel(plan.primaryGoal.targetSeconds)])
              : null,
          timerState: 'focusing',
          targetDurationMinutes: clock.minutes,
          currentSessionStartTime: clock.start,
          targetGroupIds: plan.targetGroupIds,
        ).onError((error, stackTrace) {
          debugPrint('[SessionStart] 소셜 상태 동기화 실패: $error');
        }),
      );
    } finally {
      if (!startLockHeld) _isStartingSession = false;
    }
  }

  Future<void> _quickStartStudy() async {
    await _refreshGoalState();
    if (!mounted || _sessionGoals.isEmpty || _sessionChoice == null) return;
    final plan = SessionStartResolver.buildPlan(
      goals: _sessionGoals,
      choice: _sessionChoice!,
    );
    await _startStudySession(plan);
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
      onConfirm: () => unawaited(_resetActiveSession()),
    );
  }

  Future<void> _resetActiveSession({
    bool duringCompletion = false,
  }) async {
    if (_isCompletingSession && !duringCompletion) return;
    final settlementId = _activeSettlementId;
    _snapshotGeneration++;
    _activeSessionPlan = null;
    _activeSettlementId = null;
    _activeRewardDay = null;
    _viewModel.reset();
    if (settlementId != null) {
      final box = await Hive.openBox('settings_$_uid');
      await activeSessionStore.clear(box, settlementId: settlementId);
    }
    if (!mounted) return;
    setState(() {});
  }

  // 집중/휴식 중 '중단' → 휴식(또는 집중 재개) vs 저장 후 종료를 선택받는다.
  void _showInterruptDialog(BuildContext context, TimerPhase phase) {
    if (_viewModel.currentPhase != phase || _isCompletingSession) return;
    final bool isBreakPhase =
        phase == TimerPhase.breaking || phase == TimerPhase.pausedBreak;
    final String title =
        isBreakPhase ? 'focus_ui.stop_break'.tr() : 'focus_ui.stop_focus'.tr();
    final String continueText =
        isBreakPhase ? 'focus_ui.back'.tr() : 'focus_ui.take_break'.tr();
    final SegaButtonVariant continueVariant =
        isBreakPhase ? SegaButtonVariant.warning : SegaButtonVariant.secondary;

    final navigator = Navigator.of(context, rootNavigator: true);
    late final DialogRoute<void> dialog;
    // 끝나는 순간과 겹쳐 늦게 온 누름은 버린다.
    bool dismiss() {
      if (!dialog.isCurrent) return false;
      navigator.pop();
      return true;
    }

    dialog = DialogRoute<void>(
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
              'focus_ui.save_notice'.tr(),
              textAlign: TextAlign.center,
              style: SegaTextStyles.bodySmall.copyWith(color: _c.bodySubtle),
            ),
            const SizedBox(height: 24),
            SegaButton(
              label: continueText,
              variant: continueVariant,
              fullWidth: true,
              onPressed: () {
                if (!dismiss()) return;
                if (isBreakPhase) {
                  _viewModel.startStudy();
                } else {
                  _viewModel.startBreakTime();
                }
              },
            ),
            const SizedBox(height: 10),
            SegaButton(
              label: 'focus_ui.stop_timer'.tr(),
              variant: SegaButtonVariant.danger,
              fullWidth: true,
              onPressed: () {
                if (dismiss()) _completeSession();
              },
            ),
            const SizedBox(height: 4),
            SegaButton(
              label: isBreakPhase
                  ? 'focus_ui.keep_rest'.tr()
                  : 'focus_ui.keep_focus'.tr(),
              variant: SegaButtonVariant.ghost,
              size: SegaButtonSize.sm,
              fullWidth: true,
              onPressed: dismiss,
            ),
          ],
        ),
      ),
    );

    // 창을 열어 둔 사이 집중이나 휴식이 끝나면, 지난 단계를 묻는 창을 닫는다.
    void closeExpired() {
      if (dialog.isActive && _viewModel.currentPhase != phase) {
        navigator.removeRoute(dialog);
      }
    }

    _viewModel.addListener(closeExpired);
    navigator
        .push(dialog)
        .whenComplete(() => _viewModel.removeListener(closeExpired));
  }

  void _showTherapyBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return const MeditationTherapyWidget();
      },
    );
  }

  Future<void> _completeSession() async {
    if (_isCompletingSession || !_isCurrent) return;
    _isCompletingSession = true;
    try {
      _viewModel.pause();
      final sessionFocused =
          _viewModel.getTotalStudyTime() + _viewModel.elapsedStudyTime;
      if (!isRecordableSession(sessionFocused)) {
        await _resetActiveSession(duringCompletion: true);
        if (mounted) {
          AppToast.show(
            context,
            'focus_ui.minimum'.tr(),
            type: AppToastType.info,
          );
        }
        return;
      }
      final activePlan = _activeSessionPlan;
      final settlementId = _activeSettlementId ??
          '${_uid}_${DateTime.now().microsecondsSinceEpoch}';
      final completionGeneration = _snapshotGeneration;
      final rewardDay =
          _activeRewardDay ?? DateTime.now().toIso8601String().substring(0, 10);
      bool canComplete() =>
          _isCurrent &&
          _activeSettlementId == settlementId &&
          _snapshotGeneration == completionGeneration;
      if (!canComplete()) return;
      // 정산하다 꺼지면 다시 열었을 때의 시계가 아니라 지금 끝난 시간으로 마친다.
      await _persistActiveSession(force: true);
      final savedToday = await _viewModel.getGoalFocusForDay(rewardDay);
      if (!canComplete()) return;
      final todayFocused = savedToday + sessionFocused;
      final groupFocusTotals = await _recordGroupFocus(
        activePlan?.targetGroupIds ?? const {},
        sessionFocused,
        settlementId,
        rewardDay,
      );
      if (!canComplete()) return;
      final rewardGoals = (activePlan?.resultGoals ?? const <SessionGoal>[])
          .map(
            (goal) => GoalRewardInput(
              identity: goal.id,
              targetSeconds: goal.targetSeconds,
              focusedSeconds: focusedDurationForGoal(
                goal: goal,
                todayFocused: todayFocused,
                sessionFocused: sessionFocused,
                groupFocusSeconds: groupFocusTotals,
              ).inSeconds,
              attendanceGroupId: goal.groupId,
              label: goal.title,
            ),
          )
          .toList(growable: false);
      _isLastSocialFocusing = false;
      final reward = await _viewModel.finishSession(
        settlementId: settlementId,
        rewardDay: rewardDay,
        goals: rewardGoals,
      );
      if (reward == null || !canComplete()) return;
      await _syncAttendance(
        reward.newAttendanceGroupIds,
        settlementId,
        rewardDay,
      );
      final settingsBox = await Hive.openBox('settings_$_uid');
      if (!canComplete()) return;
      await _queueBossAttacks(
        box: settingsBox,
        settlementId: settlementId,
        // 격파하면 젬이 나오므로 젬이 없는 모임은 공격하지 않는다.
        groupIds: (activePlan?.targetGroups ?? const <SessionGoal>[])
            .where(
              (goal) => goal.targetSeconds >= RewardEngine.minimumTargetSeconds,
            )
            .map((goal) => goal.groupId)
            .whereType<String>(),
        damage: sessionFocused.inMinutes,
      );
      if (!canComplete()) return;
      await activeSessionStore.clear(
        settingsBox,
        settlementId: settlementId,
      );
      _activeSessionPlan = null;
      _activeSettlementId = null;
      _activeRewardDay = null;
      _snapshotGeneration++;
      final outcomes = (activePlan?.resultGoals ?? const <SessionGoal>[])
          .map(
            (goal) => calculateSessionOutcomes(
              focused: focusedDurationForGoal(
                goal: goal,
                todayFocused: todayFocused,
                sessionFocused: sessionFocused,
                groupFocusSeconds: groupFocusTotals,
              ),
              goals: [goal],
            ).single,
          )
          .toList(growable: false);

      if (_isCurrent) {
        _showSessionOutcomeDialog(
          focused: sessionFocused,
          reward: reward,
          outcomes: outcomes,
        );
      }
      unawaited(
        _uploadSocialState(
          isFocusing: false,
          timerState: 'idle',
          targetGroupIds: const {},
        ).onError((error, stackTrace) {
          debugPrint('[SessionComplete] 소셜 상태 동기화 실패: $error');
        }),
      );
    } finally {
      _settlingTimer = null;
      _isCompletingSession = false;
    }
  }

  Widget _buildActionButtons(TimerPhase phase) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    String primaryText = 'session_start.start'.tr();
    VoidCallback? primaryAction;
    SegaButtonVariant primaryVariant = SegaButtonVariant.brand;

    late String secondaryText;
    late VoidCallback secondaryAction;
    late SegaButtonVariant secondaryVariant;

    switch (phase) {
      case TimerPhase.idle:
        primaryText = 'focus_ui.quick'.tr();
        primaryAction = () => _quickStartStudy();
        primaryVariant = SegaButtonVariant.brand;
        secondaryText = 'focus_ui.choose'.tr();
        secondaryAction = () => _startStudyWithDialog();
        secondaryVariant =
            isLight ? SegaButtonVariant.brand : SegaButtonVariant.dark;
        break;

      case TimerPhase.focusing:
        primaryText = 'session_start.paused'.tr();
        primaryAction = () => _viewModel.pause();
        primaryVariant = SegaButtonVariant.warning;

        secondaryText = 'focus_ui.interrupt'.tr();
        secondaryAction = () => _showInterruptDialog(context, phase);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.pausedFocus:
        primaryText = 'focus_ui.resume'.tr();
        primaryAction = () => _viewModel.resume();
        primaryVariant = SegaButtonVariant.brand;

        secondaryText = 'focus_ui.interrupt'.tr();
        secondaryAction = () => _showInterruptDialog(context, phase);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.breakReady:
        primaryText = 'timer.break_start'.tr();
        primaryAction = () => _viewModel.startBreakTime();
        primaryVariant = SegaButtonVariant.secondary;

        secondaryText = 'focus_ui.interrupt'.tr();
        secondaryAction = () => _showInterruptDialog(context, phase);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.breaking:
        primaryText = 'session_start.paused'.tr();
        primaryAction = () => _viewModel.pause();
        primaryVariant = SegaButtonVariant.warning;

        secondaryText = 'focus_ui.interrupt'.tr();
        secondaryAction = () => _showInterruptDialog(context, phase);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.pausedBreak:
        primaryText = 'focus_ui.resume_break'.tr();
        primaryAction = () => _viewModel.resume();
        primaryVariant = SegaButtonVariant.secondary;

        secondaryText = 'focus_ui.interrupt'.tr();
        secondaryAction = () => _showInterruptDialog(context, phase);
        secondaryVariant = SegaButtonVariant.dark;
        break;

      case TimerPhase.completed:
        primaryText = 'session_result.kicker'.tr();
        primaryAction = _completeSession;
        primaryVariant = SegaButtonVariant.brand;

        secondaryText = 'timer_ui.reset_btn'.tr();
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
            label: 'focus_ui.reset'.tr(),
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
    final displayFocus = config.focusMinutes;

    final breakMin = config.breakMin;
    final breakMax = config.breakMax;

    String presetName = 'focus_ui.regular'.tr();
    if (config.preset == 'pomodoro') presetName = 'focus_ui.pomodoro'.tr();
    if (config.preset == 'study') presetName = 'focus_ui.regular'.tr();
    if (config.preset == 'hyper') presetName = 'focus_ui.hyper'.tr();
    if (config.preset == 'custom') presetName = 'focus_ui.custom'.tr();

    SessionGoal? selectedGoal;
    for (final goal in _sessionGoals) {
      if (goal.id == _sessionChoice?.selectedGoalId) {
        selectedGoal = goal;
        break;
      }
    }
    final ruleLabel = selectedGoal == null
        ? 'focus_ui.coach'.tr(args: [presetName.toString()])
        : '${goalTitle(selectedGoal)} · ${goalTargetLabel(selectedGoal.targetSeconds)}';
    final targetGroupNames = _sessionGoals
        .where((goal) =>
            goal.groupId != null &&
            (_sessionChoice?.targetGroupIds.contains(goal.groupId) ?? false))
        .map(goalTitle)
        .toList(growable: false);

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
          if (targetGroupNames.isNotEmpty) ...[
            const SizedBox(height: SegaSpacing.xs),
            Text(
              context.tr(
                'session_start.sharing_with',
                args: [targetGroupNames.join(' · ')],
              ),
              style: SegaTextStyles.caption.copyWith(color: _c.bodySubtle),
            ),
          ],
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
                  'common.minute'.tr(),
                  style: SegaTextStyles.h5.copyWith(
                    color: _c.body,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'focus_ui.level_hint'.tr(),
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
                        'focus_ui.daily'.tr(),
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.bodySubtle,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        goalTargetLabel(_viewModel.progressGoalSeconds),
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
                        'focus_ui.random'.tr(),
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.bodySubtle,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'focus_ui.range'.tr(
                            args: [breakMin.toString(), breakMax.toString()]),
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

  Widget _buildDial() {
    final labels = _getPresetLabels();
    final (title, color) = switch (_viewModel.currentPhase) {
      TimerPhase.focusing || TimerPhase.pausedFocus => (
          labels['studyTitle'] as String,
          labels['themeColor'] as Color
        ),
      TimerPhase.breaking || TimerPhase.pausedBreak => (
          labels['breakTitle'] as String,
          labels['themeBreakColor'] as Color
        ),
      _ => ('timer_ui.status_achieved'.tr(), _c.warning),
    };
    final isBreak = _viewModel.currentPhase == TimerPhase.breaking ||
        _viewModel.currentPhase == TimerPhase.pausedBreak;
    return TimerDial(
      viewModel: _viewModel,
      statusLabel: title,
      statusColor: color,
      progressColors: labels[isBreak ? 'breakColors' : 'colors'] as List<Color>,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isRecoveringSession) {
      return AppScaffold(
        title: context.tr('timer.today_title'),
        body: Center(
          child: CircularProgressIndicator(color: _c.brand),
        ),
      );
    }
    return ListenableBuilder(
      listenable: _viewModel,
      builder: (context, _) {
        final config =
            _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig();
        // 공부 시간이 다 되어 세션이 최종 종료되면 단일 결과 화면을 연다.
        if (_viewModel.currentPhase == TimerPhase.completed &&
            _viewModel.hasFinishedTriggered) {
          _viewModel.hasFinishedTriggered = false; // 플래그를 즉시 소비하여 다중 호출 차단
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _completeSession();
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

        return AppScaffold(
          title: context.tr('timer.today_title'),
          body: AppPageBody(
            primary: [
              SegaCard(
                backgroundColor: _c.neutralPrimaryMedium,
                padding: const EdgeInsets.symmetric(
                    vertical: 28.0, horizontal: 22.0),
                child: Column(
                  children: [
                    if (_viewModel.currentPhase == TimerPhase.idle) ...[
                      _buildSummaryCard(config),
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
                    ] else
                      _buildDial(),
                  ],
                ),
              ),
              _buildActionButtons(_viewModel.currentPhase),
            ],
            secondary: [
              // [NEW] 뇌 휴식 게임 포털 배너 (휴식 중일 때만 노출)
              if (_viewModel.currentPhase == TimerPhase.breaking ||
                  _viewModel.currentPhase == TimerPhase.pausedBreak) ...[
                SegaCard(
                  backgroundColor: _c.neutralPrimaryMedium,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
                              'focus_ui.games'.tr(),
                              style: SegaTextStyles.bodySmall.copyWith(
                                color: _c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'focus_ui.games_hint'.tr(),
                              style: SegaTextStyles.caption.copyWith(
                                color: _c.bodySubtle,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'focus_ui.open'.tr(),
                        style: SegaTextStyles.caption.copyWith(
                          color: _c.bodySubtle,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // 집중력 강화 테라피 패널 호출 배너
              SegaCard(
                backgroundColor: _c.neutralPrimaryMedium,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
                    const SizedBox(width: 12),
                    Text(
                      'focus_ui.open'.tr(),
                      style: SegaTextStyles.caption.copyWith(
                        color: _c.bodySubtle,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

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
        );
      },
    );
  }
}

class _SessionOutcomeRow extends StatelessWidget {
  const _SessionOutcomeRow({required this.outcome});

  final SessionGoalOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final hasTarget = outcome.goal.targetSeconds > 0;
    // 목표가 없으면 집중한 시간이 모두 overtime이다.
    final detail = !hasTarget
        ? focusDurationLabel(outcome.overtime.inSeconds)
        : outcome.overtime > Duration.zero
            ? '+${focusDurationLabel(outcome.overtime.inSeconds)}'
            : outcome.isAchieved
                ? context.tr('session_result.achieved')
                : context.tr(
                    'session_result.remaining',
                    args: [focusDurationLabel(outcome.remaining.inSeconds)],
                  );
    return SegaCard(
      backgroundColor: c.neutralPrimaryMedium,
      padding: const EdgeInsets.all(SegaSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  goalTitle(outcome.goal),
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (hasTarget)
                Text(
                  '${outcome.progressPercent}%',
                  style: SegaTextStyles.caption.copyWith(color: c.brand),
                ),
            ],
          ),
          if (hasTarget) ...[
            const SizedBox(height: SegaSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(SegaSpacing.radiusFull),
              child: LinearProgressIndicator(
                value: outcome.progress,
                minHeight: 8,
                backgroundColor: c.neutralPrimarySoft,
                valueColor: AlwaysStoppedAnimation(c.brand),
              ),
            ),
          ],
          const SizedBox(height: SegaSpacing.xs),
          Text(
            detail,
            style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
          ),
        ],
      ),
    );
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
          _isFinished ? 'focus_ui.chosen'.tr() : 'focus_ui.choosing'.tr(),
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
          _isFinished
              ? 'focus_ui.rest_hint'.tr()
              : 'focus_ui.choosing_hint'.tr(),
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

  const TimerSettingPanel({
    super.key,
    required this.viewModel,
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
      {required bool selected,
      required bool disabled,
      required SegaColorTokens c}) {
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
              color: selected ? c.secondaryBrand : c.borderDefault,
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
                  'focus_ui.test'.tr(),
                  style: SegaTextStyles.caption.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  disabled
                      ? 'focus_ui.test_disabled'.tr()
                      : 'focus_ui.cycle_seconds'.tr(),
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
    final isTestPreset = config.focusSeconds == 15 && config.preset == 'test';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _testPresetCard(selected: isTestPreset, disabled: false, c: c),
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
                    'focus_ui.interval'.tr(),
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    focusDurationLabel(config.focusSeconds),
                    style: SegaTextStyles.h5.copyWith(
                      color: c.brand,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'focus_ui.step_hint'.tr(),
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
                    label: 'focus_ui.m25'.tr(),
                    seconds: 1500,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(1500,
                        preset: 'study'),
                  ),
                  _PresetChip(
                    label: 'focus_ui.m30'.tr(),
                    seconds: 1800,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(1800,
                        preset: 'study'),
                  ),
                  _PresetChip(
                    label: 'focus_ui.m45'.tr(),
                    seconds: 2700,
                    current: config.focusSeconds,
                    onTap: () => viewModel.changeFocusCycleSeconds(2700,
                        preset: 'study'),
                  ),
                  _PresetChip(
                    label: 'focus_ui.m50'.tr(),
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
                    'focus_ui.daily'.tr(),
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    focusDurationLabel(viewModel.targetGoalSeconds),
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
                  disabledInactiveTrackColor:
                      c.borderDefault.withValues(alpha: 0.05),
                  trackHeight: 6.0,
                  thumbColor: c.brand,
                  disabledThumbColor: c.bodySubtle,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 10.0),
                  overlayColor: c.brand.withValues(alpha: 0.12),
                ),
                child: Slider(
                  value: _clampedSliderValue(
                    viewModel.targetGoalSeconds,
                    _normalGoalMinSeconds,
                    _normalGoalMaxSeconds,
                  ),
                  min: _normalGoalMinSeconds.toDouble(),
                  max: _normalGoalMaxSeconds.toDouble(),
                  divisions: 66,
                  onChanged: (val) {
                    viewModel.changeTargetGoalSeconds(
                      (val / 300).round() * 300,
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
                    label: 'focus_ui.m30'.tr(),
                    seconds: 1800,
                    current: viewModel.targetGoalSeconds,
                    onTap: () => viewModel.changeTargetGoalSeconds(1800),
                  ),
                  _PresetChip(
                    label: 'focus_ui.h1'.tr(),
                    seconds: 3600,
                    current: viewModel.targetGoalSeconds,
                    onTap: () => viewModel.changeTargetGoalSeconds(3600),
                  ),
                  _PresetChip(
                    label: 'focus_ui.h2'.tr(),
                    seconds: 7200,
                    current: viewModel.targetGoalSeconds,
                    onTap: () => viewModel.changeTargetGoalSeconds(7200),
                  ),
                  _PresetChip(
                    label: 'focus_ui.h3'.tr(),
                    seconds: 10800,
                    current: viewModel.targetGoalSeconds,
                    onTap: () => viewModel.changeTargetGoalSeconds(10800),
                  ),
                  _PresetChip(
                    label: 'focus_ui.h4'.tr(),
                    seconds: 14400,
                    current: viewModel.targetGoalSeconds,
                    onTap: () => viewModel.changeTargetGoalSeconds(14400),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'focus_ui.interval_note'.tr(),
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
                    'session_start.break_range'.tr(),
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'input.break_range_format'.tr(args: [
                      config.breakMin.toString(),
                      config.breakMax.toString()
                    ]),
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
                    label: 'focus_ui.short'.tr(),
                    seconds: 2 * 60 + 5,
                    current: config.breakMin * 60 + config.breakMax,
                    onTap: () => viewModel.changeBreakRangeMinutes(2, 5),
                  ),
                  _PresetChip(
                    label: 'focus_ui.medium'.tr(),
                    seconds: 5 * 60 + 15,
                    current: config.breakMin * 60 + config.breakMax,
                    onTap: () => viewModel.changeBreakRangeMinutes(5, 15),
                  ),
                  _PresetChip(
                    label: 'focus_ui.long'.tr(),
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
              Icon(Icons.autorenew_rounded, color: c.brand, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'focus_ui.auto_break'.tr(),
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
