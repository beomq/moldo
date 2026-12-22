import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/status.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

const _uid = 'local_test_user';
const _focus = Duration(minutes: 25);
const _rest = Duration(minutes: 5);
final _startedAt = DateTime(2026, 12, 22, 14);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (_) async => true,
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
    await pumpEventQueue();
    timer.initialize(targetStudy: _focus, minBreak: _rest, maxBreak: _rest);
    await pumpEventQueue();
    timer.applyActiveSessionGoal(const Duration(hours: 8).inSeconds,
        isOneTime: true);
  });

  tearDown(() async {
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
}
