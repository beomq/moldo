import 'dart:async';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/data/service/item_sync.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/live_activity_manager.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/model/weekly_routine.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/timer_catch_up.dart';
import 'package:moldo/timer/timer_engine.dart';
import 'package:moldo/timer/timer_snapshot.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/daily_progress.dart';
import 'package:moldo/timer/group_focus_store.dart';
import 'package:moldo/timer/personal_goal_store.dart';
import 'package:moldo/timer/reward_engine.dart';
import 'package:moldo/timer/reward_ledger.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/streak.dart';
import 'package:moldo/garden/garden_engine.dart';
import 'package:moldo/core/analytics_service.dart';
import 'package:moldo/core/sentry_service.dart';

const _goalReachedTitle = "오늘 목표 달성!";
const _goalReachedBody = "오늘 총 몰두 목표를 채웠습니다. 기록을 마무리해 주세요.";
const _breakStartTitle = "휴식 시간이에요 ☕";
const _breakStartBody = "집중 완료! 잠깐 쉬어가세요.";
const _breakEndTitle = "휴식 끝! 집중 시작 🔥";

class TimerViewModel extends ChangeNotifier with WidgetsBindingObserver {
  final NotificationManager _notificationManager = NotificationManager();
  final LiveActivityManager _liveActivityManager = LiveActivityManager();
  final AnalyticsService _analytics = AnalyticsService();
  final DateTime Function() _now;
  // 로그인 계정마다 화면과 타이머를 새로 만든다. 이전 타이머의 저장소는
  // 정산 도중 로그아웃하거나 다른 계정으로 바뀌어도 따라 바뀌지 않는다.
  final String _uid = currentUserUid;
  bool _disposed = false;
  bool get isCurrentUser => !_disposed && _uid == currentUserUid;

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

  // 마감과 현재 시각의 차이로 앱이 멈춰 있던 시간까지 반영한다.
  DateTime? _phaseDeadline;
  DateTime? get phaseDeadline => _phaseDeadline;
  late DateTime _lastCountedAt;
  Duration _phaseBaseElapsed = Duration.zero;
  Duration _phaseBaseRemaining = Duration.zero;
  // 집중이 끝나면 이어질 휴식. 화면이 꺼져 있어도 휴식 종료를 예약할 수 있도록
  // 집중을 시작할 때 정한다.
  Duration _plannedBreak = Duration.zero;
  bool _isInBackground = false;
  int _timerGeneration = 0;
  Future<void> _notificationTail = Future.value();
  Future<bool> _profileSyncTail = Future.value(true);

  /// 남은 시간이 1초 줄 때마다 바뀐다. 매초 화면 전체를 다시 만들지 않도록
  /// [notifyListeners]는 단계나 설정이 바뀔 때만 부른다.
  final ValueNotifier<int> secondTicks = ValueNotifier(0);

  // 실시간(진행 중) 알림 허용 여부 (사용자 토글). 기본 ON.
  bool realtimeNotificationEnabled = true;

  int targetGoalSeconds = 120 * 60;
  int? activeSessionGoalSeconds;
  bool activeSessionGoalIsOneTime = false;
  int? activeSessionDailyGoalSeconds;
  int get effectiveTargetGoalSeconds =>
      activeSessionGoalSeconds ?? targetGoalSeconds;
  int get targetGoalMinutes => effectiveTargetGoalSeconds ~/ 60;
  String? _activeSessionDay;
  SessionGoal? _activeGroupGoal;

  /// 목표를 채운 시간을 세는 날. 자정을 넘겨도 세션을 시작한 날로 센다.
  String get goalDay => _activeSessionDay ?? formatDate(_now());

  /// 달성률에 쓰는 목표. 집중 중에는 시작할 때 정한 목표를 쓰고, 모임으로 집중할
  /// 때는 자동 종료와 달리 시작할 때의 내 하루 목표를 쓴다. 집중하기 전에는 오늘
  /// 저장된 내 하루 목표다.
  int get progressGoalSeconds {
    final boxName = 'settings_${getUserUid()}';
    if (activeSessionGoalSeconds != null || !Hive.isBoxOpen(boxName)) {
      return activeSessionDailyGoalSeconds ?? effectiveTargetGoalSeconds;
    }
    return personalGoalStore.readDay(Hive.box<dynamic>(boxName), goalDay) ??
        effectiveTargetGoalSeconds;
  }

  int currentStreak = 0;
  String currentTheme = 'default';

  TimerViewModel({DateTime Function()? now, SocialService? socialService})
      : _now = now ?? DateTime.now,
        _socialService = socialService {
    WidgetsBinding.instance.addObserver(this);
    _notificationManager.init();
    // 최근 타이머 설정까지 읽어야 저장된 세션을 덮어쓰지 않고 이어갈 수 있다.
    unawaited(
      ready.onError(
        (Object error, stackTrace) =>
            SentryService.captureException(error, stackTrace: stackTrace),
      ),
    );
  }

  Future<void>? _ready;

