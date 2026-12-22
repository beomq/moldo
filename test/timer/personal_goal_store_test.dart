import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/timer/personal_goal_store.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> box;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('moldo_goal_test_');
    Hive.init(tempDirectory.path);
    box = await Hive.openBox<dynamic>('settings');
  });

  tearDown(() async {
    await box.close();
    await tempDirectory.delete(recursive: true);
  });

  group('PersonalGoalStore', () {
    test('초 단위 목표를 우선해서 읽는다', () async {
      await box.put(PersonalGoalStore.secondsKey, 5400);
      await box.put(PersonalGoalStore.legacyMinutesKey, 30);

      final seconds = await personalGoalStore.read(box);

      expect(seconds, 5400);
    });

    test('분 단위 구버전 목표를 초 단위 키로 이관한다', () async {
      await box.put(PersonalGoalStore.legacyMinutesKey, 45);

      final seconds = await personalGoalStore.read(box);

      expect(seconds, 2700);
      expect(box.get(PersonalGoalStore.secondsKey), 2700);
    });

    test('저장된 목표가 없으면 기본 2시간을 기록한다', () async {
      final seconds = await personalGoalStore.read(box);

      expect(seconds, 7200);
      expect(box.get(PersonalGoalStore.secondsKey), 7200);
    });

    test('15분 미만 개인 목표 저장을 거부한다', () async {
      expect(
        () => personalGoalStore.write(box, 899),
        throwsRangeError,
      );
    });
  });
}
