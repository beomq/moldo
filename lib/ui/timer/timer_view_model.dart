import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/live_activity_manager.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/model/weekly_routine.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/timer_engine.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/timer/personal_goal_store.dart';
import 'package:moldo/timer/daily_quest_store.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/garden/garden_engine.dart';
import 'package:moldo/core/analytics_service.dart';
import 'package:moldo/core/sentry_service.dart';

class TimerViewModel extends ChangeNotifier with WidgetsBindingObserver {
  TimerViewModel({
    DateTime Function()? now,
    Timer Function(Duration, void Function(Timer))? periodicTimer,
    Timer Function(Duration, void Function())? delayedTimer,
  })  : _now = now ?? DateTime.now,
        _periodicTimer = periodicTimer ?? Timer.periodic,
        _delayedTimer = delayedTimer ??
            ((duration, callback) => Timer(duration, callback)) {
    WidgetsBinding.instance.addObserver(this);
    _notificationManager.init();
    loadSettings();
    loadSessionConfig();
  }

  final DateTime Function() _now;
  final Timer Function(Duration, void Function(Timer)) _periodicTimer;
  final Timer Function(Duration, void Function()) _delayedTimer;
  final NotificationManager _notificationManager = NotificationManager();
  final LiveActivityManager _liveActivityManager = LiveActivityManager();
  final AnalyticsService _analytics = AnalyticsService();

  // 타이머 내부 상태
  Timer? _timer;
  TimerPhase currentPhase = TimerPhase.idle;

  // 하위 호환성용 getter (GNB 숨김, 바깥 화면 탭 이동 분기 대응)
  StudyStatus get currentStatus {
    switch (currentPhase) {
      case TimerPhase.idle:
        return StudyStatus.initial;
      case TimerPhase.focusing:
      case TimerPhase.pausedFocus:
        return StudyStatus.studying;
      case TimerPhase.breaking:
      case TimerPhase.pausedBreak:
      case TimerPhase.breakReady:
        return StudyStatus.breakTime;
      case TimerPhase.completed:
        return StudyStatus.finished;
    }
  }

  // 하위 호환성용 isPause getter/setter
  bool get isPause {
    return currentPhase == TimerPhase.pausedFocus ||
        currentPhase == TimerPhase.pausedBreak;
  }

  // SessionConfig 설정 및 관리 [NEW]
  SessionConfig? lastSessionConfig;

  late Duration targetStudyTime;
  late Duration minBreakTime;
  late Duration maxBreakTime;

  Duration time = Duration.zero; // 현재 공부 남은 시간
  Duration breakTime = Duration.zero; // 현재 휴식 남은 시간
  Duration currentBreakDuration = Duration.zero; // 이번 휴식 세션의 총 랜덤 휴식 시간
  bool hasFinishedTriggered = false; // 공부 완료 후 UI 트리거용 플래그

  Duration elapsedStudyTime = Duration.zero; // 이번 세션 공부한 시간
  Duration elapsedBreakTime = Duration.zero; // 이번 세션 휴식한 시간

  List<Duration> studyAndBreakTime = [];

  // 백그라운드 보정용 변수
  DateTime? _suspendTime;
  Duration? _suspendTimeLeft;
  TimerPhase? _suspendPhase; // TimerPhase 기반으로 백그라운드 상태 변경

  // 벽시계(wall-clock) 기반 타이머: 현재 진행 페이즈의 절대 종료 시각과
  // 틱 시작 시점의 경과/잔여 스냅샷. Timer.periodic의 누적 카운트에 의존하지 않고
  // 매 틱마다 (deadline - now)로 남은 시간을 재계산해 OS 스로틀링/드리프트를 제거한다.
  DateTime? _phaseDeadline;
  Duration _phaseBaseElapsed = Duration.zero;
  Duration _phaseBaseRemaining = Duration.zero;
  int _timerGeneration = 0;
  Future<bool> _profileSyncTail = Future.value(true);

  DateTime? get phaseDeadline => _phaseDeadline;

  // 실시간(진행 중) 알림 허용 여부 (사용자 토글). 기본 ON.
  bool realtimeNotificationEnabled = true;

  int targetGoalSeconds = 120 * 60;
  int? activeSessionGoalSeconds;
  bool activeSessionGoalIsOneTime = false;
  int get effectiveTargetGoalSeconds =>
      activeSessionGoalSeconds ?? targetGoalSeconds;
  int get targetGoalMinutes => effectiveTargetGoalSeconds ~/ 60;
  int currentStreak = 0;
  String currentTheme = 'default';

  Future<void> loadSettings() async {
    targetGoalSeconds = await getUserTargetGoal();
    currentStreak = await getCurrentStreak();
    final box = await Hive.openBox('settings_${getUserUid()}');
    currentTheme = box.get('current_theme', defaultValue: 'default') as String;
    realtimeNotificationEnabled =
        box.get('realtime_notification_enabled', defaultValue: true) as bool;
    notifyListeners();
  }

  Future<Duration> getCoachedFocusDuration() async {
    final roadmap = await getProgressRoadmap();
    return roadmap['recommendedDuration'] as Duration;
  }

  int _defaultBreakMinFor(Duration focusDuration) {
    return max(2, (focusDuration.inMinutes * 0.20).round());
  }

  int _defaultBreakMaxFor(Duration focusDuration) {
    return max(_defaultBreakMinFor(focusDuration) + 1,
        (focusDuration.inMinutes * 0.35).round());
  }