  /// 설정을 다 읽으면 끝난다. 읽지 못했으면 다음에 부를 때 새로 읽는다.
  Future<void> get ready => _ready ??= _loadSaved();

  Future<void> _loadSaved() async {
    try {
      await Future.wait([loadSettings(), loadSessionConfig()]);
    } on Object {
      _ready = null;
      rethrow;
    }
  }

  final SocialService? _socialService;

  Future<void> loadSettings() async {
    if (!isCurrentUser) return;
    // 집중이 끝나는 순간 기다리지 않고 목표 달성을 판단할 수 있게 열어 둔다.
    await Hive.openBox<StudyData>(getUserUid());
    targetGoalSeconds = await getUserTargetGoal();
    currentStreak = await getCurrentStreak();
    final box = await Hive.openBox('settings_${getUserUid()}');
    currentTheme = box.get('current_theme', defaultValue: 'default') as String;
    realtimeNotificationEnabled =
        box.get('realtime_notification_enabled', defaultValue: true) as bool;
    if (isCurrentUser) notifyListeners();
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
    if (saved != null) {
      lastSessionConfig =
          SessionConfig.fromMap(Map<String, dynamic>.from(saved))
              .copyWith(autoStartBreak: true);
    } else {
      final coachedFocus = await getCoachedFocusDuration();
      lastSessionConfig = SessionConfig.defaultConfig().copyWith(
        focusSeconds: coachedFocus.inSeconds,
        breakMin: _defaultBreakMinFor(coachedFocus),
        breakMax: _defaultBreakMaxFor(coachedFocus),
      );
    }
    targetStudyTime = Duration(seconds: lastSessionConfig!.focusSeconds);
    minBreakTime = Duration(minutes: lastSessionConfig!.breakMin);
    maxBreakTime = Duration(minutes: lastSessionConfig!.breakMax);
    if (currentPhase == TimerPhase.idle) time = targetStudyTime;
    if (isCurrentUser) notifyListeners();
  }

  // 이미 열린 사용자 설정 박스에서 실시간 알림 토글 최신값을 동기 갱신
  void _refreshRealtimeNotiFlag() {
    final boxName = 'settings_${getUserUid()}';
    if (Hive.isBoxOpen(boxName)) {
      realtimeNotificationEnabled = Hive.box(boxName)
          .get('realtime_notification_enabled', defaultValue: true) as bool;
    }
  }

  // SessionConfig 저장 및 반영
  Future<void> saveSessionConfig(SessionConfig config) async {
    lastSessionConfig = config;
    final box = await Hive.openBox('settings_${getUserUid()}');
    await box.put('last_session_config', config.toMap());

    targetStudyTime = Duration(seconds: config.focusSeconds);
    minBreakTime = Duration(minutes: config.breakMin);
    maxBreakTime = Duration(minutes: config.breakMax);
    if (currentPhase == TimerPhase.idle) time = targetStudyTime;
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
    await personalGoalStore.write(box, seconds, day: formatDate(_now()));
    await loadSettings();
    IosHomeWidgetService.requestSyncForUser(
      uid: getUserUid(),
      fallbackNickname: currentUserDisplayName,
    );
  }

