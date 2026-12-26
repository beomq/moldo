import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/notification_manager.dart';

const _goalKey = 'morning_reminder_goal';
const _secondsKey = 'morning_reminder_seconds';

/// 타이머가 고른 목표를 기억해, 설정에서 다시 켤 때도 같은 알림을 예약한다.
Future<void> rememberMorningFocus(
  Box<dynamic> settings, {
  required String goalTitle,
  required int focusSeconds,
}) =>
    settings.putAll({_goalKey: goalTitle, _secondsKey: focusSeconds});

Future<void> scheduleMorningFocusReminder(Box<dynamic> settings) {
  final goal = settings.get(_goalKey, defaultValue: '오늘의') as String;
  final seconds = settings.get(_secondsKey, defaultValue: 25 * 60) as int;
  return NotificationManager().scheduleMorningReminder(
    title: '내일도 숨 돌리는 중',
    body: '$goal 목표로 ${seconds ~/ 60}분 몰두를 시작해 보세요.',
  );
}
