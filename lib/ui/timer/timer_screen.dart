import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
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
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/model/weekly_routine.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/main.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/notification_permission_flow.dart';
import 'package:moldo/core/utils/content_filter.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/personal_goal_store.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/active_session_snapshot.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/timer/session_recommendation.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/watch_timer_protocol.dart';
import 'package:moldo/ui/timer/widget/session_start_sheet.dart';
import 'package:watch_connectivity/watch_connectivity.dart';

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
  bool _isLastSocialFocusing = false;
  List<SessionGoal> _sessionGoals = const [];
  SessionStartChoice? _sessionChoice;
  SessionStartPlan? _activeSessionPlan;
  String? _activeSettlementId;
  String? _activeRewardDay;
  bool _isCompletingSession = false;
  bool _isStartingSession = false;
  bool _isRecoveringSession = true;
  String? _lastSnapshotPhase;
  int _lastSnapshotMinute = -1;
  int _snapshotGeneration = 0;
  String _recommendedGoalId = 'default';
  int _recommendedFocusSeconds = 25 * 60;
  late final WatchConnectivity _watchConnectivity;
  late final WatchTimerActionDispatcher _watchDispatcher;
  final WatchTimerCommandGate _watchCommandGate = WatchTimerCommandGate();
  StreamSubscription<Map<String, dynamic>>? _watchMessageSubscription;
  StreamSubscription<Map<String, dynamic>>? _watchContextSubscription;
  String? _lastWatchStateSignature;
  Future<void> _watchCommandTail = Future.value();
  Future<void> _socialStateTail = Future.value();
  Future<void> _syncOutboxTail = Future.value();
  final List<Map<String, dynamic>> _pendingWatchCommands = [];
  int _lastHandledWidgetStartSettingsRequest = 0;

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  void initState() {
    super.initState();
    _viewModel = TimerViewModel();
    _watchConnectivity = WatchConnectivity();
    _watchDispatcher = WatchTimerActionDispatcher(
      onStart: _startFromWatch,
      onPause: () async => _viewModel.pause(),
      onResume: () async => _viewModel.resume(),
      onEnd: _completeSession,
    );
    _watchMessageSubscription =
        _watchConnectivity.messageStream.listen(_receiveWatchCommand);
    _watchContextSubscription =
        _watchConnectivity.contextStream.listen(_receiveWatchCommand);
    unawaited(_loadRetainedWatchCommands());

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
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await _recoverInterruptedSession();
        await _refreshGoalState();
      } finally {
        if (mounted) {
          setState(() => _isRecoveringSession = false);
          await _drainPendingWatchCommands();
          unawaited(_drainSyncOutboxes());
          _handleWidgetStartSettingsRequest();
        }
      }
    });
  }

  Future<void> _loadRetainedWatchCommands() async {
    try {
      final contexts = await _watchConnectivity.receivedApplicationContexts;
      for (final payload in contexts) {
        _receiveWatchCommand(payload);
      }
    } on Object catch (error) {
      debugPrint('[WatchTimer] 잔류 명령 로드 실패: $error');
    }
  }

  Future<void> _drainSyncOutboxes() async {
    final operation = _syncOutboxTail.then((_) => _drainSyncOutboxesNow());
    _syncOutboxTail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  Future<void> _drainSyncOutboxesNow() async {
    final profileSynced = await _viewModel.drainProfileSyncOutbox();
    if (profileSynced) {
      await _drainAttendanceOutbox();
      await _drainBossAttackOutbox();
    }
  }

  void _receiveWatchCommand(Map<String, dynamic> payload) {
    if (_isRecoveringSession) {
      _pendingWatchCommands.add(Map<String, dynamic>.from(payload));
      return;
    }
    _enqueueWatchCommand(payload);
  }

  void _enqueueWatchCommand(Map<String, dynamic> payload) {
    _watchCommandTail = _watchCommandTail
        .then((_) => _handleWatchCommand(payload))
        .onError((error, stackTrace) {
      debugPrint('[WatchTimer] 명령 큐 실패: $error');
    });
  }

  Future<void> _drainPendingWatchCommands() async {
    final pending = List<Map<String, dynamic>>.from(_pendingWatchCommands);
    _pendingWatchCommands.clear();
    for (final payload in pending) {
      _enqueueWatchCommand(payload);
    }
    await _watchCommandTail;
  }

  Future<void> _handleWatchCommand(Map<String, dynamic> payload) async {
    WatchTimerCommand? command;
    try {
      command = WatchTimerCommand.fromMap(payload);
      final receiptBox = await Hive.openBox('settings_$currentUserUid');
      final receipts = List<String>.from(
        receiptBox.get('watch_command_receipts_v1') as Iterable? ?? const [],
      );
      if (receipts.contains(command.commandId)) return;
      if (!_watchCommandGate.accept(
        command,
        activeSessionId: _activeSettlementId,
        isCompletingSession: _isCompletingSession,
        isStartingSession: _isStartingSession,
      )) {
        await _persistWatchReceipt(command.commandId);
        return;
      }
      await _persistWatchReceipt(command.commandId);
      await _watchDispatcher.dispatch(command);
      await _publishWatchState(force: true);
    } on Object catch (error) {
      if (command != null) {
        if (error is StateError) {
          await _persistWatchReceipt(command.commandId);
        } else {
          _watchCommandGate.forget(command.commandId);
          await _removeWatchReceipt(command.commandId);
        }
      }
      debugPrint('[WatchTimer] 명령 처리 실패: $error');
    }
  }

  Future<void> _persistWatchReceipt(String commandId) async {
    final box = await Hive.openBox('settings_$currentUserUid');
    final receipts = List<String>.from(
      box.get('watch_command_receipts_v1') as Iterable? ?? const [],
    );
    if (!receipts.contains(commandId)) receipts.add(commandId);
    await box.put(
      'watch_command_receipts_v1',
      receipts.skip(max(0, receipts.length - 500)).toList(growable: false),
    );
  }

  Future<void> _removeWatchReceipt(String commandId) async {
    final box = await Hive.openBox('settings_$currentUserUid');
    final receipts = List<String>.from(
      box.get('watch_command_receipts_v1') as Iterable? ?? const [],
    )..remove(commandId);
    await box.put('watch_command_receipts_v1', receipts);
  }

  Future<void> _startFromWatch(SessionConfig? config) async {
    if (_isStartingSession ||
        _isCompletingSession ||
        _activeSettlementId != null) {
      throw StateError('다른 세션 전환이 진행 중입니다.');
    }
    _isStartingSession = true;
    try {
      await _refreshGoalState();
      if (!mounted || _sessionGoals.isEmpty || _sessionChoice == null) return;
      if (_isCompletingSession || _activeSettlementId != null) {
        throw StateError('다른 세션 전환이 진행 중입니다.');
      }
      final resolvedConfig = config ??
          _viewModel.lastSessionConfig ??
          SessionConfig.defaultConfig();
      await _viewModel.saveSessionConfig(resolvedConfig);
      final plan = SessionStartResolver.buildPlan(
        goals: _sessionGoals,
        choice: _sessionChoice!,
      );
      await _startStudySession(
        plan,
        prepareNotificationPermission: false,
        startLockHeld: true,
      );
    } finally {
      _isStartingSession = false;
    }
  }

  Future<void> _publishWatchState({bool force = false}) async {
    final phase = _viewModel.currentPhase.name;
    final remaining = phase == TimerPhase.breaking.name ||
            phase == TimerPhase.pausedBreak.name
        ? _viewModel.breakTime
        : _viewModel.time;
    final payload = buildWatchTimerState(
      sessionId: _activeSettlementId,
      phase: phase,
      remainingSeconds: remaining.inSeconds,
      goalTitle: _activeSessionPlan?.primaryGoal.title ?? '',
      config: _viewModel.lastSessionConfig ?? SessionConfig.defaultConfig(),
    );
    final signature = payload.toString();
    if (!force && signature == _lastWatchStateSignature) return;
    _lastWatchStateSignature = signature;
    try {
      await _watchConnectivity.updateApplicationContext(payload);
    } on Object catch (error) {
      debugPrint('[WatchTimer] 상태 전송 실패: $error');
    }
  }

  Future<void> _persistActiveSession({bool force = false}) async {
    final plan = _activeSessionPlan;
    final settlementId = _activeSettlementId;
    final rewardDay = _activeRewardDay;
    final generation = _snapshotGeneration;
    if (plan == null || settlementId == null || rewardDay == null) return;
    final phase = _viewModel.currentPhase.name;
    if (phase == TimerPhase.idle.name || phase == TimerPhase.completed.name) {
      return;
    }
    final minute = _viewModel.elapsedStudyTime.inMinutes;
    if (!force &&
        _lastSnapshotPhase == phase &&
        _lastSnapshotMinute == minute) {
      return;
    }
    _lastSnapshotPhase = phase;
    _lastSnapshotMinute = minute;
    final userId = currentUserUid;
    final isFocusPhase = phase == TimerPhase.focusing.name ||
        phase == TimerPhase.pausedFocus.name;
    final snapshot = ActiveSessionSnapshot(
      userId: userId,
      settlementId: settlementId,
      rewardDay: rewardDay,
      phase: phase,
      savedAt: DateTime.now().toUtc(),
      phaseDeadline: _viewModel.phaseDeadline,
      elapsedFocusBeforePhase: _viewModel.getTotalStudyTime(),
      phaseElapsedFocus:
          isFocusPhase ? _viewModel.elapsedStudyTime : Duration.zero,
      phaseRemaining: isFocusPhase ? _viewModel.time : Duration.zero,
      primaryGoal: plan.primaryGoal,
      targetGroups: plan.targetGroups,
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
    final box = await Hive.openBox('settings_$currentUserUid');
    final snapshot = await activeSessionStore.read(box, userId: currentUserUid);
    if (snapshot == null) return;
    final decision = decideSessionRecovery(
      phase: snapshot.phase,
      phaseDeadline: snapshot.phaseDeadline,
      elapsedFocusBeforePhase: snapshot.elapsedFocusBeforePhase,
      phaseElapsedFocus: snapshot.phaseElapsedFocus,
      phaseRemaining: snapshot.phaseRemaining,
      savedAt: snapshot.savedAt,
      now: DateTime.now().toUtc(),
    );
    _viewModel.clearRecoveredArtifacts();
    if (decision.action != RecoveryAction.recordAndClose) {
      await activeSessionStore.clear(
        box,
        settlementId: snapshot.settlementId,
      );
      try {
        await _uploadSocialState(
          isFocusing: false,
          timerState: 'idle',
          targetGroupIds: const {},
        );
      } on Object catch (error) {
        debugPrint('[SessionRecovery] idle 동기화 실패: $error');
      }
      return;
    }

    final plan = snapshot.plan;
    _activeSessionPlan = plan;
    _activeSettlementId = snapshot.settlementId;
    _activeRewardDay = snapshot.rewardDay;
    _viewModel.stageRecoveredFocus(
      focused: decision.creditedFocus,
      targetGoalSeconds: plan.primaryGoal.targetSeconds,
      isOneTime: plan.primaryGoal.type == SessionGoalType.direct,
    );
    final savedFocus =
        await _viewModel.getStudyDurationForDay(snapshot.rewardDay);
    final totalFocus = savedFocus + decision.creditedFocus;
    final groupTotals = await _recordGroupFocus(
      plan.targetGroupIds,
      decision.creditedFocus,
      snapshot.settlementId,
      snapshot.rewardDay,
    );
    final rewardGoals = plan.resultGoals
        .map(
          (goal) => GoalRewardInput(
            identity: goal.id,
            targetSeconds: goal.targetSeconds,
            focusedSeconds: focusedDurationForGoal(
              goal: goal,
              todayFocused: totalFocus,
              sessionFocused: decision.creditedFocus,
              groupFocusSeconds: groupTotals,
            ).inSeconds,
            attendanceGroupId: goal.groupId,
            label: goal.title,
          ),
        )
        .toList(growable: false);
    final reward = await _viewModel.finishSession(
      settlementId: snapshot.settlementId,
      rewardDay: snapshot.rewardDay,
      goals: rewardGoals,
    );
    await _syncAttendance(
      reward.newAttendanceGroupIds,
      snapshot.settlementId,
      snapshot.rewardDay,
    );
    await activeSessionStore.clear(
      box,
      settlementId: snapshot.settlementId,
    );
    _activeSessionPlan = null;
    _activeSettlementId = null;
    _activeRewardDay = null;
    await _publishWatchState(force: true);
    final outcomes = plan.resultGoals
        .map(
          (goal) => calculateSessionOutcomes(
            focused: focusedDurationForGoal(
              goal: goal,
              todayFocused: totalFocus,
              sessionFocused: decision.creditedFocus,
              groupFocusSeconds: groupTotals,
            ),
            goals: [goal],
          ).single,
        )
        .toList(growable: false);
    if (mounted) {
      _showSessionOutcomeDialog(
        focused: decision.creditedFocus,
        reward: reward,
        outcomes: outcomes,
      );
    }
    try {
      await _uploadSocialState(
        isFocusing: false,
        timerState: 'idle',
        targetGroupIds: const {},
      );
    } on Object catch (error) {
      debugPrint('[SessionRecovery] idle 동기화 실패: $error');
    }
  }

  Future<void> _refreshGoalState() async {
    await _viewModel.loadSettings();
    await _loadSessionChoices();
  }

  Future<void> _loadSessionChoices() async {
    if (!mounted) return;
    final defaultGoalTitle = context.tr('session_start.default_goal');
    final directGoalTitle = context.tr('session_start.direct_goal');
    final uid = currentUserUid;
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

    List<MoldoGroup>? groups;
    try {
      groups = await SocialServiceFactory.create()
          .getGroupsStream(category: '전체')
          .first
          .timeout(const Duration(seconds: 8));
    } on Object catch (error) {
      debugPrint('[SessionGoal] 모임 목표 새로고침 실패: $error');
    }
    final groupGoals = groups == null
        ? _sessionGoals
            .where((goal) => goal.type == SessionGoalType.group)
            .toList(growable: false)
        : groups
            .where(
              (group) =>
                  group.members.contains(uid) &&
                  group.targetStudySeconds >= 900,
            )
            .map(
              (group) => SessionGoal(
                id: 'group:${group.groupId}',
                type: SessionGoalType.group,
                title: group.groupName,
                targetSeconds: group.targetStudySeconds,
                groupId: group.groupId,
              ),
            );
    goals.addAll(groupGoals);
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
    final todayFocus = await _viewModel.getStudyDurationForDay(dayKey);
    final groupFocus = Map<String, int>.from(
      settingsBox.get('group_focus_seconds_$dayKey') as Map? ?? const {},
    );
    final focusedSecondsByGoal = <String, int>{
      for (final goal in goals)
        goal.id: goal.type == SessionGoalType.group
            ? groupFocus[goal.groupId] ?? 0
            : todayFocus.inSeconds,
    };
    final scheduledGroupIds = (groups ?? const <MoldoGroup>[])
        .where(
          (group) =>
              group.members.contains(uid) &&
              isMeetDayToday(group.meetDays, today),
        )
        .map((group) => group.groupId)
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
      orElse: () =>
          goals.firstWhere((goal) => goal.id == resolved.selectedGoalId),
    );
    final orderedGoals = recommendation.goalId == null
        ? goals
        : [
            recommendedGoal,
            ...goals.where((goal) => goal.id != recommendedGoal.id),
          ];
    final recommendedChoice = SessionStartChoice(
      selectedGoalId: recommendation.goalId ?? resolved.selectedGoalId,
      targetGroupIds: {
        ...resolved.targetGroupIds,
        if (recommendedGoal.groupId case final groupId?) groupId,
      },
    );
    if (settingsBox.get('morning_reminder_enabled', defaultValue: true)
        as bool) {
      unawaited(
        _scheduleMorningReminder(
          goalTitle: recommendedGoal.title,
          focusSeconds: recommendation.focusSeconds,
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _sessionGoals = orderedGoals;
      _sessionChoice = recommendedChoice;
      _recommendedGoalId = recommendation.goalId ?? '';
      _recommendedFocusSeconds = recommendation.focusSeconds;
    });
  }

  Future<void> _scheduleMorningReminder({
    required String goalTitle,
    required int focusSeconds,
  }) async {
    try {
      await NotificationManager().scheduleMorningReminder(
        title: '내일도 숨 돌리는 중',
        body: '$goalTitle 목표로 ${focusSeconds ~/ 60}분 몰두를 시작해 보세요.',
      );
    } on Object catch (error) {
      debugPrint('[MorningReminder] 예약 실패: $error');
    }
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
    if (_watchMessageSubscription case final subscription?) {
      unawaited(subscription.cancel());
    }
    if (_watchContextSubscription case final subscription?) {
      unawaited(subscription.cancel());
    }
    _viewModel.removeListener(_onViewModelChange);
    _viewModel.dispose();
    super.dispose();
  }

  void _onViewModelChange() {
    unawaited(_persistActiveSession());
    unawaited(_publishWatchState());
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
    if (!mounted) return;
    final resolvedFocusSubject =
        focusSubject ?? _activeSessionPlan?.primaryGoal.title ?? '';
    final resolvedStatusMessage = isFocusing
        ? statusMessage ?? context.tr('session_start.focusing')
        : context.tr('session_start.resting');
    final uid = currentUserUid;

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

    final todayKey = DateTime.now().toIso8601String().substring(0, 10);
    final settingsBox = await Hive.openBox('settings_$uid');
    final nickname = settingsBox.get(
      'nickname',
      defaultValue: currentUserDisplayName,
    ) as String;
    final avatarLevel = settingsBox.get('garden_level', defaultValue: 1) as int;
    final equippedAvatar = AvatarShopRepository().readEquipped(settingsBox);
    final rawGroupFocus = settingsBox.get('group_focus_seconds_$todayKey');
    final groupFocusSeconds = rawGroupFocus is Map
        ? rawGroupFocus.map(
            (key, value) => MapEntry('$key', (value as num).toInt()),
          )
        : <String, int>{};

    final myStatus = MateStatus(
      uid: uid,
      nickname: nickname,
      profileUrl: null,
      focusSubject: isFocusing ? resolvedFocusSubject : '',
      statusMessage: resolvedStatusMessage,
      category: category ?? '기타',
      isFocusing: isFocusing,
      startTime: DateTime.now(),
      todayFocusMinutes: todayFocusMinutes,
      weeklyGardenData: weeklyGardenData,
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

    await service.updateMyStatus(myStatus);
  }

  Future<Map<String, int>> _recordGroupFocus(
    Set<String> groupIds,
    Duration focused,
    String settlementId,
    String rewardDay,
  ) async {
    final box = await Hive.openBox('settings_$currentUserUid');
    final totalsKey = 'group_focus_seconds_$rewardDay';
    const settlementsKey = 'group_focus_settlements_v1';
    final raw = box.get(totalsKey);
    final totals = raw is Map
        ? raw.map(
            (key, value) => MapEntry('$key', (value as num).toInt()),
          )
        : <String, int>{};
    final processed =
        Set<String>.from(box.get(settlementsKey) as Iterable? ?? const []);
    if (!processed.add(settlementId)) return totals;
    for (final groupId in groupIds) {
      totals[groupId] = (totals[groupId] ?? 0) + focused.inSeconds;
    }
    await box.putAll({
      totalsKey: totals,
      settlementsKey: processed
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
    final box = await Hive.openBox('settings_$currentUserUid');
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
      try {
        await service.checkInGroup(
          groupId,
          currentUserUid,
          isLate: false,
          attendanceDay: attendanceDay,
        );
        pending.remove(groupId);
        await box.put(key, {
          'groupIds': pending.toList(growable: false),
          'attendanceDay': attendanceDay,
        });
      } on Object catch (error) {
        debugPrint('[Attendance] 동기화 보류: $error');
      }
    }
    if (pending.isEmpty) {
      await box.delete(key);
    }
  }

  Future<void> _drainAttendanceOutbox() async {
    final box = await Hive.openBox('settings_$currentUserUid');
    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith('attendance_outbox_v1_'))
        .toList(growable: false);
    for (final key in keys) {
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
    final box = await Hive.openBox('settings_$currentUserUid');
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
        try {
          await service.attackBoss(
            groupId,
            payload['damage'] as int,
            currentUserUid,
            settlementId: settlementId,
          );
          pending.remove(groupId);
          await box.put(key, {
            'groupIds': pending.toList(growable: false),
            'damage': payload['damage'],
          });
        } on Object catch (error) {
          debugPrint('[BossOutbox] $groupId 동기화 보류: $error');
        }
      }
      if (pending.isEmpty) {
        await box.delete(key);
      }
    }
  }

  void showLegacyMoldoPointPopup({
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
                  child: Icon(Icons.bolt_rounded, color: _c.brand, size: 36),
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
                  Divider(
                      color: _c.borderDefault.withValues(alpha: 0.12),
                      height: 1),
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
                  Divider(
                      color: _c.borderDefault.withValues(alpha: 0.12),
                      height: 1),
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
                                backgroundColor:
                                    _c.borderDefault.withValues(alpha: 0.08),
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

                  final uid = currentUserUid;
                  final myNickname = currentUserDisplayName;
                  await service.postGuestbookMessage(
                      groupId, uid, myNickname, cleanedComment);
                }
                if (!context.mounted) return;
                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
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
            args: [formatDurationShort(focused.inSeconds)],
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
                      caption: '젬',
                    ),
                    _RewardChip(
                      label: '+${reward.earnedFocusPoints}',
                      caption: '몰두 P',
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

  void _startStudyWithDialog() async {
    await _refreshGoalState();
    if (!mounted || _sessionGoals.isEmpty || _sessionChoice == null) return;

    final result = await showDialog<SessionStartResult>(
      context: context,
      barrierColor: _c.black.withValues(alpha: 0.8),
      builder: (_) => SessionStartSheet(
        goals: _sessionGoals,
        initialChoice: _sessionChoice!,
        initialConfig:
            (_viewModel.lastSessionConfig ?? SessionConfig.defaultConfig())
                .copyWith(focusSeconds: _recommendedFocusSeconds),
        recommendedGoalId: _recommendedGoalId,
      ),
    );
    if (result == null || !mounted) return;
    if (_isStartingSession ||
        _isCompletingSession ||
        _activeSettlementId != null ||
        _viewModel.currentPhase != TimerPhase.idle) {
      return;
    }
    _isStartingSession = true;
    try {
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
        final box = await Hive.openBox('settings_$currentUserUid');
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
    final box = await Hive.openBox('settings_$currentUserUid');
    final isAppEnabled =
        box.get('realtime_notification_enabled', defaultValue: true) as bool;
    final hasPrompted = box.get('notification_permission_prompted',
        defaultValue: false) as bool;
    final action = notificationPermissionAction(
      hasPrompted: hasPrompted,
      isGranted: isGranted,
      isAppEnabled: isAppEnabled,
    );

    if (action == NotificationPermissionAction.proceed || !mounted) {
      return;
    }

    if (action == NotificationPermissionAction.warnAppDisabled) {
      AppToast.show(
        context,
        '실시간 진행 알림이 꺼진 상태로 타이머를 시작합니다.',
        type: AppToastType.info,
      );
      return;
    }

    if (action == NotificationPermissionAction.warnSystemDisabled) {
      AppToast.show(
        context,
        '알림이 꺼져 있어 종료 알림 없이 타이머를 시작합니다.',
        type: AppToastType.info,
      );
      return;
    }

    final shouldEnable = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => SegaDialog(
            kicker: '집중 종료 알림',
            title: '몰두가 끝나면 알려드릴게요',
            body: const Text(
              '화면을 꺼두거나 다른 앱을 사용해도 집중 시간과 휴식 종료를 놓치지 않도록 알림을 켜 주세요.',
            ),
            actions: [
              SegaButton(
                label: '알림 없이 시작',
                variant: SegaButtonVariant.ghost,
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
              SegaButton(
                label: '알림 켜기',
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
    if (!granted && mounted) {
      AppToast.show(
        context,
        '알림이 꺼져 있어 종료 알림 없이 타이머를 시작합니다.',
        type: AppToastType.info,
      );
    }
  }

  Future<void> _startStudySession(
    SessionStartPlan plan, {
    bool prepareNotificationPermission = true,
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
      if (prepareNotificationPermission) {
        await _prepareNotificationPermission();
      }
      if (!mounted ||
          _activeSettlementId != null ||
          _viewModel.currentPhase != TimerPhase.idle) {
        return;
      }
      _activeSessionPlan = plan;
      _snapshotGeneration++;
      _activeSettlementId =
          '${currentUserUid}_${DateTime.now().microsecondsSinceEpoch}';
      _activeRewardDay = DateTime.now().toIso8601String().substring(0, 10);
      _viewModel.applyActiveSessionGoal(
        plan.primaryGoal.targetSeconds,
        isOneTime: plan.primaryGoal.type == SessionGoalType.direct,
      );
      _isLastSocialFocusing = true;
      _viewModel.startStudy();
      await _persistActiveSession(force: true);
      unawaited(
        _uploadSocialState(
          isFocusing: true,
          category: '기타',
          focusSubject: plan.primaryGoal.title,
          statusMessage:
              '${formatDurationShort(plan.primaryGoal.targetSeconds)} 목표로 집중 중',
          timerState: 'focusing',
          targetDurationMinutes: _viewModel.targetStudyTime.inMinutes,
          currentSessionStartTime: DateTime.now(),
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
      final box = await Hive.openBox('settings_$currentUserUid');
      await activeSessionStore.clear(box, settlementId: settlementId);
    }
    if (!mounted) return;
    setState(() {});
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
                _completeSession();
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

  Future<void> _completeSession() async {
    if (_isCompletingSession) return;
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
            '1분 이상 몰두한 세션부터 기록됩니다.',
            type: AppToastType.info,
          );
        }
        return;
      }
      final activePlan = _activeSessionPlan;
      final settlementId = _activeSettlementId ??
          '${currentUserUid}_${DateTime.now().microsecondsSinceEpoch}';
      final completionGeneration = _snapshotGeneration;
      final rewardDay =
          _activeRewardDay ?? DateTime.now().toIso8601String().substring(0, 10);
      if (_activeSettlementId != settlementId ||
          _snapshotGeneration != completionGeneration) {
        return;
      }
      final savedToday = await _viewModel.getStudyDurationForDay(rewardDay);
      if (_activeSettlementId != settlementId ||
          _snapshotGeneration != completionGeneration) {
        return;
      }
      final todayFocused = savedToday + sessionFocused;
      final groupFocusTotals = await _recordGroupFocus(
        activePlan?.targetGroupIds ?? const {},
        sessionFocused,
        settlementId,
        rewardDay,
      );
      if (_activeSettlementId != settlementId ||
          _snapshotGeneration != completionGeneration) {
        return;
      }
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
      if (_activeSettlementId != settlementId ||
          _snapshotGeneration != completionGeneration) {
        return;
      }
      await _syncAttendance(
        reward.newAttendanceGroupIds,
        settlementId,
        rewardDay,
      );
      final settingsBox = await Hive.openBox('settings_$currentUserUid');
      await _queueBossAttacks(
        box: settingsBox,
        settlementId: settlementId,
        groupIds: activePlan?.targetGroupIds ?? const {},
        damage: sessionFocused.inMinutes,
      );
      await activeSessionStore.clear(
        settingsBox,
        settlementId: settlementId,
      );
      _activeSessionPlan = null;
      _activeSettlementId = null;
      _activeRewardDay = null;
      _snapshotGeneration++;
      await _publishWatchState(force: true);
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

      if (mounted) {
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
      _isCompletingSession = false;
    }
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
        secondaryText = '목표 선택';
        secondaryAction = () => _startStudyWithDialog();
        secondaryVariant =
            isLight ? SegaButtonVariant.brand : SegaButtonVariant.dark;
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
        primaryAction = _completeSession;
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
    final displayFocus = config.focusMinutes;

    final breakMin = config.breakMin;
    final breakMax = config.breakMax;

    String presetName = '일반 몰두';
    if (config.preset == 'pomodoro') presetName = '뽀모도로';
    if (config.preset == 'study') presetName = '일반 몰두';
    if (config.preset == 'hyper') presetName = '초몰두';
    if (config.preset == 'custom') presetName = '사용자 정의';

    SessionGoal? selectedGoal;
    for (final goal in _sessionGoals) {
      if (goal.id == _sessionChoice?.selectedGoalId) {
        selectedGoal = goal;
        break;
      }
    }
    final ruleLabel = selectedGoal == null
        ? '$presetName · 성장 코칭'
        : '${selectedGoal.title} · ${formatDurationShort(selectedGoal.targetSeconds)}';
    final targetGroupNames = _sessionGoals
        .where((goal) =>
            goal.groupId != null &&
            (_sessionChoice?.targetGroupIds.contains(goal.groupId) ?? false))
        .map((goal) => goal.title)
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
                        formatDurationShort(
                            _viewModel.effectiveTargetGoalSeconds),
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
    if (_isRecoveringSession) {
      return Scaffold(
        backgroundColor: _c.dark,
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
        // 설정이 완료되지 않은 상태(0초)로 진입 시, 설정 유도 Empty State 화면 노출
        final todayKey = DateTime.now().toIso8601String().substring(0, 10);
        final savedToday =
            datas.values.where((data) => data.date == todayKey).fold<Duration>(
                  Duration.zero,
                  (total, data) =>
                      total + _viewModel.stringToDuration(data.totalStudyTime),
                );
        final currentSession =
            _viewModel.getTotalStudyTime() + _viewModel.elapsedStudyTime;
        final totalStudy = _viewModel.activeSessionGoalIsOneTime
            ? currentSession
            : savedToday + currentSession;
        final dailyGoalDuration =
            Duration(seconds: _viewModel.effectiveTargetGoalSeconds);
        final goalAchievement = dailyGoalDuration.inSeconds > 0
            ? (totalStudy.inSeconds / dailyGoalDuration.inSeconds * 100)
            : 0.0;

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
                                  : _getPresetLabels()['breakTitle'] as String,
                              style: SegaTextStyles.pixelH4.copyWith(
                                color: _c.heading,
                              ),
                            ),
                          ],
                        ),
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
                                        ? (_viewModel
                                                    .targetStudyTime.inSeconds >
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
                                    baseColor: _c.borderDefault
                                        .withValues(alpha: 0.08),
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
                                'timer_ui.goal_achievement_rate'.tr(
                                    args: [goalAchievement.toStringAsFixed(1)]),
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

                  _buildActionButtons(_viewModel.currentPhase, goalAchievement),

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

class _SessionOutcomeRow extends StatelessWidget {
  const _SessionOutcomeRow({required this.outcome});

  final SessionGoalOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final detail = outcome.overtime > Duration.zero
        ? '+${formatDurationShort(outcome.overtime.inSeconds)}'
        : outcome.isAchieved
            ? context.tr('session_result.achieved')
            : context.tr(
                'session_result.remaining',
                args: [formatDurationShort(outcome.remaining.inSeconds)],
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
                  outcome.goal.title,
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                '${outcome.progressPercent}%',
                style: SegaTextStyles.caption.copyWith(color: c.brand),
              ),
            ],
          ),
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
                  disabled ? '모임 룰 해제 후 테스트 설정 사용 가능' : '한 사이클 15초',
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
                    '오늘 총 목표',
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: c.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    formatDurationShort(viewModel.targetGoalSeconds),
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
                  '총 목표를 바꿔도 한 사이클 집중 시간은 바뀌지 않습니다.',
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
              Icon(Icons.autorenew_rounded, color: c.brand, size: 18),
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