  /// 집중을 시작한 날의 목표를 남긴다. 이미 있으면 그대로 둔다.
  Future<void> rememberGoalForDay(String day) async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    await personalGoalStore.saveDayIfAbsent(box, day);
  }

  /// [dailyGoalSeconds]는 [seconds] 대신 달성률에만 쓰는 내 하루 목표다.
  /// [groupGoal]이 있으면 목표를 채웠는지를 그 모임에서 집중한 시간으로만 센다.
  void applyActiveSessionGoal(
    int seconds, {
    required bool isOneTime,
    String? day,
    int? dailyGoalSeconds,
    SessionGoal? groupGoal,
  }) {
    activeSessionGoalSeconds = seconds;
    activeSessionDailyGoalSeconds = dailyGoalSeconds;
    _activeSessionDay = day;
    _activeGroupGoal = groupGoal;
    activeSessionGoalIsOneTime = isOneTime;
    notifyListeners();
  }

  void clearActiveSessionGoal() {
    _forgetActiveGoal();
    notifyListeners();
  }

  void _forgetActiveGoal() {
    activeSessionGoalSeconds = null;
    _activeSessionDay = null;
    activeSessionGoalIsOneTime = false;
    activeSessionDailyGoalSeconds = null;
    _activeGroupGoal = null;
  }

  // 현재 스트릭 가져오기
  Future<int> getCurrentStreak() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    return visibleStreak(
      _readStreak(box),
      today: formatDate(DateTime.now()),
    );
  }

  // 집중한 날을 스트릭에 반영
  Future<void> updateStreakOnSuccess(String day) async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    final streak = extendStreak(_readStreak(box), day: day);
    // 두 값은 함께 읽히므로 한 번에 쓴다.
    await box.putAll({
      pendingPurchasesKey:
          queuedProgress(box, day: day, focusDay: day, opId: 'streak-$day'),
      'current_streak': streak.count,
      'last_success_date': streak.lastDay,
    });
  }

  Streak _readStreak(Box<dynamic> box) => (
        count: box.get('current_streak', defaultValue: 0) as int,
        lastDay: box.get('last_success_date') as String?,
      );

  @override
  void dispose() {
    _disposed = true;
    ++_timerGeneration;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _liveActivityManager.stopLiveActivity();
    secondTicks.dispose();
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
    _forgetActiveGoal();
    loadSettings();
  }

  void _restoreFocusRhythm() {
    final rhythm = lastSessionConfig;
    if (activeSessionGoalIsOneTime && rhythm != null) {
      targetStudyTime = Duration(seconds: rhythm.focusSeconds);
    }
    time = targetStudyTime;
  }

  // 타이머 세션 초기화 (대기 상태로 롤백)
  void reset() {
    ++_timerGeneration;
    _timer?.cancel();
    _phaseDeadline = null;
    _liveActivityManager.stopLiveActivity();
    _notificationManager.cancelActiveTimerNotifications();
    SentryService.addBreadcrumb(message: 'Timer reset', category: 'timer');
    _analytics.logTimerCancel(elapsedMinutes: getTotalStudyTime().inMinutes);

    _restoreFocusRhythm();
    breakTime = Duration.zero;
    currentBreakDuration = Duration.zero;
    hasFinishedTriggered = false;
    currentPhase = TimerPhase.idle;
    studyAndBreakTime.clear();
    elapsedStudyTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    _forgetActiveGoal();

    notifyListeners();
  }

  // 새 구간을 준비할 때만 이번 목표까지 남은 만큼 줄인다. 일시정지를
  // 풀 때는 이미 정해 둔 구간과 정확한 잔여 시간을 그대로 이어 간다.
  void _prepareFocusInterval() {
    if (activeSessionGoalIsOneTime) {
      final left = effectiveTargetGoalSeconds - getTotalStudyTime().inSeconds;
      targetStudyTime =
          Duration(seconds: left.clamp(0, targetStudyTime.inSeconds));
    }
    time = targetStudyTime;
  }

  // 공부 시작 (focusing 진입)
  void startStudy() {
    unawaited(
      _changeEveningReminder(
        () => _notificationManager
            .cancelNotification(NotificationManager.eveningReminderId),
      ),
    );
    // 기록은 집중과 휴식이 번갈아 쌓인다. 휴식을 어느 상태에서 끝내더라도
    // 휴식 한 칸을 닫아야 다음 집중이 휴식으로 세어지지 않는다.
    final endsBreak = currentPhase == TimerPhase.breaking ||
        currentPhase == TimerPhase.pausedBreak ||
        currentPhase == TimerPhase.breakReady;
    if (endsBreak && studyAndBreakTime.isNotEmpty) {
      studyAndBreakTime.add(elapsedBreakTime);
      elapsedBreakTime = Duration.zero;
      breakTime = Duration.zero;
    }
    if (currentPhase == TimerPhase.idle ||
        (time <= Duration.zero && currentPhase != TimerPhase.pausedFocus)) {
      _prepareFocusInterval();
    }

    currentPhase = TimerPhase.focusing;
    _plannedBreak = getRandomDuration(minBreakTime, maxBreakTime);
    SentryService.addBreadcrumb(
      message: 'Study started: ${targetStudyTime.inMinutes}min',
      category: 'timer',
    );
    if (elapsedStudyTime == Duration.zero && time == targetStudyTime) {
      _analytics.logTimerStart(focusMinutes: targetStudyTime.inMinutes);
    }
    _beginPhase(elapsed: elapsedStudyTime, remaining: time);
  }

  // 휴식 시작 (breaking 진입)
  void startBreakTime() {
    if (_phaseDeadline != null && _finishGoalBeforeTick(_exactRemaining())) {
      return;
    }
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
    if (elapsedBreakTime == Duration.zero) {
      _analytics.logRestBreakTaken(breakMinutes: breakTime.inMinutes);
    }
    _beginPhase(elapsed: elapsedBreakTime, remaining: breakTime);
  }

  /// 현재 페이즈의 종료 시각을 정하고 시계를 돌린다.
  void _beginPhase({required Duration elapsed, required Duration remaining}) {
    ++_timerGeneration;
    _phaseBaseElapsed = elapsed;
    // 마감은 멈출 때 남은 시간 그대로, 표시와 기록은 기존 정수 초 기준이다.
    _phaseBaseRemaining = TimerEngine.ceilToWholeSecond(remaining);
    _lastCountedAt = _now();
    _phaseDeadline = _lastCountedAt.add(remaining);
    _applyRemaining(_phaseBaseRemaining);
    _showLiveActivity();
    _scheduleTick();
    notifyListeners();
  }

  void _showLiveActivity() {
    _refreshRealtimeNotiFlag();
    if (!realtimeNotificationEnabled) {
      _liveActivityManager.stopLiveActivity();
      return;
    }
    final isFocusing = currentPhase == TimerPhase.focusing;
    _liveActivityManager.startLiveActivity(
      title: isFocusing ? "몰입 집중 중 🔥" : "랜덤 휴식 시간 ☕",
      remainingSeconds: _remaining().inSeconds,
      isStudying: isFocusing,
      breakAfter:
          isFocusing && !_reachesGoalAtDeadline() ? _plannedBreak : null,
    );
  }

  Duration _remaining() => TimerEngine.ceilToWholeSecond(_exactRemaining());

  Duration _exactRemaining() {
    final now = _now();
    // 기기 시계가 마지막으로 센 때보다 이르면 마감도 그만큼 앞당긴다.
    // 남은 시간만 제한하면 시계가 따라잡기 전까지 타이머가 멎는다.
    if (now.isBefore(_lastCountedAt)) {
      _phaseDeadline = _phaseDeadline!.subtract(_lastCountedAt.difference(now));
    }
    _lastCountedAt = now;
    final remaining = _phaseDeadline!.difference(now);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// 남은 시간이 정수 초가 되는 순간에 깨어나 표시와 종료가 늦지 않게 한다.
  void _scheduleTick() {
    _timer?.cancel();
    final raw = _phaseDeadline!.difference(_now());
    final millis = raw <= Duration.zero
        ? 0
        : ((raw.inMicroseconds - 1) % Duration.microsecondsPerSecond) ~/
                Duration.microsecondsPerMillisecond +
            1;
    _timer = Timer(Duration(milliseconds: millis), _onTick);
  }

  void _onTick() {
    final deadline = _phaseDeadline;
    final remaining = _remaining();
    if (remaining > Duration.zero) {
      _applyRemaining(remaining);
      if (_phaseDeadline != deadline) _showLiveActivity();
      _scheduleTick();
      secondTicks.value++;
    } else if (currentPhase == TimerPhase.focusing) {
      _finishFocus();
    } else {
      _finishBreak();
    }
  }

  void _applyRemaining(Duration remaining) {
    final elapsed = _phaseBaseElapsed +
        _phaseBaseRemaining -
        TimerEngine.ceilToWholeSecond(remaining);
    if (currentPhase == TimerPhase.focusing) {
      time = remaining;
      elapsedStudyTime = elapsed;
    } else {
      breakTime = remaining;
      elapsedBreakTime = elapsed;
    }
  }

  // 화면을 켜 둔 채 집중이 끝났을 때
  void _finishFocus() {
    _closeFocus();
    _liveActivityManager.stopLiveActivity();
    hasFinishedTriggered = true;
    if (_reachesGoal(getTotalStudyTime())) {
      currentPhase = TimerPhase.completed;
      _notificationManager.showNotification(
        id: 101,
        title: _goalReachedTitle,
        body: _goalReachedBody,
      );
      notifyListeners();
      return;
    }

    // 랜덤 휴식 시간을 룰렛으로 보여 준 뒤 자동으로 휴식을 시작한다.
    currentPhase = TimerPhase.breakReady;
    breakTime = _plannedBreak;
    currentBreakDuration = _plannedBreak;
    _notificationManager.showAlarmNotification(
      id: 100,
      title: _breakStartTitle,
      body: _breakStartBody,
    );
    final generation = ++_timerGeneration;
    _timer = Timer(const Duration(milliseconds: 1200), () {
      if (generation == _timerGeneration &&
          currentPhase == TimerPhase.breakReady) {
        startBreakTime();
      }
    });
    notifyListeners();
  }

  // 화면을 켜 둔 채 휴식이 끝났을 때. 이어서 다음 집중을 시작한다.
  void _finishBreak() {
    breakTime = Duration.zero;
    elapsedBreakTime = _phaseBaseElapsed + _phaseBaseRemaining;
    _liveActivityManager.stopLiveActivity();
    _notificationManager.showAlarmNotification(
      id: 200,
      title: _breakEndTitle,
      body: "휴식 시간이 완료되었습니다. 다시 한번 몰입해봅시다!",
    );
    time = Duration.zero;
    startStudy();
  }

  void _closeFocus() {
    _timer?.cancel();
    studyAndBreakTime.add(_phaseBaseElapsed + _phaseBaseRemaining);
    time = Duration.zero;
    elapsedStudyTime = Duration.zero;
    _phaseDeadline = null;
  }

  // 마감과 버튼이 겹치면 다음 틱을 기다리지 않고 같은 완료 경로로 보낸다.
  bool _finishGoalBeforeTick(Duration remaining) {
    if (currentPhase != TimerPhase.focusing ||
        remaining > Duration.zero ||
        !_reachesGoalAtDeadline()) {
      return false;
    }
    _finishFocus();
    return true;
  }

  // 일시정지 (pausedFocus / pausedBreak 진입)
  void pause() {
    ++_timerGeneration;
    // 마지막 틱부터 멈추기까지의 시간도 다음 마감에 반영한다.
    if (_phaseDeadline != null) {
      final remaining = _exactRemaining();
      if (_finishGoalBeforeTick(remaining)) return;
      _applyRemaining(remaining);
    }
    if (currentPhase == TimerPhase.focusing) {
      currentPhase = TimerPhase.pausedFocus;
    } else if (currentPhase == TimerPhase.breaking) {
      currentPhase = TimerPhase.pausedBreak;
    }
    _timer?.cancel();
    _phaseDeadline = null;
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
    }
  }

  /// 집중을 마친 [uid]에게 다음 날 저녁 알림을 예약한다.
  Future<void> scheduleRetentionNotification(String uid) {
    return _changeEveningReminder(() async {
      // 정산하는 사이에 로그아웃했으면 지운 알림을 되살리지 않는다.
      if (!isCurrentUser || _uid != uid) return;
      final now = DateTime.now();
      final tomorrow = now.add(const Duration(days: 1));
      final scheduledTime =
          DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 20, 0, 0);
      final delay = scheduledTime.difference(now);

      const id = NotificationManager.eveningReminderId;
      await _notificationManager.cancelNotification(id);
      await _notificationManager.scheduleNotification(
        id: id,
        title: "오늘 아직 몰입하지 않으셨어요! 🔥",
        body: "연속 스트릭이 깨지기 전에 25분만 집중해 볼까요? 🌱",
        delay: delay,
      );
    });
  }

  /// 앞선 알림의 일이 늦어도 예약과 취소는 부른 순서대로 한다. 알림 때문에
  /// 타이머가 멈추지 않게 실패는 여기서 끝낸다.
  Future<void> _changeEveningReminder(Future<void> Function() change) async {
    try {
      await updateReminder(change);
    } on Object catch (error) {
      debugPrint('[Timer] 저녁 알림 변경 실패: $error');
    }
  }

  int lastEarnedGems = 0;
  int lastEarnedExp = 0;
  int lastEarnedFocusPoints = 0;

  Future<void> _checkDailyQuestReset(Box box) async {
    final todayStr = formatDate(DateTime.now());
    final lastDate =
        box.get('daily_quest_completed_date', defaultValue: '') as String;
    if (lastDate != todayStr) {
      await box.put('daily_quest_completed_date', todayStr);
      await box.put('quest_claimed_1', false);
      await box.put('quest_claimed_2', false);
      await box.put('quest_claimed_3', false);
      await box.put('quest_progress_1', 0);
      await box.put('quest_progress_2', 0);
      await box.put('quest_progress_3', 0);
    }
  }

  /// 계정이 바뀌면 null을 돌려준다. 정산 중인 스냅샷은 원래 계정이 다시
  /// 열릴 때 같은 정산 번호로 마저 처리한다.
  Future<RewardSettlementResult?> finishSession({
    required String settlementId,
    required String rewardDay,
    required List<GoalRewardInput> goals,
  }) async {
    if (!isCurrentUser) return null;
    final uid = getUserUid();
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
    } else if (currentPhase == TimerPhase.completed) {
      // 목표를 채워 끝난 집중에는 휴식이 없다. 빈 칸을 닫아 짝을 맞춘다.
      studyAndBreakTime.add(Duration.zero);
    }

    final box = await Hive.openBox('settings_$uid');
    if (!isCurrentUser) return null;
    final isCurrentDay = rewardDay == formatDate(DateTime.now());
    if (isCurrentDay) {
      await _checkDailyQuestReset(box);
      await personalGoalStore.saveDayIfAbsent(box, rewardDay);
    }

    final int focusMinutes = getTotalStudyTime().inMinutes;

    final bool isInterval = getTotalStudyTime() > Duration.zero &&
        getTotalBreakTime() > Duration.zero;

    currentPhase = TimerPhase.idle;
    _notificationManager.cancelActiveTimerNotifications();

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
    if (!isCurrentUser) return null;

    const questSettlementsKey = 'quest_settlements_v1';
    final questSettlements = Set<String>.from(
      box.get(questSettlementsKey) as Iterable? ?? const [],
    );
    if (isCurrentDay && questSettlements.add(settlementId)) {
      final qProg1 = box.get('quest_progress_1', defaultValue: 0) as int;
      final qProg2 = box.get('quest_progress_2', defaultValue: 0) as int;
      final qProg3 = box.get('quest_progress_3', defaultValue: 0) as int;
      await box.putAll({
        'quest_progress_1': qProg1 + focusMinutes,
        'quest_progress_2': qProg2 + 1,
        'quest_progress_3': qProg3 + (isInterval ? 1 : 0),
        questSettlementsKey: questSettlements
            .toList(growable: false)
            .skip(max(0, questSettlements.length - 500))
            .toList(growable: false),
      });
    }

    final todayAccumulated = await getStudyDurationForDay(rewardDay);
    if (!isCurrentUser) return null;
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

    if (!isCurrentUser) return null;
    // 오늘의 주간 루틴 달성 여부 체크
    try {
      final today = DateTime.now();
      final dayOfWeek = today.weekday; // 1: 월 ~ 7: 일
      final todayStrForRoutine = DateFormat('yyyy-MM-dd').format(today);

      final routineBox = await Hive.openBox('weekly_routines_$uid');
      final routineMap = routineBox.get(dayOfWeek);
      if (routineMap != null && rewardDay == todayStrForRoutine) {
        final routine =
            WeeklyRoutine.fromMap(Map<String, dynamic>.from(routineMap));
        if (hasReachedGoal(
          focused: await getGoalFocusForDay(rewardDay),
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

    if (!isCurrentUser) return null;
    await updateStreakOnSuccess(rewardDay);
    await box.put('profile_sync_outbox_v1', {
      'gems': box.get('moldo_gems', defaultValue: 0) as int,
      'exp': box.get('garden_exp') as int,
      'level': box.get('garden_level') as int,
      'streak': box.get('current_streak', defaultValue: 0) as int,
      'lastSuccessDate': box.get('last_success_date') as String?,
    });
    unawaited(drainProfileSyncOutbox());
    await loadSettings();
    if (!isCurrentUser) return null;
    // 앞서 줄 선 다른 알림의 일이 늦어도 정산은 기다리지 않는다.
    unawaited(scheduleRetentionNotification(uid));
    _restoreFocusRhythm();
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

  /// 대기 중인 진행 상황을 올린다. 다른 동기화를 미뤄야 할 때만 false다.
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
    if (!isCurrentUser) return false;
    final uid = getUserUid();
    final box = await Hive.openBox('settings_$uid');
    if (!isCurrentUser) return false;
    final raw = box.get('profile_sync_outbox_v1');
    // 서버 프로필을 읽기 전이면 남겨 둔다. 출석 같은 다른 동기화는 막지 않는다.
    if (raw is! Map || isServerProfileUnread(box)) return true;
    // 대기열은 보낼 것이 있다는 표시다. 그 뒤에 서버 기록을 더하거나 젬을 썼을
    // 수 있으므로 값은 보내는 시점의 저장소에서 읽는다.
    final payload = Map<dynamic, dynamic>.from(raw);
    try {
      await _getSocialService().updateUserProfile(
        uid,
        gems: box.get('moldo_gems', defaultValue: 0) as int,
        exp: box.get('garden_exp', defaultValue: 0) as int,
        level: box.get('garden_level', defaultValue: 1) as int,
        streak: box.get('current_streak', defaultValue: 0) as int,
        lastSuccessDate: box.get('last_success_date') as String?,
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
    return getStudyDurationForDay(formatDate(DateTime.now()));
  }

  Future<Duration> getStudyDurationForDay(String day) async {
    await Hive.openBox<StudyData>(getUserUid());
    return _savedFocus((item) => item.date == day);
  }

  /// 그날 목표를 두고 집중한 시간. 목표가 없는 집중은 달성률에 넣지 않는다.
  Future<Duration> getGoalFocusForDay(String day) async {
    await Hive.openBox<StudyData>(getUserUid());
    return _savedGoalFocus(day);
  }

  Duration _savedGoalFocus(String day) =>
      _savedFocus((item) => item.date == day && item.hasGoal);

  /// 이번 목표에 이미 저장된 집중. 모임으로 집중할 때는 출석과 같은 그 모임의
  /// 기록이고, 모르는 만큼은 세지 않아 목표보다 일찍 끝나지 않는다.
  int _savedSecondsForActiveGoal() {
    final group = _activeGroupGoal;
    if (group == null) return _savedGoalFocus(goalDay).inSeconds;
    final boxName = 'settings_${getUserUid()}';
    if (!Hive.isBoxOpen(boxName)) return 0;
    final saved = groupFocusStore.read(Hive.box<dynamic>(boxName), goalDay);
    return saved[group.groupId] ?? 0;
  }

  Duration _savedFocus(bool Function(StudyData item) test) {
    final uid = getUserUid();
    if (!Hive.isBoxOpen(uid)) return Duration.zero;
    return Hive.box<StudyData>(uid).values.where(test).fold(
          Duration.zero,
          (sum, item) => sum + stringToDuration(item.totalStudyTime),
        );
  }

  bool _reachesGoalAtDeadline() => _reachesGoal(
      getTotalStudyTime() + _phaseBaseElapsed + _phaseBaseRemaining);

  bool _reachesGoal(Duration sessionFocus) {
    if (effectiveTargetGoalSeconds <= 0) return false;
    final accumulatedSeconds = accumulatedFocusSecondsForGoal(
      isOneTime: activeSessionGoalIsOneTime,
      todaySavedSeconds: _savedSecondsForActiveGoal(),
      currentSessionSeconds: sessionFocus.inSeconds,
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

  bool get _isBreak =>
      currentPhase == TimerPhase.breakReady ||
      currentPhase == TimerPhase.breaking ||
      currentPhase == TimerPhase.pausedBreak;

  /// 지금 단계에서 남은 시간.
  Duration get phaseRemaining =>
      TimerEngine.ceilToWholeSecond(_isBreak ? breakTime : time);

  /// 지금 단계가 지난 비율(0~1). 일시정지하면 멈춘 자리에 머문다.
  double get phaseProgress {
    if (currentPhase == TimerPhase.completed) return 1;
    final total = _isBreak ? currentBreakDuration : targetStudyTime;
    if (total <= Duration.zero) return 0;
    return (1 - phaseRemaining.inMilliseconds / total.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  /// 이번 세션까지 더한 목표 달성률(%).
  double get goalAchievement {
    final focused = accumulatedFocusSecondsForGoal(
      isOneTime: activeSessionGoalIsOneTime,
      todaySavedSeconds: _savedGoalFocus(goalDay).inSeconds,
      currentSessionSeconds: (getTotalStudyTime() + elapsedStudyTime).inSeconds,
    );
    return goalProgressPercent(
      focusedSeconds: focused,
      goalSeconds: progressGoalSeconds,
    );
  }

  /// 앱이 종료돼도 이어갈 수 있도록 현재 상태를 옮겨 담는다.
  TimerSnapshot snapshot({bool isSettling = false}) => TimerSnapshot(
        isSettling: isSettling,
        phase: currentPhase,
        savedAt: _now(),
        deadline: _phaseDeadline,
        timeline: List.of(studyAndBreakTime),
        focusInterval: targetStudyTime,
        focusElapsed: elapsedStudyTime,
        focusRemaining: time,
        breakMin: minBreakTime,
        breakMax: maxBreakTime,
        plannedBreak: _plannedBreak,
        breakTotal: currentBreakDuration,
        breakElapsed: elapsedBreakTime,
        breakRemaining: breakTime,
      );

  /// 저장된 타이머를 이어간다. 앱이 종료된 동안에도 시간은 흐른 것으로 본다.
  void restore(TimerSnapshot snapshot) {
    _load(snapshot);
    _queueNotifications(_notificationManager.cancelActiveTimerNotifications);

    var deadline = snapshot.deadline;
    if (currentPhase == TimerPhase.breakReady) {
      currentPhase = TimerPhase.breaking;
      deadline = snapshot.savedAt.add(breakTime);
    }
    final clockMovedBack = _now().isBefore(snapshot.savedAt);
    if (deadline == null || clockMovedBack) {
      pause();
      return;
    }
    final isFocusing = currentPhase == TimerPhase.focusing;
    _phaseBaseElapsed = isFocusing ? elapsedStudyTime : elapsedBreakTime;
    _phaseBaseRemaining = isFocusing ? time : breakTime;
    _lastCountedAt = snapshot.savedAt;
    _phaseDeadline = deadline;
    _catchUp(isRestoring: true);
    notifyListeners();
  }

  /// 오래 비워 둔 세션을 이어가지 않고 정산할 수 있게 멈춘 상태로 불러온다.
  void restoreForSettlement(TimerSnapshot snapshot, Duration creditedFocus) {
    _load(snapshot);
    _queueNotifications(_notificationManager.cancelActiveTimerNotifications);
    elapsedStudyTime = creditedFocus - getTotalStudyTime();
    pause();
  }

  void _load(TimerSnapshot snapshot) {
    _timer?.cancel();
    targetStudyTime = snapshot.focusInterval;
    minBreakTime = snapshot.breakMin;
    maxBreakTime = snapshot.breakMax;
    currentPhase = snapshot.phase;
    studyAndBreakTime = List.of(snapshot.timeline);
    time = snapshot.focusRemaining;
    elapsedStudyTime = snapshot.focusElapsed;
    _plannedBreak = snapshot.plannedBreak;
    currentBreakDuration = snapshot.breakTotal;
    breakTime = snapshot.breakRemaining;
    elapsedBreakTime = snapshot.breakElapsed;
  }

  void clearRecoveredArtifacts() {
    _timer?.cancel();
    _notificationManager.cancelActiveTimerNotifications();
    _liveActivityManager.stopLiveActivity();
    currentPhase = TimerPhase.idle;
    studyAndBreakTime.clear();
    elapsedStudyTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    time = targetStudyTime;
    breakTime = Duration.zero;
    currentBreakDuration = Duration.zero;
    _forgetActiveGoal();
    notifyListeners();
  }

  // 앱 생명주기 이벤트 감지 (백그라운드 시간 동기화)
  //
  // inactive(제어센터, 알림창, 전화 수신 등)는 화면을 떠난 것이 아니므로 무시한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused) {
      _enterBackground();
    } else if (state == AppLifecycleState.resumed && _isInBackground) {
      _isInBackground = false;
      _queueNotifications(_notificationManager.cancelActiveTimerNotifications);
      _catchUp();
      notifyListeners();
    }
  }

  /// 백그라운드에서는 코드가 멈추므로, 앞으로 일어날 전환을 알림으로 미리 예약한다.
  void _enterBackground() {
    _isInBackground = true;
    // 설정 화면에서 토글이 바뀌었을 수 있으므로 이미 열린 박스에서 최신값 동기 갱신
    _refreshRealtimeNotiFlag();
    if (!realtimeNotificationEnabled) _liveActivityManager.stopLiveActivity();
    // 룰렛을 보여 주던 중이면 휴식이 시작된 것으로 본다.
    if (currentPhase == TimerPhase.breakReady) startBreakTime();
    _timer?.cancel();
    // 대기, 일시정지, 완료 상태에서는 예정된 전환이 없다.
    if (_phaseDeadline == null) return;

    final isFocusing = currentPhase == TimerPhase.focusing;
    final reachesGoal = isFocusing && _reachesGoalAtDeadline();
    final remaining = _remaining();
    final plannedBreak = _plannedBreak;
    _queueNotifications(() async {
      if (isFocusing) {
        await _notificationManager.scheduleAlarmNotification(
          id: 101,
          title: reachesGoal ? _goalReachedTitle : _breakStartTitle,
          body: reachesGoal ? _goalReachedBody : _breakStartBody,
          delay: remaining,
        );
      }
      if (!reachesGoal) {
        await _notificationManager.scheduleAlarmNotification(
          id: 201,
          title: _breakEndTitle,
          body: "쉬는 시간이 완료되었습니다. 다시 한번 힘을 내어 시작해봅시다!",
          delay: isFocusing ? remaining + plannedBreak : remaining,
        );
      }
      // 진행 상황 실시간 지속형 알림 발행 (사용자가 실시간 알림 허용 시에만)
      if (realtimeNotificationEnabled) {
        await _notificationManager.showOngoingTimerNotification(
          id: 400,
          title: isFocusing ? "몰입 집중 진행 중 🔥" : "랜덤 휴식 진행 중 ☕",
          body: isFocusing ? "남은 집중 시간:" : "남은 휴식 시간:",
          remaining: remaining,
        );
      }
    });
  }

  /// 멈춰 있던 동안 지난 시간을 반영하고, 아직 진행 중이면 시계를 다시 돌린다.
  void _catchUp({bool isRestoring = false}) {
    final deadline = _phaseDeadline;
    if (deadline == null) return;
    ++_timerGeneration;
    final wasFocusing = currentPhase == TimerPhase.focusing;
    final next = catchUpTimer(
      isFocusing: wasFocusing,
      deadline: deadline,
      plannedBreak: _plannedBreak,
      reachesGoal: wasFocusing && _reachesGoalAtDeadline(),
      now: _now(),
    );
    final focusEnded = wasFocusing && next.phase != TimerPhase.focusing;
    if (focusEnded) {
      _closeFocus();
      if (next.phase != TimerPhase.completed) {
        currentBreakDuration = _plannedBreak;
        _phaseBaseElapsed = Duration.zero;
        _phaseBaseRemaining = _plannedBreak;
      }
    }
    currentPhase = next.phase;
    _phaseDeadline = next.deadline;

    if (next.deadline != null) {
      _applyRemaining(_remaining());
      _scheduleTick();
      if (_phaseDeadline != deadline || isRestoring) _showLiveActivity();
      return;
    }
    _timer?.cancel();
    _liveActivityManager.stopLiveActivity();
    hasFinishedTriggered = true;
    if (next.phase == TimerPhase.completed) return;
    // 휴식까지 끝났다.
    studyAndBreakTime.add(_phaseBaseElapsed + _phaseBaseRemaining);
    breakTime = Duration.zero;
    elapsedBreakTime = Duration.zero;
    _prepareFocusInterval();
  }

  /// 예약과 취소가 겹쳐 지난 알림이 남지 않도록 순서대로 처리한다.
  void _queueNotifications(Future<void> Function() action) {
    _notificationTail = _notificationTail.then((_) => action()).onError(
      (error, _) {
        debugPrint('[Timer] 알림 처리 실패: $error');
      },
    );
  }

  // --- 기존의 데이터 관리 및 문자열 유틸 함수 유지 ---
  String getUserUid() => _uid;

  Duration stringToDuration(String input) =>
      TimerEngine.stringToDuration(input);

  String durationToString(Duration duration) =>
      TimerEngine.durationToString(duration);

  Future<void> saveStudyData(
    StudyData data, {
    required String settlementId,
  }) async {
    if (!isCurrentUser) return;
    final settingsBox = await Hive.openBox('settings_${getUserUid()}');
    final projectionKey = '$studyProjectionKeyPrefix$settlementId';
    final storedProjection = settingsBox.get(projectionKey);
    if (storedProjection is Map && storedProjection['committed'] == true) {
      return;
    }
    final box = await Hive.openBox<StudyData>(getUserUid());
    if (!isCurrentUser) return;
    // 목표가 없는 집중을 섞으면 그날의 목표나 달성률이 틀어지므로 따로 합친다.
    final oldData = box.values
        .where((item) => item.date == data.date && item.hasGoal == data.hasGoal)
        .firstOrNull;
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
        .where((key) => key.startsWith(studyProjectionKeyPrefix))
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
    return _socialService ?? SocialServiceFactory.create();
  }
}
