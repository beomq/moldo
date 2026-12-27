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

    test('목표를 바꾸면 그날의 목표만 바뀌고 다른 날은 그대로다', () async {
      await personalGoalStore.write(box, 3600, day: '2026-12-26');
      await personalGoalStore.write(box, 5400, day: '2026-12-27');
      await personalGoalStore.write(box, 1800, day: '2026-12-27');

      expect(personalGoalStore.readDay(box, '2026-12-25'), isNull);
      expect(personalGoalStore.readDay(box, '2026-12-26'), 3600);
      expect(personalGoalStore.readDay(box, '2026-12-27'), 1800);
      expect(await personalGoalStore.read(box), 1800);
    });

    test('집중을 시작한 날에 이미 목표가 있으면 덮어쓰지 않는다', () async {
      await box.put(PersonalGoalStore.secondsKey, 3600);
      await personalGoalStore.saveDayIfAbsent(box, '2026-12-26');
      await personalGoalStore.write(box, 7200, day: '2026-12-27');
      await personalGoalStore.saveDayIfAbsent(box, '2026-12-26');

      expect(personalGoalStore.readDay(box, '2026-12-26'), 3600);
    });
  });
}