  // SessionConfig 로드
  Future<void> loadSessionConfig() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    final Map? saved = box.get('last_session_config') as Map?;
    final coachedFocus = await getCoachedFocusDuration();
    if (saved != null) {
      lastSessionConfig =
          SessionConfig.fromMap(Map<String, dynamic>.from(saved))
              .copyWith(autoStartBreak: true);
    } else {
      lastSessionConfig = SessionConfig.defaultConfig().copyWith(
        focusSeconds: coachedFocus.inSeconds,
        breakMin: _defaultBreakMinFor(coachedFocus),
        breakMax: _defaultBreakMaxFor(coachedFocus),
      );
    }
    targetStudyTime = Duration(seconds: lastSessionConfig!.focusSeconds);
    minBreakTime = Duration(minutes: lastSessionConfig!.breakMin);
    maxBreakTime = Duration(minutes: lastSessionConfig!.breakMax);
    time = targetStudyTime;
    notifyListeners();
  }

  // 이미 열린 사용자 설정 박스에서 실시간 알림 토글 최신값을 동기 갱신
  void _refreshRealtimeNotiFlag() {
    final boxName = 'settings_${getUserUid()}';
    if (Hive.isBoxOpen(boxName)) {
      realtimeNotificationEnabled = Hive.box(boxName)
          .get('realtime_notification_enabled', defaultValue: true) as bool;
    }
  }

  void _queueActiveTimerNotifications(Future<void> Function() operation) {
    final generation = _notificationManager.activeTimerQueue.nextGeneration();
    unawaited(
      _notificationManager.activeTimerQueue
          .run(generation, operation)
          .onError((error, stackTrace) {
        debugPrint('[TimerNotification] 전환 실패: $error');
      }),
    );
  }

  void _cancelActiveTimerNotifications() {
    _queueActiveTimerNotifications(
      _notificationManager.cancelActiveTimerNotifications,
    );
  }

  // SessionConfig 저장 및 반영
  Future<void> saveSessionConfig(SessionConfig config) async {
    lastSessionConfig = config;
    final box = await Hive.openBox('settings_${getUserUid()}');
    await box.put('last_session_config', lastSessionConfig!.toMap());

    targetStudyTime = Duration(seconds: lastSessionConfig!.focusSeconds);
    minBreakTime = Duration(minutes: lastSessionConfig!.breakMin);
    maxBreakTime = Duration(minutes: lastSessionConfig!.breakMax);
    time = targetStudyTime;
    notifyListeners();
  }

  // 최종 목표 가져오기 (초 단위, 기존 분 단위 데이터는 마이그레이션)
  Future<int> getUserTargetGoal() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    return personalGoalStore.read(box);
  }

  // 최종 목표 설정하기 (초 단위)
  Future<void> setUserTargetGoal(int seconds) async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    await personalGoalStore.write(box, seconds);
    await loadSettings();
    IosHomeWidgetService.requestSyncForUser(
      uid: getUserUid(),
      fallbackNickname: currentUserDisplayName,
    );
  }

  void applyActiveSessionGoal(int seconds, {required bool isOneTime}) {
    activeSessionGoalSeconds = seconds;
    activeSessionGoalIsOneTime = isOneTime;
    notifyListeners();
  }

  void clearActiveSessionGoal() {
    activeSessionGoalSeconds = null;
    activeSessionGoalIsOneTime = false;
    notifyListeners();
  }

  // 현재 스트릭 가져오기
  Future<int> getCurrentStreak() async {
    final box = await Hive.openBox('settings_${getUserUid()}');

    // 날짜 유효성 검사: 어제 날짜를 넘어서도 접속이 없었다면 스트릭 초기화
    final String? lastSuccess = box.get('last_success_date') as String?;
    if (lastSuccess != null) {
      final lastDate = DateTime.parse(lastSuccess);
      final todayDate = DateTime.parse(formatDate(_now()));
      final difference = todayDate.difference(lastDate).inDays;
      if (difference > 1) {
        await box.put('current_streak', 0);
      }
    }

    return box.get('current_streak', defaultValue: 0) as int;
  }

  // 스트릭 업데이트 로직
  Future<void> updateStreakOnSuccess() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    final String today = formatDate(_now());
    final String? lastSuccess = box.get('last_success_date') as String?;
    int currentStreakVal = box.get('current_streak', defaultValue: 0) as int;

    if (lastSuccess == null) {
      currentStreakVal = 1;
    } else {
      final lastDate = DateTime.parse(lastSuccess);
      final todayDate = DateTime.parse(today);
      final difference = todayDate.difference(lastDate).inDays;

      if (difference == 1) {
        currentStreakVal += 1;
      } else if (difference > 1) {
        currentStreakVal = 1;
      }
    }

    await box.put('current_streak', currentStreakVal);
    await box.put('last_success_date', today);
  }

  @override
  void dispose() {
    ++_timerGeneration;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _liveActivityManager.stopLiveActivity();
    super.dispose();
  }

  // 초기 파라미터 세팅
  void initialize({
    required Duration targetStudy,
    required Duration minBreak,
    required Duration maxBreak,
  }) {
    targetStudyTime = targetStudy;
    minBreakTime = minBreak;
    maxBreakTime = maxBreak;
    time = targetStudy;
    breakTime = Duration.zero;
    currentBreakDuration = Duration.zero;
    hasFinishedTriggered = false;
    currentPhase = TimerPhase.idle;
    studyAndBreakTime = [];
    elapsedStudyTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    activeSessionGoalSeconds = null;
    activeSessionGoalIsOneTime = false;
    loadSettings();
  }

  // 타이머 세션 초기화 (대기 상태로 롤백)
  void reset() {
    ++_timerGeneration;
    _timer?.cancel();
    _liveActivityManager.stopLiveActivity();
    _cancelActiveTimerNotifications();
    SentryService.addBreadcrumb(message: 'Timer reset', category: 'timer');
    _analytics.logTimerCancel(elapsedMinutes: getTotalStudyTime().inMinutes);

    time = targetStudyTime;
    breakTime = Duration.zero;
    currentBreakDuration = Duration.zero;
    hasFinishedTriggered = false;
    currentPhase = TimerPhase.idle;
    studyAndBreakTime.clear();
    elapsedStudyTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    activeSessionGoalSeconds = null;
    activeSessionGoalIsOneTime = false;

    notifyListeners();
  }

  Duration _ceilRemaining(Duration rawRemaining) =>
      TimerEngine.ceilToWholeSecond(rawRemaining);

  Duration _elapsedFromRoundedRemaining(
    Duration baseRemaining,
    Duration roundedRemaining,
  ) {
    final elapsed = baseRemaining - roundedRemaining;
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  // 공부 시작 (focusing 진입)
  void startStudy() {
    final generation = ++_timerGeneration;
    _notificationManager.cancelNotification(301);
    if (currentPhase == TimerPhase.breaking && studyAndBreakTime.isNotEmpty) {
      _timer?.cancel();
      studyAndBreakTime.add(elapsedBreakTime);
      elapsedBreakTime = Duration.zero;
    }

    currentPhase = TimerPhase.focusing;
    _timer?.cancel();
    SentryService.addBreadcrumb(
      message: 'Study started: ${targetStudyTime.inMinutes}min',
      category: 'timer',
    );
    _analytics.logTimerStart(focusMinutes: targetStudyTime.inMinutes);

    // iOS 다이나믹 아일랜드 시작
    _liveActivityManager.startLiveActivity(
      title: "몰입 집중 중 🔥",
      remainingSeconds: time.inSeconds,
      isStudying: true,
    );

    // 벽시계 기준점 설정: 절대 종료시각 + 시작 시점 경과/잔여 스냅샷
    _phaseBaseElapsed = elapsedStudyTime;
    _phaseBaseRemaining = time;
    _phaseDeadline = _now().add(time);

    _timer = _periodicTimer(const Duration(seconds: 1), (timer) async {
      final rawRemaining = _phaseDeadline!.difference(_now());
      final remaining = _ceilRemaining(rawRemaining);
      if (remaining > Duration.zero) {
        time = remaining;
        elapsedStudyTime = _phaseBaseElapsed +
            _elapsedFromRoundedRemaining(_phaseBaseRemaining, remaining);
        notifyListeners();
      } else {
        time = Duration.zero;
        elapsedStudyTime = _phaseBaseElapsed + _phaseBaseRemaining;
        _phaseDeadline = null;
        studyAndBreakTime.add(elapsedStudyTime);
        elapsedStudyTime = Duration.zero;
        timer.cancel();

        _liveActivityManager.stopLiveActivity();

        final reachedGoal = await _hasReachedDailyGoalInCurrentRun();
        if (generation != _timerGeneration ||
            currentPhase != TimerPhase.focusing) {
          return;
        }
        if (reachedGoal) {
          currentPhase = TimerPhase.completed;
          hasFinishedTriggered = true;
          _notificationManager.showNotification(
            id: 101,
            title: "오늘 목표 달성!",
            body: "오늘 총 몰두 목표를 채웠습니다. 기록을 마무리해 주세요.",
          );
          notifyListeners();
          return;
        }

        // [NEW] 집중 완료 시 즉시 휴식이 아니라 breakReady로 진입하여 랜덤 휴식 룰렛을 노출
        currentPhase = TimerPhase.breakReady;
        hasFinishedTriggered = true;

        // 룰렛/슬롯머신 연출을 위한 랜덤 휴식 시간 확정
        breakTime = getRandomDuration(minBreakTime, maxBreakTime);
        currentBreakDuration = breakTime;

        _notificationManager.showAlarmNotification(
          id: 100,
          title: "휴식 시간이에요 ☕",
          body: "집중 완료! 잠깐 쉬어가세요.",
        );

        // 집중이 끝나면 랜덤 휴식 시간을 확정한 뒤 자동으로 휴식을 시작한다.
        _delayedTimer(const Duration(milliseconds: 1200), () {
          if (generation == _timerGeneration &&
              currentPhase == TimerPhase.breakReady) {
            startBreakTime();
          }
        });

        notifyListeners();
      }
    });
    notifyListeners();
  }

  // 휴식 시작 (breaking 진입)
  void startBreakTime() {
    ++_timerGeneration;
    _timer?.cancel();

    if (currentPhase == TimerPhase.focusing ||
        currentPhase == TimerPhase.pausedFocus) {
      studyAndBreakTime.add(elapsedStudyTime);
      elapsedStudyTime = Duration.zero;
      breakTime = getRandomDuration(minBreakTime, maxBreakTime);
      currentBreakDuration = breakTime;
    }

    currentPhase = TimerPhase.breaking;
    SentryService.addBreadcrumb(
      message: 'Break started: ${breakTime.inMinutes}min',
      category: 'timer',
    );
    _analytics.logRestBreakTaken(breakMinutes: breakTime.inMinutes);

    // iOS 다이나믹 아일랜드 시작
    _liveActivityManager.startLiveActivity(
      title: "랜덤 휴식 시간 ☕",
      remainingSeconds: breakTime.inSeconds,
      isStudying: false,
    );

    // 벽시계 기준점 설정
    _phaseBaseElapsed = elapsedBreakTime;
    _phaseBaseRemaining = breakTime;
    _phaseDeadline = _now().add(breakTime);

    _timer = _periodicTimer(const Duration(seconds: 1), (timer) {
      final rawRemaining = _phaseDeadline!.difference(_now());
      final remaining = _ceilRemaining(rawRemaining);
      if (remaining > Duration.zero) {
        breakTime = remaining;
        elapsedBreakTime = _phaseBaseElapsed +
            _elapsedFromRoundedRemaining(_phaseBaseRemaining, remaining);
        notifyListeners();
      } else {
        breakTime = Duration.zero;
        elapsedBreakTime = _phaseBaseElapsed + _phaseBaseRemaining;
        _phaseDeadline = null;
        timer.cancel();
        _liveActivityManager.stopLiveActivity();
        _notificationManager.showAlarmNotification(
          id: 200,
          title: "휴식 끝! 집중 시작 🔥",
          body: "휴식 시간이 완료되었습니다. 다시 한번 몰입해봅시다!",
        );
        time = targetStudyTime;
        startStudy(); // 휴식 종료 시 자동 재집중 시작
      }
    });
    notifyListeners();
  }

  // 일시정지 (pausedFocus / pausedBreak 진입)
  void pause() {
    ++_timerGeneration;
    if (currentPhase == TimerPhase.focusing) {
      currentPhase = TimerPhase.pausedFocus;
    } else if (currentPhase == TimerPhase.breaking) {
      currentPhase = TimerPhase.pausedBreak;
    }
    _timer?.cancel();
    _liveActivityManager.stopLiveActivity();
    SentryService.addBreadcrumb(
      message: 'Timer paused: $currentPhase',
      category: 'timer',
    );
    notifyListeners();
  }

  // 일시정지 해제 및 재개
  void resume() {
    if (currentPhase == TimerPhase.pausedFocus) {
      startStudy();
    } else if (currentPhase == TimerPhase.pausedBreak) {
      startBreakTime();
    } else if (currentPhase == TimerPhase.breakReady) {
      if (breakTime <= Duration.zero) {
        breakTime = getRandomDuration(minBreakTime, maxBreakTime);
        currentBreakDuration = breakTime;
      }
      startBreakTime();
    }
  }

  Future<void> scheduleRetentionNotification() async {
    final now = _now();
    final tomorrow = now.add(const Duration(days: 1));
    final scheduledTime =
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 20, 0, 0);
    final delay = scheduledTime.difference(now);

    await _notificationManager.cancelNotification(301);
    await _notificationManager.scheduleNotification(
      id: 301,
      title: "오늘 아직 몰입하지 않으셨어요! 🔥",
      body: "연속 스트릭이 깨지기 전에 25분만 집중해 볼까요? 🌱",
      delay: delay,
    );
  }

  int lastEarnedGems = 0;
  int lastEarnedExp = 0;
  int lastEarnedFocusPoints = 0;

  // 타이머 완전 종료 및 저장
  Future<RewardSettlementResult> finishSession({
    required String settlementId,
    required String rewardDay,
    required List<GoalRewardInput> goals,
  }) async {
    ++_timerGeneration;
    pause();
    _liveActivityManager.stopLiveActivity(); // 다이나믹 아일랜드 즉시 종료

    if (currentPhase == TimerPhase.focusing ||
        currentPhase == TimerPhase.pausedFocus) {
      studyAndBreakTime.add(elapsedStudyTime);
      elapsedStudyTime = Duration.zero;
      studyAndBreakTime.add(Duration.zero);
    } else if (currentPhase == TimerPhase.breaking ||
        currentPhase == TimerPhase.pausedBreak ||
        currentPhase == TimerPhase.breakReady) {
      studyAndBreakTime.add(elapsedBreakTime);
      elapsedBreakTime = Duration.zero;
    }

    final box = await Hive.openBox('settings_${getUserUid()}');
    final isCurrentDay = rewardDay == formatDate(_now());

    final int focusMinutes = getTotalStudyTime().inMinutes;

    final bool isInterval = getTotalStudyTime() > Duration.zero &&
        getTotalBreakTime() > Duration.zero;

    currentPhase = TimerPhase.idle;
    _cancelActiveTimerNotifications();

    final data = StudyData(
      date: rewardDay,
      totalStudyTime: getTotalStudyTime().toString(),
      targetedStudyTime:
          Duration(seconds: effectiveTargetGoalSeconds).toString(),
      totalBreakTime: getTotalBreakTime().toString(),
      studyAndBreakTime: List.from(studyAndBreakTime),
      focusScore: null,
    );

    final summary = SettledSessionSummary(
      settlementId: settlementId,
      rewardDay: rewardDay,
      focusedSeconds: getTotalStudyTime().inSeconds,
      goalLabels: goals
          .where((goal) => goal.attendanceGroupId == null)
          .map((goal) => goal.label.isEmpty ? goal.identity : goal.label)
          .toList(growable: false),
      groupLabels: goals
          .where((goal) => goal.attendanceGroupId != null)
          .map((goal) => goal.label.isEmpty ? goal.identity : goal.label)
          .toList(growable: false),
    );
    await sessionHistoryStore.saveIfAbsent(box, summary);
    await saveStudyData(data, settlementId: settlementId);

    if (isCurrentDay) {
      await DailyQuestStore().recordSettlement(
        settingsBox: box,
        settlementId: settlementId,
        isInterval: isInterval,
        now: _now(),
      );
    }

    final todayAccumulated = await getStudyDurationForDay(rewardDay);
    final reward = await rewardLedgerRepository.settle(
      box: box,
      input: RewardSettlementInput(
        rewardDay: rewardDay,
        settlementId: settlementId,
        cumulativeUserFocusSeconds: todayAccumulated.inSeconds,
        goals: goals,
        legacyLevel: box.get('garden_level', defaultValue: 1) as int,
        legacyExp: box.get('garden_exp', defaultValue: 0) as int,
      ),
    );
    lastEarnedGems = reward.earnedGems;
    lastEarnedExp = reward.earnedExp;
    lastEarnedFocusPoints = reward.earnedFocusPoints;

    SentryService.addBreadcrumb(
      message: 'Session finished: ${focusMinutes}min',
      category: 'timer',
      data: {
        'earnedExp': reward.earnedExp,
        'earnedGems': reward.earnedGems,
        'earnedFocusPoints': reward.earnedFocusPoints,
      },
    );
    await _analytics.logTimerComplete(
      focusMinutes: focusMinutes,
      earnedExp: reward.earnedExp,
      earnedGems: reward.earnedGems,
      earnedFocusPoints: reward.earnedFocusPoints,
    );

    // 오늘의 주간 루틴 달성 여부 체크
    try {
      final today = _now();
      final dayOfWeek = today.weekday; // 1: 월 ~ 7: 일
      final todayStrForRoutine = DateFormat('yyyy-MM-dd').format(today);

      final routineBox = await Hive.openBox('weekly_routines_${getUserUid()}');
      final routineMap = routineBox.get(dayOfWeek);
      if (routineMap != null && rewardDay == todayStrForRoutine) {
        final routine =
            WeeklyRoutine.fromMap(Map<String, dynamic>.from(routineMap));
        if (hasReachedGoal(
          focused: todayAccumulated,
          targetSeconds: routine.targetMinutes * 60,
        )) {
          final updatedRoutine = routine.copyWith(
            isCompleted: true,
            lastUpdatedDate: todayStrForRoutine,
          );
          await routineBox.put(dayOfWeek, updatedRoutine.toMap());
          debugPrint('[WeeklyRoutine] 오늘 루틴 달성 완료! (${routine.title})');
        }
      }
    } catch (e) {
      debugPrint('[WeeklyRoutine] 루틴 완료 업데이트 에러: $e');
    }

    if (rewardDay == formatDate(_now())) {
      await updateStreakOnSuccess();
    }
    await box.put('profile_sync_outbox_v1', {
      'gems': box.get('moldo_gems', defaultValue: 0) as int,
      'exp': reward.newExp,
      'level': reward.newLevel,
      'streak': box.get('current_streak', defaultValue: 0) as int,
      'lastSuccessDate': box.get('last_success_date') as String?,
    });
    unawaited(drainProfileSyncOutbox());
    await loadSettings();
    await scheduleRetentionNotification();
    time = targetStudyTime;
    breakTime = Duration.zero;
    currentBreakDuration = Duration.zero;
    studyAndBreakTime.clear();
    elapsedStudyTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    notifyListeners();
    IosHomeWidgetService.requestSyncForUser(
      uid: getUserUid(),
      fallbackNickname: currentUserDisplayName,
      renderAvatar: true,
    );
    return reward;
  }

  Future<bool> drainProfileSyncOutbox() async {
    final operation =
        _profileSyncTail.then((_) => _drainProfileSyncOutboxNow());
    _profileSyncTail = operation.then(
      (value) => value,
      onError: (_, __) => false,
    );
    return operation;
  }

  Future<bool> _drainProfileSyncOutboxNow() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    final raw = box.get('profile_sync_outbox_v1');
    if (raw is! Map) return true;
    final payload = Map<dynamic, dynamic>.from(raw);
    try {
      await _getSocialService().updateUserProfile(
        getUserUid(),
        gems: payload['gems'] as int,
        exp: payload['exp'] as int,
        level: payload['level'] as int,
        streak: payload['streak'] as int,
        lastSuccessDate: payload['lastSuccessDate'] as String?,
      );
      final latest = box.get('profile_sync_outbox_v1');
      if (latest is Map && _sameScalarMap(latest, payload)) {
        await box.delete('profile_sync_outbox_v1');
      } else {
        return false;
      }
      debugPrint('[ServerSync] 프로필 outbox 동기화 완료');
      return true;
    } on Object catch (error) {
      debugPrint('[ServerSync] 프로필 outbox 동기화 보류: $error');
      return false;
    }
  }

  bool _sameScalarMap(Map<dynamic, dynamic> left, Map<dynamic, dynamic> right) {
    return left.length == right.length &&
        left.entries.every((entry) => right[entry.key] == entry.value);
  }

  // 총 시간 계산 유틸리티
  Duration getTotalStudyTime() =>
      TimerEngine.getTotalStudyTime(studyAndBreakTime);

  Duration getTotalBreakTime() =>
      TimerEngine.getTotalBreakTime(studyAndBreakTime);

  // 오늘 총 누적 집중분 계산
  Future<int> getTodayTotalStudyMinutes() async {
    return (await getTodayTotalStudyDuration()).inMinutes;
  }

  Future<Duration> getTodayTotalStudyDuration() async {
    return getStudyDurationForDay(formatDate(_now()));
  }

  Future<Duration> getStudyDurationForDay(String day) async {
    final box = await Hive.openBox<StudyData>(getUserUid());
    final existingData = box.values.where((item) => item.date == day);
    return existingData.fold<Duration>(
      Duration.zero,
      (sum, item) => sum + stringToDuration(item.totalStudyTime),
    );
  }

  Future<bool> _hasReachedDailyGoalInCurrentRun() async {
    if (effectiveTargetGoalSeconds <= 0) return false;
    final todaySavedSeconds = (await getTodayTotalStudyDuration()).inSeconds;
    final currentSessionSeconds =
        getTotalStudyTime().inSeconds + elapsedStudyTime.inSeconds;
    final accumulatedSeconds = accumulatedFocusSecondsForGoal(
      isOneTime: activeSessionGoalIsOneTime,
      todaySavedSeconds: todaySavedSeconds,
      currentSessionSeconds: currentSessionSeconds,
    );
    return accumulatedSeconds >= effectiveTargetGoalSeconds;
  }

  // 일일 목표 학습 시간 변경 조율 (초 단위)
  Future<void> changeTargetGoalSeconds(int newSeconds) async {
    await setUserTargetGoal(max(0, newSeconds));
  }

  Future<void> changeFocusCycleSeconds(int newSeconds, {String? preset}) async {
    final current = lastSessionConfig ?? SessionConfig.defaultConfig();
    await saveSessionConfig(
      current.copyWith(
        focusSeconds: max(1, newSeconds),
        preset: preset ?? current.preset,
      ),
    );
  }

  Future<void> changeBreakRangeMinutes(int minMinutes, int maxMinutes) async {
    final current = lastSessionConfig ?? SessionConfig.defaultConfig();
    final safeMin = max(1, minMinutes);
    final safeMax = max(safeMin, maxMinutes);
    await saveSessionConfig(
      current.copyWith(breakMin: safeMin, breakMax: safeMax),
    );
  }

  Future<void> applyTimerTestPreset() async {
    final current = lastSessionConfig ?? SessionConfig.defaultConfig();
    await saveSessionConfig(
      current.copyWith(
        focusSeconds: 15,
        breakMin: 1,
        breakMax: 1,
        preset: 'test',
        autoStartBreak: true,
      ),
    );
  }

  void restoreRecoveredSession({
    required SessionRecoveryDecision decision,
    required SessionConfig config,
    required Duration restoredBreakDuration,
    required int targetGoalSeconds,
    required bool isOneTime,
  }) {
    ++_timerGeneration;
    _timer?.cancel();
    _cancelActiveTimerNotifications();
    _liveActivityManager.stopLiveActivity();
    lastSessionConfig = config;
    targetStudyTime = Duration(seconds: config.focusSeconds);
    minBreakTime = Duration(minutes: config.breakMin);
    maxBreakTime = Duration(minutes: config.breakMax);
    currentPhase = TimerPhase.values.byName(decision.phase);
    studyAndBreakTime = List<Duration>.from(decision.timeline);
    elapsedStudyTime = decision.phaseElapsedFocus;
    elapsedBreakTime = decision.phaseElapsedBreak;
    time = currentPhase == TimerPhase.pausedFocus
        ? decision.phaseRemaining
        : targetStudyTime;
    breakTime = currentPhase == TimerPhase.pausedBreak ||
            currentPhase == TimerPhase.breakReady
        ? decision.phaseRemaining
        : Duration.zero;
    currentBreakDuration = restoredBreakDuration > Duration.zero
        ? restoredBreakDuration
        : breakTime;
    _phaseDeadline = null;
    activeSessionGoalSeconds = targetGoalSeconds;
    activeSessionGoalIsOneTime = isOneTime;
    notifyListeners();
  }

  void clearRecoveredArtifacts() {
    _timer?.cancel();
    _cancelActiveTimerNotifications();
    _liveActivityManager.stopLiveActivity();
    currentPhase = TimerPhase.idle;
    studyAndBreakTime.clear();
    elapsedStudyTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    time = targetStudyTime;
    breakTime = Duration.zero;
    currentBreakDuration = Duration.zero;
    activeSessionGoalSeconds = null;
    activeSessionGoalIsOneTime = false;
    notifyListeners();
  }

  // 앱 생명주기 이벤트 감지 (백그라운드 시간 동기화)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // inactive(제어센터·알림창·전화 수신 등 일시적 비활성)는 백그라운드가 아니므로 무시.
    // 실제 백그라운드 전환(paused)만 처리한다. 사용자가 아직 시작하지 않았거나
    // 직접 일시정지한 타이머는 백그라운드 진입만으로 자동 시작/재개하지 않는다.

    if (currentPhase == TimerPhase.completed) {
      return;
    }

    if (state == AppLifecycleState.paused) {
      // 설정 화면에서 토글이 바뀌었을 수 있으므로 이미 열린 박스에서 최신값 동기 갱신
      _refreshRealtimeNotiFlag();
      // 백그라운드 진입 시점 기록
      _suspendTime = _now();
      _suspendPhase = currentPhase;
      _suspendTimeLeft = null;
      // 백그라운드에서는 Timer.periodic이 OS에 의해 스로틀링되어 부정확하게 틱한다.
      // 즉시 취소하고, 복귀 시 벽시계(_suspendTime) 기준으로만 보정한다.
      // → 이중 계산·드리프트·백그라운드 페이즈 전환 누락을 원천 차단.
      _timer?.cancel();

      if (currentPhase == TimerPhase.focusing) {
        // 마지막 틱 이후 흐른 1초 미만까지 포함하도록 절대 종료시각 기준 정확한 잔여 사용
        final rawRemaining = _phaseDeadline != null
            ? _phaseDeadline!.difference(_suspendTime!)
            : time;
        final remaining = _ceilRemaining(rawRemaining);
        time = remaining > Duration.zero ? remaining : Duration.zero;
        _suspendTimeLeft = time;
        _queueActiveTimerNotifications(() async {
          await _notificationManager.cancelActiveTimerNotifications();
          await _notificationManager.scheduleAlarmNotification(
            id: NotificationManager.backgroundFocusCompleteId,
            title: "휴식 시간이에요 ☕",
            body: "집중 완료! 잠깐 쉬어가세요.",
            delay: time,
          );
          if (realtimeNotificationEnabled) {
            await _notificationManager.showOngoingTimerNotification(
              id: NotificationManager.ongoingTimerId,
              title: "몰입 집중 진행 중 🔥",
              body: "남은 집중 시간:",
              remaining: time,
            );
          }
        });
      } else if (currentPhase == TimerPhase.breaking) {
        final rawRemaining = _phaseDeadline != null
            ? _phaseDeadline!.difference(_suspendTime!)
            : breakTime;
        final remaining = _ceilRemaining(rawRemaining);
        breakTime = remaining > Duration.zero ? remaining : Duration.zero;
        _suspendTimeLeft = breakTime;
        _queueActiveTimerNotifications(() async {
          await _notificationManager.cancelActiveTimerNotifications();
          await _notificationManager.scheduleAlarmNotification(
            id: NotificationManager.backgroundBreakCompleteId,
            title: "휴식 끝! 집중 시작 🔥",
            body: "쉬는 시간이 완료되었습니다. 다시 한번 힘을 내어 시작해봅시다!",
            delay: breakTime,
          );
          if (realtimeNotificationEnabled) {
            await _notificationManager.showOngoingTimerNotification(
              id: NotificationManager.ongoingTimerId,
              title: "랜덤 휴식 진행 중 ☕",
              body: "남은 휴식 시간:",
              remaining: breakTime,
            );
          }
        });
      }
    } else if (state == AppLifecycleState.resumed) {
      _cancelActiveTimerNotifications();
      // 2. 포그라운드 복귀 시 보정 연산
      if (_suspendTime != null &&
          _suspendTimeLeft != null &&
          _suspendPhase == currentPhase) {
        final rawDifference = _now().difference(_suspendTime!);
        final difference = Duration(seconds: rawDifference.inSeconds);
        if (currentPhase == TimerPhase.focusing) {
          if (difference >= _suspendTimeLeft!) {
            // 백그라운드 동안 이미 공부 완료 시간이 지난 경우
            elapsedStudyTime += _suspendTimeLeft!;
            time = Duration.zero;
            studyAndBreakTime.add(elapsedStudyTime);
            elapsedStudyTime = Duration.zero;
            _timer?.cancel();

            // [NEW] 집중 완료되었으므로 breakReady로 진입하여 랜덤 휴식 룰렛 노출
            currentPhase = TimerPhase.breakReady;
            hasFinishedTriggered = true;
            breakTime = getRandomDuration(minBreakTime, maxBreakTime);
            currentBreakDuration = breakTime;

            // 백그라운드에서 집중이 끝났다면 초과 경과 시간만큼 휴식 시간을 차감하고
            // 앱 복귀 시 바로 휴식을 이어간다.
            final remainingOverTime = difference - _suspendTimeLeft!;
            if (breakTime > remainingOverTime) {
              breakTime -= remainingOverTime;
              elapsedBreakTime += remainingOverTime;
              startBreakTime();
            } else {
              // 휴식 시간까지 모두 끝난 경우
              elapsedBreakTime += breakTime;
              breakTime = Duration.zero;
              studyAndBreakTime.add(elapsedBreakTime);
              elapsedBreakTime = Duration.zero;

              // 초과 시간은 새 집중에 소급하지 않는다. 복귀한 지금부터
              // 전체 집중 인터벌을 새 deadline으로 시작한다.
              time = targetStudyTime;
              hasFinishedTriggered = true;
              startStudy();
            }
          } else {
            // 시간 보정 적용 후 타이머 계속 진행
            time = _suspendTimeLeft! - difference;
            elapsedStudyTime += difference;
            startStudy();
          }
        } else if (currentPhase == TimerPhase.breaking) {
          if (difference >= _suspendTimeLeft!) {
            // 백그라운드 동안 이미 쉬는 시간이 다 끝난 경우
            elapsedBreakTime += _suspendTimeLeft!;
            breakTime = Duration.zero;

            studyAndBreakTime.add(elapsedBreakTime);
            elapsedBreakTime = Duration.zero;

            // 휴식 종료 뒤의 미관찰 시간은 집중으로 인정하지 않는다.
            // 포그라운드 복귀 시점부터 새 집중을 자동 시작한다.
            time = targetStudyTime;
            hasFinishedTriggered = true;
            startStudy();
          } else {
            // 시간 보정 적용 후 휴식 타이머 계속 진행
            breakTime = _suspendTimeLeft! - difference;
            elapsedBreakTime += difference;
            startBreakTime();
          }
        }
      }
      // 상태 초기화
      _suspendTime = null;
      _suspendTimeLeft = null;
      _suspendPhase = null;
      notifyListeners();
    }
  }

  // --- 기존의 데이터 관리 및 문자열 유틸 함수 유지 ---
  String getUserUid() {
    return currentUserUid;
  }

  Duration stringToDuration(String input) =>
      TimerEngine.stringToDuration(input);

  String durationToString(Duration duration) =>
      TimerEngine.durationToString(duration);

  Future<void> saveStudyData(
    StudyData data, {
    required String settlementId,
  }) async {
    final settingsBox = await Hive.openBox('settings_${getUserUid()}');
    final projectionKey = 'study_projection_v1_$settlementId';
    final storedProjection = settingsBox.get(projectionKey);
    if (storedProjection is Map && storedProjection['committed'] == true) {
      return;
    }
    final box = await Hive.openBox<StudyData>(getUserUid());
    final existingData = box.values.where((item) => item.date == data.date);
    final oldData = existingData.firstOrNull;
    final oldDataKey = oldData == null
        ? null
        : box.keyAt(box.values.toList().indexOf(oldData));
    final before = oldData == null ? null : _studyDataToMap(oldData);
    final after = storedProjection is Map
        ? Map<dynamic, dynamic>.from(storedProjection['after'] as Map)
        : _studyDataToMap(
            oldData == null
                ? data
                : StudyData(
                    date: data.date,
                    targetedStudyTime: data.targetedStudyTime,
                    totalStudyTime: durationToString(
                      stringToDuration(oldData.totalStudyTime) +
                          stringToDuration(data.totalStudyTime),
                    ),
                    totalBreakTime: durationToString(
                      stringToDuration(oldData.totalBreakTime) +
                          stringToDuration(data.totalBreakTime),
                    ),
                    studyAndBreakTime: [
                      ...oldData.studyAndBreakTime,
                      ...data.studyAndBreakTime,
                    ],
                    focusScore: oldData.focusScore,
                  ),
          );
    final expectedBefore =
        storedProjection is Map ? storedProjection['before'] as Map? : before;
    if (storedProjection is! Map) {
      await settingsBox.put(projectionKey, {
        'committed': false,
        'before': before,
        'after': after,
      });
    }

    final current = oldData == null ? null : _studyDataToMap(oldData);
    if (!_sameStudyDataMap(current, after)) {
      if (!_sameStudyDataMap(current, expectedBefore)) {
        throw StateError('공부 기록 정산 상태가 예상과 다릅니다: $settlementId');
      }
      final projected = _studyDataFromMap(after);
      if (oldDataKey == null) {
        await box.add(projected);
      } else {
        await box.put(oldDataKey, projected);
      }
    }
    await settingsBox.put(projectionKey, {
      'committed': true,
      'before': expectedBefore,
      'after': after,
    });
    final projectionKeys = settingsBox.keys
        .whereType<String>()
        .where((key) => key.startsWith('study_projection_v1_'))
        .toList()
      ..sort();
    final expiredProjectionCount =
        projectionKeys.length > 500 ? projectionKeys.length - 500 : 0;
    for (final expired in projectionKeys.take(expiredProjectionCount)) {
      await settingsBox.delete(expired);
    }
  }

  Map<String, dynamic> _studyDataToMap(StudyData data) => {
        'date': data.date,
        'totalStudyTime': data.totalStudyTime,
        'targetedStudyTime': data.targetedStudyTime,
        'totalBreakTime': data.totalBreakTime,
        'studyAndBreakTime': data.studyAndBreakTime
            .map((duration) => duration.inMicroseconds)
            .toList(growable: false),
        'focusScore': data.focusScore,
      };

  StudyData _studyDataFromMap(Map<dynamic, dynamic> map) => StudyData(
        date: map['date'] as String,
        totalStudyTime: map['totalStudyTime'] as String,
        targetedStudyTime: map['targetedStudyTime'] as String,
        totalBreakTime: map['totalBreakTime'] as String,
        studyAndBreakTime: (map['studyAndBreakTime'] as Iterable)
            .map((value) => Duration(microseconds: value as int))
            .toList(growable: false),
        focusScore: map['focusScore'] as int?,
      );

  bool _sameStudyDataMap(Map<dynamic, dynamic>? left, Object? right) {
    if (left == null || right is! Map) return left == null && right == null;
    const scalarKeys = [
      'date',
      'totalStudyTime',
      'targetedStudyTime',
      'totalBreakTime',
      'focusScore',
    ];
    if (scalarKeys.any((key) => left[key] != right[key])) return false;
    final leftTimeline = (left['studyAndBreakTime'] as Iterable).toList();
    final rightTimeline = (right['studyAndBreakTime'] as Iterable).toList();
    if (leftTimeline.length != rightTimeline.length) return false;
    for (var index = 0; index < leftTimeline.length; index++) {
      if (leftTimeline[index] != rightTimeline[index]) return false;
    }
    return true;
  }

  Duration getRandomDuration(Duration min, Duration max) =>
      TimerEngine.getRandomDuration(min, max);

  String formatDuration(Duration duration) {
    String hours =
        duration.inHours > 0 ? '${duration.inHours}${'common.hour'.tr()} ' : '';
    String minutes = duration.inMinutes % 60 > 0
        ? '${duration.inMinutes % 60}${'common.minute'.tr()} '
        : '';
    String seconds = duration.inSeconds % 60 > 0
        ? '${duration.inSeconds % 60}${'common.second'.tr()}'
        : '0${'common.second'.tr()}';
    return '$hours$minutes$seconds'.trim();
  }

  String formatDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date).toString();
  }

  // 누적 집중일 수 가져오기 (비동기)
  Future<int> getAccumulatedFocusDays() async {
    final box = await Hive.openBox<StudyData>(getUserUid());
    return box.length;
  }

  // 경험치 기반의 단일 레벨 정보 반환 (스트릭 베네핏 및 동적 최종 목표 계산)
  Future<Map<String, dynamic>> getProgressRoadmap() async {
    final uid = getUserUid();
    final box = await Hive.openBox('settings_$uid');
    final int currentLevel = box.get('garden_level', defaultValue: 1) as int;
    final int currentExp = box.get('garden_exp', defaultValue: 0) as int;
    final int targetGoalSeconds = await personalGoalStore.read(box);
    final int targetGoalMinutes = targetGoalSeconds ~/ 60;

    // 1. 스트릭 베네핏에 따른 가상 누적일 계산 (단, 레벨은 currentLevel 고정이고 progressPercent와 footerText만 경험치 기반으로)
    int bonusDays = 0;
    if (currentStreak >= 7) {
      bonusDays = 3;
    } else if (currentStreak >= 5) {
      bonusDays = 2;
    } else if (currentStreak >= 3) {
      bonusDays = 1;
    }

    String levelName = 'roadmap.level_${currentLevel}_name';
    int level = currentLevel;

    // 2. 레벨 코칭 인터벌.
    // 하루 총 목표는 사용자가 정하지만, 한 번에 집중하는 시간은 성장 레벨이 정한다.
    const Map<int, int> coachedMinutesByLevel = {
      1: 25,
      2: 30,
      3: 35,
      4: 45,
      5: 50,
    };
    int recommendedMinutes = coachedMinutesByLevel[level] ?? 25;

    // 하루 목표가 인터벌보다 짧은 특수 상황만 안전하게 클램프한다.
    if (targetGoalMinutes > 0 && recommendedMinutes > targetGoalMinutes) {
      recommendedMinutes = targetGoalMinutes;
    }
    recommendedMinutes = (recommendedMinutes / 5).round() * 5;
    if (targetGoalMinutes >= 10 && recommendedMinutes > targetGoalMinutes) {
      recommendedMinutes = (targetGoalMinutes / 5).floor() * 5;
    }
    if (recommendedMinutes < 10) recommendedMinutes = 10;

    return {
      'level': level,
      'levelName': levelName,
      'recommendedDuration': Duration(minutes: recommendedMinutes),
      'currentExp': currentExp,
      'neededExp': GardenEngine.neededExp(level),
      'bonusDays': bonusDays,
    };
  }

  SocialService _getSocialService() {
    return SocialServiceFactory.create();
  }
}
