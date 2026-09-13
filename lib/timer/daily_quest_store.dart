import 'package:hive/hive.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/timer/timer_engine.dart';

class DailyQuestState {
  const DailyQuestState({
    required this.focusMinutes,
    required this.sessionCount,
    required this.intervalCount,
    required this.claimed,
  });

  final int focusMinutes;
  final int sessionCount;
  final int intervalCount;
  final Map<int, bool> claimed;

  bool isClaimed(int questNumber) => claimed[questNumber] ?? false;
  int progress(int questNumber) => switch (questNumber) {
        1 => focusMinutes,
        2 => sessionCount,
        3 => intervalCount,
        _ => throw RangeError.range(questNumber, 1, 3, 'questNumber'),
      };
}

class QuestClaimResult {
  const QuestClaimResult({required this.awarded, required this.gems});
  final bool awarded;
  final int gems;
}

class DailyQuestStore {
  static const rewardGems = 15;
  static const _settlementsKey = 'quest_settlements_v1';
  static Future<void> _tail = Future.value();

  Future<DailyQuestState> refresh({
    required Box<dynamic> settingsBox,
    required Box<StudyData> studyBox,
    required DateTime now,
  }) =>
      _enqueue(() async {
        final day = _day(now);
        await _resetIfNeeded(settingsBox, day);
        final focus = studyBox.values
            .where((data) => data.date == day)
            .fold<Duration>(
              Duration.zero,
              (total, data) =>
                  total + TimerEngine.stringToDuration(data.totalStudyTime),
            )
            .inMinutes;
        if (settingsBox.get('quest_progress_1', defaultValue: 0) != focus) {
          await settingsBox.put('quest_progress_1', focus);
        }
        return DailyQuestState(
          focusMinutes: focus,
          sessionCount:
              settingsBox.get('quest_progress_2', defaultValue: 0) as int,
          intervalCount:
              settingsBox.get('quest_progress_3', defaultValue: 0) as int,
          claimed: {
            for (var quest = 1; quest <= 3; quest++)
              quest: settingsBox.get('quest_claimed_$quest',
                  defaultValue: false) as bool,
          },
        );
      });

  Future<void> recordSettlement({
    required Box<dynamic> settingsBox,
    required String settlementId,
    required bool isInterval,
    required DateTime now,
  }) =>
      _enqueue(() async {
        await _resetIfNeeded(settingsBox, _day(now));
        final settlements = Set<String>.from(
          settingsBox.get(_settlementsKey) as Iterable? ?? const [],
        );
        if (!settlements.add(settlementId)) return;
        final sessionCount =
            settingsBox.get('quest_progress_2', defaultValue: 0) as int;
        final intervalCount =
            settingsBox.get('quest_progress_3', defaultValue: 0) as int;
        await settingsBox.putAll({
          'quest_progress_2': sessionCount + 1,
          'quest_progress_3': intervalCount + (isInterval ? 1 : 0),
          _settlementsKey: settlements
              .toList(growable: false)
              .skip((settlements.length - 500).clamp(0, settlements.length))
              .toList(growable: false),
        });
      });

  Future<QuestClaimResult> claim({
    required Box<dynamic> settingsBox,
    required int questNumber,
    required DateTime now,
  }) =>
      _enqueue(() async {
        if (questNumber < 1 || questNumber > 3) {
          throw RangeError.range(questNumber, 1, 3, 'questNumber');
        }
        await _resetIfNeeded(settingsBox, _day(now));
        final target = questNumber == 1 ? 30 : 1;
        final progress = settingsBox.get('quest_progress_$questNumber',
            defaultValue: 0) as int;
        final claimed = settingsBox.get('quest_claimed_$questNumber',
            defaultValue: false) as bool;
        final currentGems =
            settingsBox.get('moldo_gems', defaultValue: 0) as int;
        if (claimed || progress < target) {
          return QuestClaimResult(awarded: false, gems: currentGems);
        }
        final gems = currentGems + rewardGems;
        await settingsBox.putAll({
          'moldo_gems': gems,
          'quest_claimed_$questNumber': true,
        });
        return QuestClaimResult(awarded: true, gems: gems);
      });

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final queued = _tail.then((_) => operation());
    _tail = queued.then<void>((_) {}, onError: (_, __) {});
    return queued;
  }

  Future<void> _resetIfNeeded(Box<dynamic> box, String day) async {
    if (box.get('daily_quest_completed_date', defaultValue: '') == day) return;
    await box.putAll({
      'daily_quest_completed_date': day,
      'quest_claimed_1': false,
      'quest_claimed_2': false,
      'quest_claimed_3': false,
      'quest_progress_1': 0,
      'quest_progress_2': 0,
      'quest_progress_3': 0,
    });
  }

  String _day(DateTime date) => date.toIso8601String().substring(0, 10);
}
