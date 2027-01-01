import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';

/// 모임 알림의 종류. [id]는 서버가 보내는 이름과 같다.
enum GroupNoticeKind {
  joinRequest('join_request'),
  joinApproved('join_approved'),

  /// 서버가 모르는 일이라 기기가 예약한다.
  meetStart('meet_start');

  const GroupNoticeKind(this.id);

  final String id;

  bool get isPush => this != meetStart;
  String get settingKey => 'group_notice_$id';
}

const groupNoticesEnabledKey = 'group_notices_enabled';

/// 이 기기에서 받기로 한 모임 알림. 따로 끄지 않았으면 모두 받는다.
Set<GroupNoticeKind> enabledGroupNotices(Box<dynamic> settings) => {
      if (settings.get(groupNoticesEnabledKey, defaultValue: true) as bool)
        for (final kind in GroupNoticeKind.values)
          if (settings.get(kind.settingKey, defaultValue: true) as bool) kind,
    };

/// 누르면 모임방을 여는 알림 하나.
@immutable
class GroupNotice {
  const GroupNotice(this.kind, this.groupId);

  final GroupNoticeKind kind;
  final String groupId;

  /// 모임 알림이 아니거나 이 버전이 모르는 종류면 null이다.
  static GroupNotice? fromData(Map<String, dynamic> data) {
    final groupId = data['groupId'];
    for (final kind in GroupNoticeKind.values) {
      if (kind.id == data['kind'] && groupId is String) {
        return GroupNotice(kind, groupId);
      }
    }
    return null;
  }

  static GroupNotice? fromPayload(String? payload) => payload == null
      ? null
      : fromData(jsonDecode(payload) as Map<String, dynamic>);

  String get payload => jsonEncode({'kind': kind.id, 'groupId': groupId});
}

/// 사용자가 누른 알림. 모임방을 열 수 있는 화면이 준비되면 가져간다.
final ValueNotifier<GroupNotice?> tappedGroupNotice = ValueNotifier(null);
