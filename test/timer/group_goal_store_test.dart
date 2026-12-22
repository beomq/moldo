import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/timer/group_goal_store.dart';
import 'package:moldo/timer/session_choice.dart';

void main() {
  late Directory directory;
  late Box<dynamic> box;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('group_goal_store_');
    Hive.init(directory.path);
    box = await Hive.openBox<dynamic>('settings');
  });

  tearDown(() async {
    await box.close();
    await directory.delete(recursive: true);
  });

  const goal = GroupGoal(
    groupId: 'a',
    title: '공부 모임',
    targetSeconds: 3600,
    meetDays: [1, 3],
  );

  test('받은 적이 없으면 비어 있다', () {
    expect(groupGoalStore.read(box), isEmpty);
  });

  test('저장한 모임을 집중 목표로 되살린다', () async {
    await groupGoalStore.write(box, const [goal]);

    final restored = groupGoalStore.read(box).single;
    expect(restored.meetDays, [1, 3]);
    final sessionGoal = restored.toSessionGoal();
    expect(sessionGoal.id, 'group:a');
    expect(sessionGoal.type, SessionGoalType.group);
    expect(sessionGoal.groupId, 'a');
    expect(sessionGoal.title, '공부 모임');
    expect(sessionGoal.targetSeconds, 3600);
  });

  test('내용이 달라졌을 때만 바뀌었다고 알린다', () async {
    expect(await groupGoalStore.write(box, const []), isFalse);
    expect(await groupGoalStore.write(box, const [goal]), isTrue);
    expect(await groupGoalStore.write(box, const [goal]), isFalse);
    expect(await groupGoalStore.write(box, const []), isTrue);
    expect(groupGoalStore.read(box), isEmpty);
  });
}
