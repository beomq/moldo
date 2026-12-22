import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/timer/session_choice.dart';

/// 모임이 정한 집중 목표와 모이는 요일.
class GroupGoal {
  const GroupGoal({
    required this.groupId,
    required this.title,
    required this.targetSeconds,
    required this.meetDays,
  });

  final String groupId;
  final String title;
  final int targetSeconds;
  final List<int> meetDays;

  SessionGoal toSessionGoal() => SessionGoal(
        id: 'group:$groupId',
        type: SessionGoalType.group,
        title: title,
        targetSeconds: targetSeconds,
        groupId: groupId,
      );
}

/// 마지막으로 받은 모임 목표를 보관한다.
///
/// 집중을 시작할 때 서버 응답을 기다리지 않고, 연결이 끊겨 있어도 고른 모임이
/// 빠지지 않게 한다.
class GroupGoalStore {
  const GroupGoalStore();

  static const key = 'group_goals_v1';

  List<GroupGoal> read(Box<dynamic> box) {
    final raw = box.get(key);
    if (raw is! String) return const [];
    return [
      for (final item in jsonDecode(raw) as List)
        GroupGoal(
          groupId: item['groupId'] as String,
          title: item['title'] as String,
          targetSeconds: item['targetSeconds'] as int,
          meetDays: List<int>.from(item['meetDays'] as List),
        ),
    ];
  }

  /// 저장된 내용과 달라졌으면 true를 돌려준다.
  Future<bool> write(Box<dynamic> box, Iterable<GroupGoal> goals) async {
    final encoded = jsonEncode([
      for (final goal in goals)
        {
          'groupId': goal.groupId,
          'title': goal.title,
          'targetSeconds': goal.targetSeconds,
          'meetDays': goal.meetDays,
        },
    ]);
    if (box.get(key, defaultValue: '[]') == encoded) return false;
    await box.put(key, encoded);
    return true;
  }
}

const groupGoalStore = GroupGoalStore();
