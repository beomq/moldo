import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/timer_snapshot.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

const _uid = 'local_test_user';
const _focus = Duration(minutes: 25);
const _rest = Duration(minutes: 5);
final _startedAt = DateTime(2026, 12, 22, 14);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final scheduled = <int, ({String title, DateTime at})>{};
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (call) async {
      if (call.method == 'zonedSchedule') {
        final arguments = call.arguments as Map;
        scheduled[arguments['id'] as int] = (
          title: arguments['title'] as String,
          at: DateTime.parse(arguments['scheduledDateTimeISO8601'] as String),
        );
      }
      return true;
    },
  );

  late Directory directory;
  late DateTime now;
  late TimerViewModel timer;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('timer_view_model_');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(StudyDataAdapter());
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter(), override: true);
    }
    await Hive.openBox<dynamic>('settings_$_uid');
    await Hive.openBox<StudyData>(_uid);
    now = _startedAt;
    timer = TimerViewModel(now: () => now);
    await timer.ready;
    timer.initialize(targetStudy: _focus, minBreak: _rest, maxBreak: _rest);
    await pumpEventQueue();
    timer.applyActiveSessionGoal(const Duration(hours: 8).inSeconds,
        isOneTime: true);
  });

  tearDown(() async {
    // 화면 모델이 시작해 둔 읽기가 끝난 뒤에 저장소를 닫는다.
    await timer.ready;
    await timer.loadSettings();
    timer.dispose();
    await pumpEventQueue();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  /// 화면이 켜진 채 시간이 흐르게 한다.
  void run(void Function(void Function(Duration) pass) body) {
    fakeAsync((async) {
      body((duration) {
        final target = now.add(duration);
        while (now.isBefore(target)) {
          now = now.add(const Duration(milliseconds: 100));
          async.elapse(const Duration(milliseconds: 100));
        }
      });
    });
  }

  test('추천에 쓰는 레벨을 읽지 못해도 저장된 집중 시간을 불러온다', () async {
    final box = Hive.box<dynamic>('settings_$_uid');
    await box.put('last_session_config', {'focusSeconds': 45 * 60});
    await box.put('garden_level', '읽을 수 없는 값');

    await timer.loadSessionConfig();

    expect(timer.lastSessionConfig?.focusSeconds, 45 * 60);
  });

  test('설정을 한 번 읽지 못해도 다음에는 새로 읽는다', () async {
    final box = Hive.box<dynamic>('settings_$_uid');
    await box.put('last_session_config', '읽을 수 없는 값');
    timer.dispose();
    timer = TimerViewModel(now: () => now);
    await expectLater(timer.ready, throwsA(isA<TypeError>()));

    await box.put('last_session_config', {'focusSeconds': 45 * 60});
    await timer.ready;

    expect(timer.lastSessionConfig?.focusSeconds, 45 * 60);
  });

  group('이번만 직접', () {
    const last = Duration(minutes: 15);
    const roulette = Duration(milliseconds: 1200);
    final cycle = _focus + _rest + roulette;

    for (final (minutes, stretches) in const [
      (15, [15]),
      (25, [25]),
      (40, [25, 15]),
      (120, [25, 25, 25, 25, 20]),
    ]) {
      test('$minutes분을 리듬대로 쉬고 정확히 채우면 끝낸다', () async {
        timer.applyActiveSessionGoal(minutes * 60, isOneTime: true);
        run((pass) {
          timer.startStudy();
          for (final duration in stretches) {
            final stretch = Duration(minutes: duration);
            expect(timer.targetStudyTime, stretch);
            expect(timer.phaseRemaining, stretch);
            pass(stretch - const Duration(seconds: 1));
            expect(timer.currentPhase, TimerPhase.focusing);
            pass(const Duration(seconds: 1));
            if (timer.currentPhase == TimerPhase.breakReady) {
              expect(timer.breakTime, _rest);
              pass(roulette + _rest);
            }
          }
        });
        expect(timer.currentPhase, TimerPhase.completed);
        expect(timer.getTotalStudyTime(), Duration(minutes: minutes));
        expect(timer.getTotalBreakTime(), _rest * (stretches.length - 1));
        await timer.finishSession(
          settlementId: 'direct-$minutes',
          rewardDay: '2026-12-22',
          goals: const [],
        );
        final widget = IosHomeWidgetSnapshot.build(
          now: _startedAt,
          nickname: '나',
          goalSeconds: 7200,
          studies: Hive.box<StudyData>(_uid).values,
        );
        expect(widget.todayFocusedSeconds, minutes * 60);
        expect(timer.targetStudyTime, _focus);
      });
    }

    test('마지막 틱과 동시에 먼저 멈추면 휴식이나 0초 재개 없이 한 번만 완료한다', () {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle + last - const Duration(seconds: 1));
        final phases = <TimerPhase>[];
        timer.addListener(() => phases.add(timer.currentPhase));
        now = now.add(const Duration(seconds: 1));
        timer.pause();
        timer.resume();
        pass(_rest + const Duration(seconds: 1));

        expect(phases, [TimerPhase.completed]);
        expect(timer.getTotalStudyTime(), const Duration(minutes: 40));
        expect(timer.getTotalBreakTime(), _rest);
        expect(timer.phaseProgress, 1);
      });
    });

    test('마지막 틱과 동시에 먼저 멈추면 휴식을 골라도 새 휴식이 생기지 않는다', () {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle + last - const Duration(seconds: 1));
        now = now.add(const Duration(seconds: 1));
        timer.startBreakTime();
        expect(timer.currentPhase, TimerPhase.completed);
        expect(timer.getTotalStudyTime(), const Duration(minutes: 40));
        expect(timer.getTotalBreakTime(), _rest);
      });
    });

    test('마지막 15분의 중간에 멈췄다 이어도 끝과 게이지가 맞는다', () {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle + const Duration(minutes: 5));
        timer.pause();
        pass(const Duration(minutes: 10));
        expect(timer.phaseRemaining, const Duration(minutes: 10));
        expect(timer.phaseProgress, closeTo(1 / 3, 0.001));
        timer.resume();
        pass(const Duration(minutes: 10));
        expect(timer.currentPhase, TimerPhase.completed);
        expect(timer.getTotalStudyTime(), const Duration(minutes: 40));
      });
    });

    test('네 번째 집중과 휴식을 잠금 중 지나면 마지막 20분을 대기한다', () {
      timer.applyActiveSessionGoal(7200, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle * 3);
        timer.didChangeAppLifecycleState(AppLifecycleState.paused);
        now = now.add(const Duration(hours: 2));
        timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
        expect(timer.currentPhase, TimerPhase.pausedFocus);
        expect(timer.getTotalStudyTime(), const Duration(minutes: 100));
        expect(timer.getTotalBreakTime(), const Duration(minutes: 20));
        expect(timer.phaseRemaining, const Duration(minutes: 20));
        timer.resume();
        pass(const Duration(minutes: 20));
        expect(timer.currentPhase, TimerPhase.completed);
      });
    });

    test('마지막 구간을 다시 열면 흐른 만큼 빼고 목표에 끝난다', () async {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle + const Duration(minutes: 2));
      });
      final saved = TimerSnapshot.fromMap(timer.snapshot().toMap());
      timer.dispose();
      now = now.add(const Duration(minutes: 3));
      timer = TimerViewModel(now: () => now);
      await timer.ready;
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      timer.restore(saved);
      expect(timer.targetStudyTime, last);
      expect(timer.phaseRemaining, const Duration(minutes: 10));
      timer.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 10));
      timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(timer.currentPhase, TimerPhase.completed);
      expect(timer.getTotalStudyTime(), const Duration(minutes: 40));
    });

    test('마지막 구간의 알림은 남은 10분 후 목표 완료 한 번이다', () async {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle + const Duration(minutes: 5));
      });
      scheduled.clear();
      final before = DateTime.now();
      timer.didChangeAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();
      expect(scheduled.keys, [101]);
      expect(scheduled[101]!.title, '오늘 목표 달성!');
      expect(scheduled[101]!.at.difference(before).inSeconds, closeTo(600, 1));
    });

    test('마지막 집중 중 먼저 쉰 뒤에도 목표까지만 간다', () {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(cycle + const Duration(minutes: 5));
        timer.startBreakTime();
        pass(_rest);
        expect(timer.phaseRemaining, const Duration(minutes: 10));
        pass(const Duration(minutes: 10));
        expect(timer.currentPhase, TimerPhase.completed);
        expect(timer.getTotalStudyTime(), const Duration(minutes: 40));
      });
    });

    test('직접 목표가 아니면 마지막도 기존 집중 리듬을 유지한다', () {
      timer.applyActiveSessionGoal(2400, isOneTime: false);
      run((pass) {
        timer.startStudy();
        pass(cycle + last);
        expect(timer.currentPhase, TimerPhase.focusing);
        expect(timer.targetStudyTime, _focus);
        expect(timer.phaseRemaining, const Duration(minutes: 10));
      });
    });
  });

  group('휴식에서 집중 다시 시작', () {
    test('집중을 마친 뒤의 휴식이면 새 인터벌을 처음부터 시작한다', () {
      run((pass) {
        timer.startStudy();
        pass(_focus + const Duration(minutes: 1));
        expect(timer.currentPhase, TimerPhase.breaking);

        timer.startStudy();
        pass(const Duration(minutes: 3));

        expect(timer.currentPhase, TimerPhase.focusing);
        expect(timer.time, _focus - const Duration(minutes: 3));
        expect(timer.getTotalStudyTime(), _focus);
        expect(timer.elapsedStudyTime, const Duration(minutes: 3));
      });
    });

    test('집중을 멈추고 쉬었다면 남은 집중을 이어간다', () {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 10));
        timer.startBreakTime();
        pass(const Duration(minutes: 2));
        timer.startStudy();
        expect(timer.time, const Duration(minutes: 15));
      });
    });

    test('휴식을 일시정지한 뒤 시작해도 집중과 휴식이 뒤바뀌지 않는다', () {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 10));
        timer.startBreakTime();
        pass(const Duration(minutes: 2));
        timer.pause();
        timer.startStudy();
        pass(const Duration(minutes: 5));
        timer.startBreakTime();

        expect(timer.getTotalStudyTime(), const Duration(minutes: 15));
        expect(timer.getTotalBreakTime(), const Duration(minutes: 2));
      });
    });

    test('휴식 시간을 뽑는 동안 시작해도 순서가 유지된다', () {
      run((pass) {
        timer.startStudy();
        pass(_focus + const Duration(milliseconds: 500));
        expect(timer.currentPhase, TimerPhase.breakReady);
        timer.startStudy();
        pass(const Duration(minutes: 5));

        expect(timer.currentPhase, TimerPhase.focusing);
        timer.startBreakTime();
        expect(timer.getTotalStudyTime(), const Duration(minutes: 30));
        expect(timer.getTotalBreakTime(), Duration.zero);
      });
    });
  });

  test('여섯 자리 소수 초가 있는 기록에 1분을 정산해도 15분만 인정한다', () async {
    final studies = Hive.box<StudyData>(_uid);
    await studies.add(StudyData(
      date: '2026-12-22',
      totalStudyTime: '0:14:59.500000',
      targetedStudyTime: '0:15:00.000000',
      totalBreakTime: '0:00:10.250000',
      studyAndBreakTime: const [],
    ));
    run((pass) {
      timer.startStudy();
      pass(const Duration(minutes: 1));
      timer.pause();
    });
    final result = await timer.finishSession(
      settlementId: 'fraction',
      rewardDay: '2026-12-22',
      goals: const [],
    );
    expect(studies.values.single.totalStudyTime, '00:15:59.500');
    expect(studies.values.single.totalBreakTime, '00:00:10.250');
    expect(result, isNotNull);
    expect(result!.earnedFocusPoints, 15);
    expect(result.earnedExp, 15);
  });

  test('목표를 채워 두 번 끝내도 하루 상세에 집중과 휴식이 두 쌍 남는다', () async {
    for (var i = 0; i < 2; i++) {
      timer.initialize(targetStudy: _focus, minBreak: _rest, maxBreak: _rest);
      await pumpEventQueue();
      timer.applyActiveSessionGoal(_focus.inSeconds, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(_focus);
      });
      expect(timer.currentPhase, TimerPhase.completed);
      await timer.finishSession(
        settlementId: 'goal-$i',
        rewardDay: '2026-12-22',
        goals: const [],
      );
    }

    final day = Hive.box<StudyData>(_uid).values.single;
    expect(
        day.studyAndBreakTime, [_focus, Duration.zero, _focus, Duration.zero]);
  });

  test('목표를 채우기 전에 실제로 쉰 시간은 그대로 남는다', () async {
    timer.applyActiveSessionGoal(_focus.inSeconds * 2, isOneTime: true);
    run((pass) {
      timer.startStudy();
      pass(_focus + _rest + _focus + const Duration(seconds: 2));
    });
    expect(timer.currentPhase, TimerPhase.completed);
    await timer.finishSession(
      settlementId: 'interval-goal',
      rewardDay: '2026-12-22',
      goals: const [],
    );

    final day = Hive.box<StudyData>(_uid).values.single;
    expect(day.studyAndBreakTime, [_focus, _rest, _focus, Duration.zero]);
  });

  test('자정을 넘겨 끝낸 세션은 시작한 날의 연속 기록으로 이어진다', () async {
    final settings = Hive.box<dynamic>('settings_$_uid');
    String day(int daysAgo) =>
        timer.formatDate(DateTime.now().subtract(Duration(days: daysAgo)));
    await settings.putAll({
      'current_streak': 9,
      'last_success_date': day(2),
    });
    // 자정이 지난 뒤 화면이 먼저 연속 기록을 읽어도 값이 사라지지 않아야 한다.
    expect(await timer.getCurrentStreak(), 0);

    timer.studyAndBreakTime = [const Duration(minutes: 40)];
    await timer.finishSession(
      settlementId: 'late-night',
      rewardDay: day(1),
      goals: const [],
    );

    expect(await timer.getCurrentStreak(), 10);
    expect(settings.get('last_success_date'), day(1));
  });

  test('기본 목표의 달성률은 그날의 목표로 세고 고른 목표는 그대로 센다', () async {
    await timer.setUserTargetGoal(3600);
    expect(
      Hive.box<dynamic>('settings_$_uid')
          .get('user_target_goal_day_v1_2026-12-22'),
      3600,
    );
    timer.studyAndBreakTime = [const Duration(minutes: 30)];

    timer.applyActiveSessionGoal(600, isOneTime: false, day: '2026-12-22');
    expect(timer.goalAchievement, 300);

    timer.clearActiveSessionGoal();
    expect(timer.goalAchievement, 50);
    await timer.setUserTargetGoal(1800);
    expect(timer.goalAchievement, 100);
  });

  test('집중 중에 하루 목표를 바꿔도 달성률과 자동 종료는 시작한 목표를 쓴다', () async {
    timer.applyActiveSessionGoal(3600, isOneTime: false, day: '2026-12-22');
    await timer.setUserTargetGoal(_focus.inSeconds);

    run((pass) {
      timer.startStudy();
      pass(_focus + const Duration(minutes: 1));
    });

    expect(timer.currentPhase, TimerPhase.breaking);
    expect(timer.progressGoalSeconds, 3600);
    expect(timer.goalAchievement, closeTo(41.7, 0.1));

    timer.clearActiveSessionGoal();
    expect(timer.progressGoalSeconds, _focus.inSeconds);
  });

  test('끝낼 때 오늘의 목표가 없으면 남기고 지난 날은 채우지 않는다', () async {
    final settings = Hive.box<dynamic>('settings_$_uid');
    String day(int daysAgo) =>
        timer.formatDate(DateTime.now().subtract(Duration(days: daysAgo)));
    for (final daysAgo in [1, 0]) {
      timer.studyAndBreakTime = [const Duration(minutes: 40)];
      await timer.finishSession(
        settlementId: 'day-$daysAgo',
        rewardDay: day(daysAgo),
        goals: const [],
      );
    }

    expect(settings.get('user_target_goal_day_v1_${day(1)}'), isNull);
    expect(settings.get('user_target_goal_day_v1_${day(0)}'), 7200);
  });

  test('같은 날의 연속 기록은 같은 연산 ID로 한 번만 남긴다', () async {
    await timer.updateStreakOnSuccess('2026-12-26');
    await timer.updateStreakOnSuccess('2026-12-26');

    final queued =
        Hive.box<dynamic>('settings_$_uid').get('shop_pending_v1') as List;
    expect([for (final entry in queued) (entry as Map)['opId']],
        ['streak-2026-12-26']);
  });

  test('매초에는 남은 시간만 알리고 화면 전체는 알리지 않는다', () {
    run((pass) {
      timer.startStudy();
      var rebuilds = 0;
      void count() => rebuilds++;
      timer.addListener(count);
      final ticksBefore = timer.secondTicks.value;

      pass(const Duration(seconds: 10));

      expect(timer.secondTicks.value - ticksBefore, 10);
      expect(rebuilds, 0);

      timer.pause();
      expect(rebuilds, 1);
      timer.removeListener(count);
    });
  });

  test('0.9초마다 멈췄다 이어도 30번이면 27초를 집중한 것으로 센다', () {
    run((pass) {
      timer.startStudy();
      for (var i = 0; i < 30; i++) {
        pass(const Duration(milliseconds: 900));
        timer.pause();
        timer.resume();
      }
      expect(timer.phaseRemaining, const Duration(minutes: 24, seconds: 33));
      expect(timer.elapsedStudyTime, const Duration(seconds: 27));
    });
  });

  test('표시는 올리고 정지한 10분을 빼고 실행한 시간만 더한다', () {
    run((pass) {
      timer.startStudy();
      pass(const Duration(milliseconds: 600));
      timer.pause();
      expect(timer.phaseRemaining, _focus);
      pass(const Duration(minutes: 10));
      timer.resume();
      pass(const Duration(milliseconds: 400));
      expect(timer.phaseRemaining, const Duration(minutes: 24, seconds: 59));
      expect(timer.elapsedStudyTime, const Duration(seconds: 1));
    });
  });

  test('잠깐 멈춘 휴식도 남은 초의 경계에서 표시가 줄어든다', () {
    run((pass) {
      timer.startStudy();
      pass(const Duration(minutes: 2));
      timer.startBreakTime();
      pass(const Duration(milliseconds: 800));
      timer.pause();
      timer.resume();
      pass(const Duration(milliseconds: 200));
      expect(timer.phaseRemaining, const Duration(minutes: 4, seconds: 59));
      expect(timer.elapsedBreakTime, const Duration(seconds: 1));
    });
  });

  test('마지막 틱보다 먼저 멈춰도 종료 시각을 넘긴 집중은 늘어나지 않는다', () {
    run((pass) {
      timer.startStudy();
      now = now.add(_focus);
      timer.pause();
      expect(timer.elapsedStudyTime, _focus);
      timer.resume();
      pass(const Duration(milliseconds: 100));
      expect(timer.currentPhase, TimerPhase.breakReady);
      expect(timer.getTotalStudyTime(), _focus);
    });
  });

  test('일시정지해도 게이지는 멈춘 자리에 머문다', () {
    run((pass) {
      timer.startStudy();
      pass(const Duration(minutes: 10));
      expect(timer.phaseProgress, closeTo(0.4, 0.001));
      timer.pause();
      expect(timer.phaseProgress, closeTo(0.4, 0.001));
      expect(timer.phaseRemaining, const Duration(minutes: 15));

      timer.startBreakTime();
      pass(const Duration(minutes: 3));
      timer.pause();
      expect(timer.phaseProgress, closeTo(0.6, 0.001));
      expect(timer.phaseRemaining, const Duration(minutes: 2));
    });
  });

  group('화면이 꺼진 동안', () {
    void lock() => timer.didChangeAppLifecycleState(AppLifecycleState.paused);
    void unlock() =>
        timer.didChangeAppLifecycleState(AppLifecycleState.resumed);

    test('실행 중 리셋하고 화면을 껐다 켜도 알림이나 휴식이 되살아나지 않는다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(seconds: 10));
        timer.reset();
      });
      scheduled.clear();
      lock();
      await pumpEventQueue();
      now = now.add(const Duration(minutes: 1));
      unlock();

      expect(scheduled, isEmpty);
      expect(timer.currentPhase, TimerPhase.idle);
    });

    test('시간대가 바뀌어도 같은 순간이면 남은 시간과 마감은 그대로다', () {
      timer.startStudy();
      lock();
      now = now.add(const Duration(minutes: 10));
      unlock();
      final end = timer.snapshot().deadline!;
      lock();
      now = now.toUtc();
      unlock();
      expect(timer.elapsedStudyTime, const Duration(minutes: 10));
      expect(timer.phaseRemaining, const Duration(minutes: 15));
      expect(timer.snapshot().deadline!.isAtSameMomentAs(end), isTrue);
    });

    test('잠금 중 시계가 뒤로 가면 직전 집중부터 남은 만큼 이어 간다', () {
      run((pass) {
        timer.startStudy();
        lock();
        now = now.add(const Duration(minutes: 10));
        unlock();
        expect(timer.elapsedStudyTime, const Duration(minutes: 10));
        lock();
        now = now.subtract(const Duration(hours: 1));
        unlock();
        expect(timer.elapsedStudyTime, const Duration(minutes: 10));
        expect(timer.phaseRemaining, const Duration(minutes: 15));
        expect(timer.snapshot().deadline, now.add(const Duration(minutes: 15)));
        pass(const Duration(minutes: 15));
        expect(timer.currentPhase, TimerPhase.breakReady);
        expect(timer.getTotalStudyTime(), _focus);
      });
    });

    test('잠금 중 시작된 휴식에서도 시계가 뒤로 가면 진행한 만큼 지킨다', () {
      run((pass) {
        timer.startStudy();
        lock();
        now = now.add(_focus + const Duration(minutes: 2));
        unlock();
        expect(timer.currentPhase, TimerPhase.breaking);
        lock();
        now = now.subtract(const Duration(hours: 1));
        unlock();
        expect(timer.elapsedBreakTime, const Duration(minutes: 2));
        expect(timer.phaseRemaining, const Duration(minutes: 3));
        pass(const Duration(minutes: 3));
        expect(timer.getTotalBreakTime(), _rest);
        expect(timer.getTotalStudyTime(), _focus);
      });
    });

    test('잠금 직전의 소수 초도 시계 역행과 재개를 거쳐 유지한다', () {
      run((pass) {
        timer.startStudy();
        pass(const Duration(seconds: 65, milliseconds: 900));
        lock();
        now = now.subtract(const Duration(minutes: 3));
        unlock();
        timer.pause();
        expect(timer.elapsedStudyTime, const Duration(seconds: 65));
        timer.resume();
        pass(const Duration(milliseconds: 100));
        expect(timer.elapsedStudyTime, const Duration(seconds: 66));
      });
    });

    test('화면이 켜진 채 시계가 뒤로 가도 정산할 집중은 줄지 않는다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 10));
        now = now.subtract(const Duration(hours: 1));
        pass(const Duration(seconds: 1));
        timer.pause();
        expect(timer.elapsedStudyTime, const Duration(minutes: 10));
      });
      await timer.finishSession(
        settlementId: 'clock-back',
        rewardDay: '2026-12-22',
        goals: const [],
      );
      expect(Hive.box<StudyData>(_uid).values.single.totalStudyTime,
          const Duration(minutes: 10).toString());
    });

    test('집중과 휴식의 종료 알림을 함께 예약한다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 5));
      });
      scheduled.clear();
      lock();
      await pumpEventQueue();

      expect(scheduled.keys, [101, 201]);
      expect(scheduled[101]!.title, '휴식 시간이에요 ☕');
      expect(
        scheduled[201]!.at.difference(scheduled[101]!.at).inSeconds,
        closeTo(_rest.inSeconds, 1),
      );
    });

    test('집중이 끝났으면 휴식이 이미 흐른 만큼 진행돼 있다', () {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 5));
        lock();
        now = _startedAt.add(_focus + const Duration(minutes: 2));
        unlock();

        expect(timer.currentPhase, TimerPhase.breaking);
        expect(timer.getTotalStudyTime(), _focus);
        expect(timer.breakTime, const Duration(minutes: 3));
      });
    });

    test('휴식까지 끝났으면 기록을 남기고 다음 집중을 기다린다', () {
      run((pass) {
        timer.startStudy();
        lock();
        now = _startedAt.add(const Duration(hours: 1));
        unlock();
        pass(const Duration(seconds: 5));

        expect(timer.currentPhase, TimerPhase.pausedFocus);
        expect(timer.time, _focus);
        expect(timer.getTotalStudyTime(), _focus);
        expect(timer.getTotalBreakTime(), _rest);
      });
    });

    test('목표를 채웠으면 휴식하지 않고 완료한다', () async {
      timer.applyActiveSessionGoal(_focus.inSeconds, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 5));
      });
      scheduled.clear();
      lock();
      await pumpEventQueue();
      expect(scheduled.keys, [101]);
      expect(scheduled[101]!.title, '오늘 목표 달성!');

      now = _startedAt.add(_focus + const Duration(minutes: 2));
      unlock();
      expect(timer.currentPhase, TimerPhase.completed);
      expect(timer.hasFinishedTriggered, isTrue);
      expect(timer.getTotalStudyTime(), _focus);
    });

    test('앱을 여러 번 오가도 처음 정한 시각에 끝난다', () {
      run((pass) {
        timer.startStudy();
        for (var i = 0; i < 30; i++) {
          pass(const Duration(milliseconds: 900));
          lock();
          pass(const Duration(milliseconds: 900));
          unlock();
        }
        pass(_startedAt.add(_focus).difference(now) -
            const Duration(seconds: 1));
        expect(timer.time, const Duration(seconds: 1));
        pass(const Duration(seconds: 1));
        expect(timer.currentPhase, TimerPhase.breakReady);
        expect(timer.getTotalStudyTime(), _focus);
      });
    });

    test('일시정지한 타이머는 흐르지 않고 알림도 예약하지 않는다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 5));
      });
      timer.pause();
      scheduled.clear();
      lock();
      await pumpEventQueue();
      now = now.add(const Duration(hours: 1));
      unlock();

      expect(scheduled, isEmpty);
      expect(timer.currentPhase, TimerPhase.pausedFocus);
      expect(timer.time, const Duration(minutes: 20));
    });
  });

  group('혼자 50분 집중한 날 1시간 모임으로 집중하면', () {
    const day = '2026-12-22';
    const hour = SessionGoal(
      id: 'group:study',
      type: SessionGoalType.group,
      title: '공부 모임',
      targetSeconds: 3600,
      groupId: 'study',
    );
    const roulette = Duration(milliseconds: 1200);

    void follow([SessionGoal goal = hour]) => timer.applyActiveSessionGoal(
          goal.targetSeconds,
          isOneTime: false,
          day: day,
          groupGoal: goal,
        );

    Future<void> focusedForGroup(int minutes, {String on = day}) =>
        Hive.box<dynamic>('settings_$_uid')
            .put('group_focus_seconds_$on', {'study': minutes * 60});

    void lock() => timer.didChangeAppLifecycleState(AppLifecycleState.paused);
    void unlock() =>
        timer.didChangeAppLifecycleState(AppLifecycleState.resumed);

    setUp(() async {
      await Hive.box<StudyData>(_uid).add(StudyData(
        date: day,
        totalStudyTime: const Duration(minutes: 50).toString(),
        targetedStudyTime: const Duration(hours: 2).toString(),
        totalBreakTime: Duration.zero.toString(),
        studyAndBreakTime: const [],
      ));
      follow();
    });

    test('화면을 켜 두면 1시간을 채운 25분 구간의 끝인 75분에 끝난다', () {
      run((pass) {
        timer.startStudy();
        pass((_focus + roulette + _rest) * 2);
        expect(timer.currentPhase, TimerPhase.focusing);
        pass(_focus - const Duration(seconds: 1));
        expect(timer.currentPhase, TimerPhase.focusing);
        pass(const Duration(seconds: 1));
        expect(timer.currentPhase, TimerPhase.completed);
        expect(timer.getTotalStudyTime(), _focus * 3);
      });
    });

    for (final (on, minutes, ended) in const [
      ('2026-12-21', 60, TimerPhase.breakReady),
      (day, 34, TimerPhase.breakReady),
      (day, 35, TimerPhase.completed),
    ]) {
      test('$on에 그 모임에서 $minutes분 집중했으면 25분 뒤에 $ended', () async {
        await focusedForGroup(minutes, on: on);
        run((pass) {
          timer.startStudy();
          pass(_focus);
          expect(timer.currentPhase, ended);
        });
      });
    }

    test('잠근 사이에는 목표를 채우는 구간에서만 목표 달성을 예약하고 끝낸다', () async {
      timer.startStudy();
      scheduled.clear();
      lock();
      await pumpEventQueue();
      expect(scheduled.keys, [101, 201]);
      expect(scheduled[101]!.title, '휴식 시간이에요 ☕');
      now = now.add(_focus + const Duration(minutes: 1));
      unlock();
      expect(timer.currentPhase, TimerPhase.breaking);

      await focusedForGroup(10);
      timer.startStudy();
      await pumpEventQueue();
      scheduled.clear();
      lock();
      await pumpEventQueue();
      expect(scheduled.keys, [101]);
      expect(scheduled[101]!.title, '오늘 목표 달성!');
      now = now.add(_focus + const Duration(minutes: 1));
      unlock();
      expect(timer.currentPhase, TimerPhase.completed);
    });

    for (final (name, goal) in const [
      ('같은 모임을', hour),
      (
        '어느 모임인지 모르면 이번 세션만',
        SessionGoal(
          id: 'group:study',
          type: SessionGoalType.group,
          title: '공부 모임',
          targetSeconds: 3600,
        ),
      ),
    ]) {
      test('꺼졌다가 되살린 세션도 $name 센다', () async {
        timer.startStudy();
        final saved = TimerSnapshot.fromMap(timer.snapshot().toMap());
        timer.dispose();
        now = now.add(_focus + const Duration(minutes: 1));
        timer = TimerViewModel(now: () => now);
        await timer.ready;
        follow(goal);
        timer.restore(saved);
        expect(timer.currentPhase, TimerPhase.breaking);
        expect(timer.getTotalStudyTime(), _focus);
      });
    }
  });

  group('iOS 잠금화면', () {
    const channel = MethodChannel('com.random_break_timer/live_activity');
    final shown = <Map<Object?, Object?>>[];

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      shown.clear();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
        if (call.method == 'startLiveActivity') {
          shown.add(call.arguments as Map);
        }
        return null;
      });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    });

    test('직접 목표 40분의 마지막 실시간 활동은 15분이고 휴식이 없다', () {
      timer.applyActiveSessionGoal(2400, isOneTime: true);
      run((pass) {
        timer.startStudy();
        pass(_focus + _rest + const Duration(milliseconds: 1200));
        expect(shown.last['remainingSeconds'], 900);
        expect(shown.last, isNot(contains('breakEndTimeStamp')));
      });
    });

    test('집중에 이어질 휴식의 종료 시각까지 넘긴다', () {
      timer.startStudy();

      final focusEnd = shown.single['endTimeStamp'] as int;
      expect(
        (shown.single['breakEndTimeStamp'] as int) - focusEnd,
        _rest.inMilliseconds,
      );
    });

    test('목표를 채우는 집중에는 휴식이 이어지지 않는다', () {
      timer.applyActiveSessionGoal(_focus.inSeconds, isOneTime: true);
      timer.startStudy();

      expect(shown.single, isNot(contains('breakEndTimeStamp')));
    });

    test('모임 목표를 채우는 집중에만 휴식이 이어지지 않는다', () async {
      final settings = Hive.box<dynamic>('settings_$_uid');
      await settings.put('group_focus_seconds_2026-12-22', {'other': 3600});
      timer.applyActiveSessionGoal(
        3600,
        isOneTime: false,
        day: '2026-12-22',
        groupGoal: const SessionGoal(
          id: 'group:study',
          type: SessionGoalType.group,
          title: '공부 모임',
          targetSeconds: 3600,
          groupId: 'study',
        ),
      );
      timer.startStudy();
      expect(shown.last, contains('breakEndTimeStamp'));

      timer.pause();
      await settings.put('group_focus_seconds_2026-12-22', {'study': 2100});
      timer.resume();
      expect(shown.last, isNot(contains('breakEndTimeStamp')));
    });

    test('시계가 뒤로 간 뒤 잠금화면과 재실행도 새 마감을 쓴다', () async {
      timer.startStudy();
      timer.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 10));
      timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      timer.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.subtract(const Duration(hours: 1));
      timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(shown.last['remainingSeconds'], 15 * 60);

      final saved = TimerSnapshot.fromMap(timer.snapshot().toMap());
      timer.dispose();
      now = now.add(const Duration(minutes: 1));
      timer = TimerViewModel(now: () => now);
      await timer.ready;
      timer.restore(saved);
      expect(timer.elapsedStudyTime, const Duration(minutes: 11));
      expect(timer.phaseRemaining, const Duration(minutes: 14));
    });

    test('실시간 알림을 끄면 띄우지 않는다', () async {
      await Hive.box<dynamic>('settings_$_uid')
          .put('realtime_notification_enabled', false);
      timer.startStudy();

      expect(shown, isEmpty);
    });
  });

  group('앱이 종료된 뒤', () {
    /// 저장된 값만 남기고 앱이 다시 켜진 상황을 만든다.
    Future<void> relaunchAt(DateTime at) async {
      final saved = TimerSnapshot.fromMap(timer.snapshot().toMap());
      timer.dispose();
      now = at;
      timer = TimerViewModel(now: () => now);
      await timer.ready;
      timer.applyActiveSessionGoal(const Duration(hours: 8).inSeconds,
          isOneTime: true);
      timer.restore(saved);
    }

    test('멈춘 채 다시 열어도 1초 미만의 집중을 이어간다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(milliseconds: 900));
        timer.pause();
      });
      await relaunchAt(now.add(const Duration(minutes: 10)));
      expect(timer.phaseRemaining, _focus);
      run((pass) {
        timer.resume();
        pass(const Duration(milliseconds: 100));
        expect(timer.phaseRemaining, const Duration(minutes: 24, seconds: 59));
        expect(timer.elapsedStudyTime, const Duration(seconds: 1));
      });
    });

    test('집중이 끝나기 전에 돌아오면 남은 시간을 이어서 센다', () async {
      run((_) => timer.startStudy());
      await relaunchAt(_startedAt.add(const Duration(minutes: 24)));

      expect(timer.currentPhase, TimerPhase.focusing);
      expect(timer.time, const Duration(minutes: 1));
      expect(timer.elapsedStudyTime, const Duration(minutes: 24));
    });

    test('이어서 센 집중도 처음 정한 시각에 끝난다', () async {
      run((_) => timer.startStudy());
      await relaunchAt(_startedAt.add(const Duration(minutes: 24)));
      run((pass) {
        // 다시 켠 앱의 시계를 가짜 시간 안에서 돌린다.
        timer.didChangeAppLifecycleState(AppLifecycleState.paused);
        timer.didChangeAppLifecycleState(AppLifecycleState.resumed);
        pass(const Duration(minutes: 1));
        expect(timer.currentPhase, TimerPhase.breakReady);
        expect(timer.getTotalStudyTime(), _focus);
      });
    });

    test('휴식 중에 종료돼도 앞선 집중과 남은 휴식이 남는다', () async {
      run((pass) {
        timer.startStudy();
        pass(_focus + const Duration(minutes: 1));
      });
      expect(timer.currentPhase, TimerPhase.breaking);
      final breakLeft = timer.breakTime;
      await relaunchAt(now.add(const Duration(minutes: 2)));

      expect(timer.currentPhase, TimerPhase.breaking);
      expect(timer.getTotalStudyTime(), _focus);
      expect(timer.breakTime, breakLeft - const Duration(minutes: 2));
    });

    test('멈춰 둔 휴식은 그대로이고, 남겨 둔 집중도 이어진다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 10));
        timer.startBreakTime();
        pass(const Duration(minutes: 2));
        timer.pause();
      });
      await relaunchAt(now.add(const Duration(minutes: 30)));

      expect(timer.currentPhase, TimerPhase.pausedBreak);
      expect(timer.breakTime, const Duration(minutes: 3));
      timer.startStudy();
      expect(timer.time, const Duration(minutes: 15));
      expect(timer.getTotalBreakTime(), const Duration(minutes: 2));
    });

    test('기기 시계가 뒤로 갔으면 저장된 값에서 멈춘다', () async {
      run((pass) {
        timer.startStudy();
        pass(const Duration(minutes: 10));
      });
      await relaunchAt(_startedAt.subtract(const Duration(hours: 3)));

      expect(timer.currentPhase, TimerPhase.pausedFocus);
      expect(timer.time, const Duration(minutes: 15));
    });
  });
}
