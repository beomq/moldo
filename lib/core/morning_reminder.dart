import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/meet_start_reminder.dart';
import 'package:moldo/core/notification_manager.dart';

const _goalKey = 'morning_reminder_goal';
const _secondsKey = 'morning_reminder_seconds';

// 추천 갱신과 정산, 설정 변경, 계정 종료가 겹쳐도 마지막 요청이 남아야 한다.
Future<void>? _pending;

Future<T> updateReminder<T>(Future<T> Function() change) {
  final operation = (_pending ?? Future<void>.value()).then((_) => change());
  // 실패는 호출자에게 전달하되 다음 변경까지 막지는 않는다.
  final tail = operation.then<void>((_) {}, onError: (_, __) {});
  _pending = tail;
  tail.then((_) {
    if (identical(_pending, tail)) _pending = null;
  });
  return operation;
}

/// 계정이 끝나면 아침과 저녁, 모임 시작 알림을 함께 지운다. 하나를 못 지워도 나머지는 지운다.
Future<void> cancelRemindersOnSignOut() async {
  await updateReminder(() async {
    for (final id in const [
      NotificationManager.morningReminderId,
      NotificationManager.eveningReminderId,
    ]) {
      try {
        await NotificationManager().cancelNotification(id);
      } on Object catch (error) {
        debugPrint('[Reminder] 계정 종료 후 알림 $id 취소 실패: $error');
      }
    }
    try {
      await MeetStartReminder.clear();
    } on Object catch (error) {
      debugPrint('[Reminder] 계정 종료 후 모임 시작 알림 취소 실패: $error');
    }
  });
}

/// 타이머가 고른 목표를 기억해 설정에서 다시 켤 때도 같은 알림을 쓰고, 켜져
/// 있으면 예약한다. 알림 때문에 타이머가 멈추지 않게 실패는 여기서 끝낸다.
Future<void> prepareMorningReminder(
  Box<dynamic> settings, {
  required String goalTitle,
  required int focusSeconds,
}) async {
  try {
    await updateReminder(() async {
      await settings.putAll({_goalKey: goalTitle, _secondsKey: focusSeconds});
      if (settings.get('morning_reminder_enabled', defaultValue: true)
          as bool) {
        await scheduleMorningFocusReminder(settings);
      }
    });
  } on Object catch (error) {
    debugPrint('[MorningReminder] 예약 실패: $error');
  }
}

Future<void> scheduleMorningFocusReminder(Box<dynamic> settings) {
  final goal = settings.get(_goalKey, defaultValue: '오늘의') as String;
  final seconds = settings.get(_secondsKey, defaultValue: 25 * 60) as int;
  return NotificationManager().scheduleMorningReminder(
    title: '오늘도 집중할 시간이에요',
    body: '$goal 목표로 ${seconds ~/ 60}분 집중을 시작해 보세요.',
  );
}
