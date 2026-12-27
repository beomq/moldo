import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/model/duration_adapter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/ui/timer/timer_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (_) async => true,
  );
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('study_settlement_');
    Hive.init(tempDirectory.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(StudyDataAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(DurationAdapter());
    }
  });

  tearDown(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  test('같은 정산 ID의 공부 기록은 한 번만 합산한다', () async {
    final viewModel = TimerViewModel();
    final data = StudyData(
      date: '2026-09-03',
      totalStudyTime: const Duration(minutes: 1).toString(),
      targetedStudyTime: const Duration(minutes: 30).toString(),
      totalBreakTime: Duration.zero.toString(),
      studyAndBreakTime: const [Duration(minutes: 1), Duration.zero],
    );

    await viewModel.saveStudyData(data, settlementId: 'settlement-1');
    final settings = await Hive.openBox('settings_local_test_user');
    final pending = Map<dynamic, dynamic>.from(
      settings.get('study_projection_v1_settlement-1') as Map,
    )..['committed'] = false;
    await settings.put('study_projection_v1_settlement-1', pending);
    await viewModel.saveStudyData(data, settlementId: 'settlement-1');

    final box = await Hive.openBox<StudyData>('local_test_user');
    expect(box.length, 1);
    expect(
      viewModel.stringToDuration(box.values.single.totalStudyTime),
      const Duration(minutes: 1),
    );
    expect(
      (settings.get('study_projection_v1_settlement-1') as Map)['committed'],
      isTrue,
    );
  });

  test('다른 정산 ID의 공부 기록은 각각 합산한다', () async {
    final viewModel = TimerViewModel();
    StudyData data() => StudyData(
          date: '2026-09-03',
          totalStudyTime: const Duration(minutes: 1).toString(),
          targetedStudyTime: const Duration(minutes: 30).toString(),
          totalBreakTime: Duration.zero.toString(),
          studyAndBreakTime: const [Duration(minutes: 1), Duration.zero],
        );

    await viewModel.saveStudyData(data(), settlementId: 'settlement-1');
    await viewModel.saveStudyData(data(), settlementId: 'settlement-2');

    final box = await Hive.openBox<StudyData>('local_test_user');
    expect(
      viewModel.stringToDuration(box.values.single.totalStudyTime),
      const Duration(minutes: 2),
    );
    final settings = await Hive.openBox('settings_local_test_user');
    expect(
      (settings.get('study_projection_v1_settlement-2') as Map)['committed'],
      isTrue,
    );
  });

  for (final isGoalFirst in [true, false]) {
    test('목표 ${isGoalFirst ? '있는' : '없는'} 집중을 먼저 해도 목표 없는 집중은 따로 합산한다',
        () async {
      final viewModel = TimerViewModel();
      StudyData session(int minutes, {required bool hasGoal}) => StudyData(
            date: '2026-09-03',
            totalStudyTime: Duration(minutes: minutes).toString(),
            targetedStudyTime: Duration(hours: hasGoal ? 1 : 0).toString(),
            totalBreakTime: Duration.zero.toString(),
            studyAndBreakTime: [Duration(minutes: minutes), Duration.zero],
          );
      final sessions = [
        session(50, hasGoal: true),
        session(10, hasGoal: false),
      ];
      final ordered = isGoalFirst ? sessions : sessions.reversed.toList();

      for (final (index, data) in [...ordered, ...ordered].indexed) {
        await viewModel.saveStudyData(data, settlementId: 'settlement-$index');
      }

      final box = await Hive.openBox<StudyData>('local_test_user');
      final minutesByTarget = {
        for (final item in box.values)
          viewModel.stringToDuration(item.targetedStudyTime).inMinutes:
              viewModel.stringToDuration(item.totalStudyTime).inMinutes,
      };
      expect(box.length, 2);
      expect(minutesByTarget, {60: 100, 0: 20});
      expect(
        await viewModel.getStudyDurationForDay('2026-09-03'),
        const Duration(hours: 2),
      );
    });
  }
}
