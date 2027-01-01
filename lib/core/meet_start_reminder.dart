import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/utils/meet_day_helper.dart';
import 'package:moldo/data/model/moldo_group.dart';

typedef MeetStart = ({DateTime at, MoldoGroup group});

/// 앞으로 7일 안의 모임 약속을 이른 순서로 고른다.
///
/// 방장이 바꾼 시각은 앱을 열어야 알 수 있다. 되풀이해 예약하지 않고 7일치만
/// 두어, 앱을 열지 않는 동안 옛 시각에 계속 울리지 않게 한다.
List<MeetStart> upcomingMeetStarts(
  List<MoldoGroup> groups, {
  required DateTime now,
  required String uid,
}) {
  final starts = <MeetStart>[];
  final end = now.add(const Duration(days: 7));
  for (final group in groups) {
    if (group.meetTime == 'none') continue;
    final [hour, minute] = group.meetTime.split(':').map(int.parse).toList();
    final isDoneToday = group.checkedInMembers.contains(uid) ||
        group.excusedMembers.contains(uid);
    for (var day = isDoneToday ? 1 : 0; day <= 7; day++) {
      final at = DateTime(now.year, now.month, now.day + day, hour, minute);
      if (at.isAfter(now) &&
          !at.isAfter(end) &&
          isMeetDayToday(group.meetDays, at)) {
        starts.add((at: at, group: group));
      }
    }
  }
  starts.sort((a, b) => a.at.compareTo(b.at));
  // iOS는 앱 하나의 예약을 64개까지만 받는다. 타이머와 아침 알림의 자리를 남긴다.
  return starts.take(NotificationManager.maxMeetStarts).toList();
}

/// 모임 약속 시각의 알림을 예약해 둔다.
abstract final class MeetStartReminder {
  static ({String uid, List<MoldoGroup> groups})? _latest;
  static String? _planned;

  /// 내 모임을 새로 읽을 때마다 부른다.
  static Future<void> update(String uid, List<MoldoGroup> groups) {
    _latest = (uid: uid, groups: groups);
    return replan();
  }

  /// 설정, 권한, 언어가 바뀌면 마지막으로 읽은 모임으로 다시 예약한다.
  static Future<void> replan() async {
    try {
      await updateReminder(_replan);
    } on Object catch (error) {
      _planned = null;
      debugPrint('[MeetStart] 예약 실패: $error');
    }
  }

  static Future<void> _replan() async {
    final uid = currentUserUid;
    final manager = NotificationManager();
    final settings = await Hive.openBox<dynamic>('settings_$uid');
    final isEnabled =
        enabledGroupNotices(settings).contains(GroupNoticeKind.meetStart) &&
            await manager.areNotificationsEnabled();
    final latest = _latest;
    // 아직 모임을 읽지 못했으면 지난번에 예약한 것을 그대로 둔다.
    if (isEnabled && latest?.uid != uid) return;
    final starts = [
      if (isEnabled)
        for (final start in upcomingMeetStarts(latest!.groups,
            now: DateTime.now(), uid: uid))
          (
            at: start.at,
            notice: GroupNotice(GroupNoticeKind.meetStart, start.group.groupId),
            title: start.group.groupName,
          ),
    ];
    final body = 'group_notice.meet_start'.tr();
    final plan = '$uid $body ${[
      for (final start in starts)
        '${start.at} ${start.notice.payload} ${start.title}',
    ]}';
    if (plan == _planned) return;
    _planned = null;
    await manager.cancelMeetStarts();
    for (final (index, start) in starts.indexed) {
      await manager.scheduleMeetStart(
        index,
        start.notice,
        title: start.title,
        body: body,
        at: start.at,
      );
    }
    _planned = plan;
  }

  /// 로그아웃하거나 탈퇴하면 예약을 모두 지운다. [updateReminder] 안에서 부른다.
  static Future<void> clear() {
    _latest = null;
    _planned = null;
    return NotificationManager().cancelMeetStarts();
  }
}
