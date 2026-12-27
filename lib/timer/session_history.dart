import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/timer/timer_engine.dart';

bool isRecordableSession(Duration focused) =>
    focused >= const Duration(minutes: 1);

/// 정산마다 공부 기록에 반영한 값을 남기는 키의 앞부분.
const studyProjectionKeyPrefix = 'study_projection_v1_';

class SettledSessionSummary {
  const SettledSessionSummary({
    required this.settlementId,
    required this.rewardDay,
    required this.focusedSeconds,
    required this.goalLabels,
    required this.groupLabels,
  });

  static const version = 1;
  static const keyPrefix = 'session_summary_v1_';

  final String settlementId;
  final String rewardDay;
  final int focusedSeconds;
  final List<String> goalLabels;
  final List<String> groupLabels;

  Duration get focused => Duration(seconds: focusedSeconds);

  Map<String, dynamic> toMap() => {
        'version': version,
        'rewardDay': rewardDay,
        'focusedSeconds': focusedSeconds,
        'goals': [
          ...goalLabels.map((label) => {'label': label, 'groupId': null}),
          ...groupLabels.map((label) => {'label': label, 'groupId': 'group'}),
        ],
      };

  factory SettledSessionSummary.fromMap(
    String settlementId,
    Map<dynamic, dynamic> map,
  ) {
    if (map['version'] != version) {
      throw const FormatException('지원하지 않는 세션 기록 버전입니다.');
    }
    try {
      final goals = (map['goals'] as Iterable)
          .map((value) => Map<dynamic, dynamic>.from(value as Map))
          .toList(growable: false);
      return SettledSessionSummary(
        settlementId: settlementId,
        rewardDay: map['rewardDay'] as String,
        focusedSeconds: map['focusedSeconds'] as int,
        goalLabels: goals
            .where((goal) => goal['groupId'] == null)
            .map((goal) => goal['label'] as String)
            .toList(growable: false),
        groupLabels: goals
            .where((goal) => goal['groupId'] != null)
            .map((goal) => goal['label'] as String)
            .toList(growable: false),
      );
    } on Object catch (error) {
      throw FormatException('세션 기록이 손상되었습니다.', error);
    }
  }
}

List<SettledSessionSummary> sortSettledSessionSummaries(
  Iterable<SettledSessionSummary> summaries,
) {
  return [...summaries]..sort((left, right) {
      final byDay = right.rewardDay.compareTo(left.rewardDay);
      return byDay != 0
          ? byDay
          : right.settlementId.compareTo(left.settlementId);
    });
}

class SessionHistoryStore {
  static const maxEntries = 500;
  Future<void> _tail = Future.value();

  /// 지운 요약을 상자의 키와 함께 돌려준다. 그대로 다시 넣으면 되살아난다.
  ///
  /// 목표가 있는 집중과 없는 집중은 기록이 따로라 [hasGoal]이 같은 요약만 지운다.
  Future<Map<String, dynamic>> removeDay(
    Box<dynamic> box,
    String rewardDay, {
    required bool hasGoal,
  }) async {
    final removed = <String, dynamic>{
      for (final key in box.keys.whereType<String>())
        if (key.startsWith(SettledSessionSummary.keyPrefix) &&
            (box.get(key) as Map?)?['rewardDay'] == rewardDay &&
            _hasGoal(box, key) == hasGoal)
          key: box.get(key),
    };
    await box.deleteAll(removed.keys);
    return removed;
  }

  /// 요약에는 목표 시간이 없어, 같은 정산이 남긴 공부 기록에서 읽는다.
  bool _hasGoal(Box<dynamic> box, String summaryKey) {
    final id = summaryKey.substring(SettledSessionSummary.keyPrefix.length);
    final projection = box.get('$studyProjectionKeyPrefix$id');
    if (projection is! Map) return true;
    return TimerEngine.hasTarget(
      (projection['after'] as Map)['targetedStudyTime'] as String,
    );
  }

  Future<SettledSessionSummary> saveIfAbsent(
    Box<dynamic> box,
    SettledSessionSummary summary,
  ) {
    final operation = _tail.then((_) async {
      final key = '${SettledSessionSummary.keyPrefix}${summary.settlementId}';
      final existing = box.get(key);
      if (existing is Map) {
        return SettledSessionSummary.fromMap(summary.settlementId, existing);
      }
      await box.put(key, summary.toMap());
      final keys = box.keys
          .whereType<String>()
          .where((value) => value.startsWith(SettledSessionSummary.keyPrefix))
          .toList()
        ..sort();
      final expiredCount =
          keys.length > maxEntries ? keys.length - maxEntries : 0;
      for (final expired in keys.take(expiredCount)) {
        await box.delete(expired);
      }
      return summary;
    });
    _tail = operation.then<void>((_) {}, onError: (_, __) {});
    return operation;
  }
}

final sessionHistoryStore = SessionHistoryStore();
