import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/meet_start_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';

/// 로그인해 있는 동안 모임 알림을 최신으로 두고, 누른 알림의 모임방을 연다.
class GroupNoticeHost extends StatefulWidget {
  const GroupNoticeHost({super.key, required this.onOpen, required this.child});

  /// 모임방을 열기 직전에 부른다. 닫으면 모임 목록으로 돌아가게 한다.
  final VoidCallback onOpen;
  final Widget child;

  @override
  State<GroupNoticeHost> createState() => _GroupNoticeHostState();
}

class _GroupNoticeHostState extends State<GroupNoticeHost>
    with WidgetsBindingObserver {
  final _uid = currentUserUid;
  final _service = SocialServiceFactory.create();
  late final StreamSubscription<List<MoldoGroup>> _groups;
  String? _languageCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _groups = _service.getMyGroupsStream(_uid).listen(
          (groups) => unawaited(MeetStartReminder.update(_uid, groups)),
          onError: (Object error) => debugPrint('[GroupNotice] $error'),
        );
    tappedGroupNotice.addListener(_openTapped);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openTapped();
      unawaited(NotificationManager().readLaunchTap());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = context.locale.languageCode;
    if (languageCode == _languageCode) return;
    _languageCode = languageCode;
    unawaited(PushService.instance.setLocale(languageCode));
    unawaited(MeetStartReminder.replan());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // 휴대폰 설정에서 권한을 바꾸고 돌아왔거나, 그사이 약속 시각이 바뀌었을 수 있다.
    unawaited(PushService.instance.sync());
    unawaited(_service.refreshGroups());
  }

  void _openTapped() {
    final notice = tappedGroupNotice.value;
    if (notice == null || !mounted) return;
    tappedGroupNotice.value = null;
    widget.onOpen();
    final navigator = Navigator.of(context);
    final route = GroupDetailBoardScreen.route(
      groupId: notice.groupId,
      socialService: _service,
      myUid: _uid,
      opensRequests: notice.kind == GroupNoticeKind.joinRequest,
    );
    Route<dynamic>? top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    // 이미 그 모임방을 보고 있으면 같은 화면을 겹쳐 열지 않는다. 신청 알림이면 신청
    // 목록이 열리게 바꿔 끼운다.
    if (top?.settings.name != route.settings.name) {
      unawaited(navigator.push(route));
    } else if (notice.kind == GroupNoticeKind.joinRequest) {
      unawaited(navigator.pushReplacement(route));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tappedGroupNotice.removeListener(_openTapped);
    unawaited(_groups.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
