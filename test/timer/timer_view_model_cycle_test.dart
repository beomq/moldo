import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/timer/daily_quest_store.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const notificationsChannel =
      MethodChannel('dexterous.com/flutter/local_notifications');
  late Directory tempDirectory;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, (_) async => true);
    tempDirectory = await Directory.systemTemp.createTemp('timer_vm_cycle_');
    Hive.init(tempDirectory.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(StudyDataAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter());
    }
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationsChannel, null);
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  test(
      'actual view model completes focus, auto-runs break, restarts focus, and settles garden missions',
      () async {
    var now = DateTime(2026, 9, 13, 12);
    final timers = _ManualTimerScheduler();
    final settings = await Hive.openBox('settings_local_test_user');
    final studyBox = await Hive.openBox<StudyData>('local_test_user');
    final viewModel = TimerViewModel(
      now: () => now,
      periodicTimer: timers.periodic,
      delayedTimer: timers.delayed,
    );
    addTearDown(viewModel.dispose);
    await viewModel.loadSettings();
    await viewModel.loadSessionConfig();
    viewModel.initialize(
      targetStudy: const Duration(minutes: 1),
      minBreak: const Duration(seconds: 1),
      maxBreak: const Duration(seconds: 1),
    );

    viewModel.startStudy();
    expect(viewModel.currentPhase, TimerPhase.focusing);

    now = now.add(const Duration(minutes: 1));
    await _triggerAndWaitForPhase(
      viewModel,
      TimerPhase.breakReady,
      timers.latestPeriodic.fire,
    );
    expect(viewModel.getTotalStudyTime(), const Duration(minutes: 1));

    timers.latestDelayed.fire();
    expect(viewModel.currentPhase, TimerPhase.breaking);

    now = now.add(const Duration(seconds: 1));
    timers.latestPeriodic.fire();
    expect(viewModel.currentPhase, TimerPhase.focusing);
    expect(viewModel.time, const Duration(minutes: 1));
    expect(viewModel.getTotalStudyTime(), const Duration(minutes: 1));
    expect(viewModel.getTotalBreakTime(), const Duration(seconds: 1));

    await viewModel.finishSession(
      settlementId: 'cycle-settlement',
      rewardDay: '2026-09-13',
      goals: const [],
    );
    await viewModel.drainProfileSyncOutbox();
    final missions = await DailyQuestStore().refresh(
      settingsBox: settings,
      studyBox: studyBox,
      now: now,
    );

    expect(studyBox.values.single.totalStudyTime, '0:01:00.000000');
    expect(studyBox.values.single.totalBreakTime, '0:00:01.000000');
    expect(missions.focusMinutes, 1);
    expect(missions.sessionCount, 1);
    expect(missions.intervalCount, 1);
  });

  test(
      'recovered completed focus and break settle through the actual view model',
      () async {
    final now = DateTime(2026, 9, 13, 18);
    final timers = _ManualTimerScheduler();
    final settings = await Hive.openBox('settings_local_test_user');
    final studyBox = await Hive.openBox<StudyData>('local_test_user');
    final viewModel = TimerViewModel(
      now: () => now,
      periodicTimer: timers.periodic,
      delayedTimer: timers.delayed,
    );
    addTearDown(viewModel.dispose);
    await viewModel.loadSettings();
    await viewModel.loadSessionConfig();

    viewModel.restoreRecoveredSession(
      decision: const SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: 'pausedBreak',
        timeline: [Duration(minutes: 25)],
        phaseElapsedBreak: Duration(minutes: 5),
        phaseRemaining: Duration(minutes: 2),
      ),
      config: SessionConfig(
        subjectId: '공부',
        focusSeconds: 25 * 60,
        breakMin: 5,
        breakMax: 10,
        preset: 'study',
      ),
      restoredBreakDuration: const Duration(minutes: 7),
      targetGoalSeconds: 30 * 60,
      isOneTime: true,
    );
    expect(viewModel.currentPhase, TimerPhase.pausedBreak);

    await viewModel.finishSession(
      settlementId: 'recovered-settlement',
      rewardDay: '2026-09-13',
      goals: const [],
    );
    await viewModel.drainProfileSyncOutbox();
    final missions = await DailyQuestStore().refresh(
      settingsBox: settings,
      studyBox: studyBox,
      now: now,
    );

    expect(viewModel.currentPhase, TimerPhase.idle);
    expect(studyBox.values.single.totalStudyTime, '0:25:00.000000');
    expect(studyBox.values.single.totalBreakTime, '0:05:00.000000');
    expect(missions.focusMinutes, 25);
    expect(missions.sessionCount, 1);
    expect(missions.intervalCount, 1);
  });

  test('pause, relaunch, resume, and duplicate finish preserve exact timeline',
      () async {
    var now = DateTime(2026, 9, 13, 20);
    final timers = _ManualTimerScheduler();
    final studyBox = await Hive.openBox<StudyData>('local_test_user');
    final config = SessionConfig(
      subjectId: '공부',
      focusSeconds: 60,
      breakMin: 1,
      breakMax: 1,
      preset: 'test',
    );
    TimerViewModel makeViewModel() => TimerViewModel(
          now: () => now,
          periodicTimer: timers.periodic,
          delayedTimer: timers.delayed,
        );

    final first = makeViewModel();
    addTearDown(first.dispose);
    await first.loadSettings();
    await first.loadSessionConfig();
    first.restoreRecoveredSession(
      decision: const SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: 'pausedFocus',
        timeline: [Duration(minutes: 2), Duration(seconds: 30)],
        phaseElapsedFocus: Duration(seconds: 20),
        phaseRemaining: Duration(seconds: 40),
      ),
      config: config,
      restoredBreakDuration: Duration.zero,
      targetGoalSeconds: 10 * 60,
      isOneTime: true,
    );
    first.resume();
    now = now.add(const Duration(seconds: 10));
    timers.latestPeriodic.fire();
    first.pause();
    expect(first.elapsedStudyTime, const Duration(seconds: 30));
    expect(first.time, const Duration(seconds: 30));

    final relaunched = makeViewModel();
    addTearDown(relaunched.dispose);
    await relaunched.loadSettings();
    await relaunched.loadSessionConfig();
    final recoveredAgain = decideSessionRecovery(
      phase: 'pausedFocus',
      phaseDeadline: null,
      elapsedFocusBeforePhase: const Duration(minutes: 2),
      phaseElapsedFocus: first.elapsedStudyTime,
      elapsedBreakBeforePhase: const Duration(seconds: 30),
      phaseElapsedBreak: Duration.zero,
      phaseRemaining: first.time,
      timeline: first.studyAndBreakTime,
      nextFocusDuration: const Duration(seconds: 60),
      savedAt: now,
      now: now.add(const Duration(days: 1)),
    );
    relaunched.restoreRecoveredSession(
      decision: recoveredAgain,
      config: config,
      restoredBreakDuration: Duration.zero,
      targetGoalSeconds: 10 * 60,
      isOneTime: true,
    );
    expect(relaunched.elapsedStudyTime, const Duration(seconds: 30));
    relaunched.resume();
    now = now.add(const Duration(seconds: 30));
    await _triggerAndWaitForPhase(
      relaunched,
      TimerPhase.breakReady,
      timers.latestPeriodic.fire,
    );
    expect(relaunched.studyAndBreakTime, const [
      Duration(minutes: 2),
      Duration(seconds: 30),
      Duration(seconds: 60),
    ]);

    Future<void> settle() => relaunched.finishSession(
          settlementId: 'same-recovered-id',
          rewardDay: '2026-09-13',
          goals: const [],
        );
    await settle();
    expect(studyBox.values.single.totalStudyTime, '0:03:00.000000');
    expect(studyBox.values.single.totalBreakTime, '0:00:30.000000');

    relaunched.restoreRecoveredSession(
      decision: const SessionRecoveryDecision(
        action: RecoveryAction.offerChoice,
        phase: 'pausedFocus',
        phaseElapsedFocus: Duration(minutes: 3),
        phaseRemaining: Duration(seconds: 1),
      ),
      config: config,
      restoredBreakDuration: Duration.zero,
      targetGoalSeconds: 10 * 60,
      isOneTime: true,
    );
    await settle();
    await relaunched.drainProfileSyncOutbox();
    expect(studyBox.values, hasLength(1));
    expect(studyBox.values.single.totalStudyTime, '0:03:00.000000');
  });
}

