import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/timer/timer_snapshot.dart';

class ActiveSessionSnapshot {
  const ActiveSessionSnapshot({
    required this.userId,
    required this.settlementId,
    required this.rewardDay,
    required this.timer,
    required this.primaryGoal,
    required this.targetGroups,
    this.dailyGoalSeconds,
  });

  static const version = 2;

  final String userId;
  final String settlementId;
  final String rewardDay;
  final TimerSnapshot timer;
  final SessionGoal primaryGoal;
  final List<SessionGoal> targetGroups;

  /// 모임으로 집중할 때 달성률에 쓰는, 시작할 때의 내 하루 목표. 다른 집중에는 없다.
  final int? dailyGoalSeconds;

  SessionStartPlan get plan => SessionStartPlan(
        primaryGoal: primaryGoal,
        targetGroups: targetGroups,
      );

  Map<String, dynamic> toMap() => {
        'version': version,
        'userId': userId,
        'settlementId': settlementId,
        'rewardDay': rewardDay,
        'timer': timer.toMap(),
        'primaryGoal': _goalToMap(primaryGoal),
        'targetGroups': targetGroups.map(_goalToMap).toList(growable: false),
        'dailyGoalSeconds': dailyGoalSeconds,
      };

  factory ActiveSessionSnapshot.fromMap(Map<dynamic, dynamic> map) {
    if (map['version'] != version) {
      throw const FormatException('지원하지 않는 세션 스냅샷 버전입니다.');
    }
    try {
      final rawGroups = map['targetGroups'] as Iterable? ?? const [];
      return ActiveSessionSnapshot(
        userId: map['userId'] as String,
        settlementId: map['settlementId'] as String,
        rewardDay: map['rewardDay'] as String,
        timer: TimerSnapshot.fromMap(map['timer'] as Map),
        primaryGoal: _goalFromMap(
          Map<dynamic, dynamic>.from(map['primaryGoal'] as Map),
        ),
        targetGroups: rawGroups
            .map(
              (value) => _goalFromMap(Map<dynamic, dynamic>.from(value as Map)),
            )
            .toList(growable: false),
        dailyGoalSeconds: map['dailyGoalSeconds'] as int?,
      );
    } on Object catch (error) {
      throw FormatException('손상된 세션 스냅샷입니다.', error);
    }
  }

  static Map<String, dynamic> _goalToMap(SessionGoal goal) => {
        'id': goal.id,
        'type': goal.type.name,
        'title': goal.title,
        'targetSeconds': goal.targetSeconds,
        'groupId': goal.groupId,
      };

  static SessionGoal _goalFromMap(Map<dynamic, dynamic> map) {
    return SessionGoal(
      id: map['id'] as String,
      type: SessionGoalType.values.byName(map['type'] as String),
      title: map['title'] as String,
      targetSeconds: map['targetSeconds'] as int,
      groupId: map['groupId'] as String?,
    );
  }
}

class ActiveSessionStore {
  static const key = 'active_timer_session_v1';
  Future<void> _tail = Future.value();

  Future<void> save(Box<dynamic> box, ActiveSessionSnapshot snapshot) {
    final operation = _tail.then((_) => box.put(key, snapshot.toMap()));
    _tail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }

  Future<ActiveSessionSnapshot?> read(
    Box<dynamic> box, {
    required String userId,
  }) async {
    await _tail;
    final raw = box.get(key);
    if (raw is! Map) return null;
    try {
      final snapshot =
          ActiveSessionSnapshot.fromMap(Map<dynamic, dynamic>.from(raw));
      return snapshot.userId == userId ? snapshot : null;
    } on FormatException {
      await box.delete(key);
      return null;
    }
  }

  Future<void> clear(
    Box<dynamic> box, {
    required String settlementId,
  }) {
    final operation = _tail.then((_) async {
      final raw = box.get(key);
      if (raw is! Map || raw['settlementId'] != settlementId) return;
      await box.delete(key);
    });
    _tail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }
}

final activeSessionStore = ActiveSessionStore();