Future<void> _triggerAndWaitForPhase(
  TimerViewModel viewModel,
  TimerPhase phase,
  void Function() trigger,
) async {
  final reached = Completer<void>();
  void listener() {
    if (viewModel.currentPhase == phase && !reached.isCompleted) {
      reached.complete();
    }
  }

  viewModel.addListener(listener);
  trigger();
  await reached.future.timeout(const Duration(seconds: 2));
  viewModel.removeListener(listener);
}

class _ManualTimerScheduler {
  final List<_ManualTimer> _periodic = [];
  final List<_ManualTimer> _delayed = [];

  Timer periodic(Duration _, void Function(Timer) callback) {
    final timer = _ManualTimer(callback);
    _periodic.add(timer);
    return timer;
  }

  Timer delayed(Duration _, void Function() callback) {
    final timer = _ManualTimer((_) => callback());
    _delayed.add(timer);
    return timer;
  }

  _ManualTimer get latestPeriodic => _periodic.last;
  _ManualTimer get latestDelayed => _delayed.last;
}

class _ManualTimer implements Timer {
  _ManualTimer(this._callback);

  final void Function(Timer) _callback;
  bool _active = true;
  int _tick = 0;

  void fire() {
    if (!_active) return;
    _tick++;
    _callback(this);
  }

  @override
  bool get isActive => _active;

  @override
  int get tick => _tick;

  @override
  void cancel() => _active = false;
}
