import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

/// 모임을 만들거나 들어간 뒤 모임 알림을 받을지 묻는다.
///
/// 휴대폰의 권한 창은 타이머와 합쳐 한 번만 띄운다. 여기서 나중에 하기를 고르면
/// 권한 창은 뜨지 않으므로, 타이머는 처음 시작할 때 제 이유로 물을 수 있다.
Future<void> offerGroupNotices(BuildContext context) async {
  final manager = NotificationManager();
  if (await manager.areNotificationsEnabled()) return;
  final settings = await Hive.openBox<dynamic>('settings_$currentUserUid');
  if (settings.get('notification_permission_prompted', defaultValue: false)
          as bool ||
      settings.get('group_notices_offered', defaultValue: false) as bool ||
      enabledGroupNotices(settings).isEmpty ||
      !context.mounted) {
    return;
  }

  final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => SegaDialog(
          kicker: 'group_notice.label'.tr(),
          title: 'group_notice.offer_title'.tr(),
          body: Text('group_notice.offer_body'.tr()),
          actions: [
            SegaButton(
              label: 'group_notice.later'.tr(),
              variant: SegaButtonVariant.ghost,
              onPressed: () => Navigator.pop(context, false),
            ),
            SegaButton(
              label: 'group_notice.accept'.tr(),
              variant: SegaButtonVariant.brand,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ) ??
      false;
  await settings.put('group_notices_offered', true);
  if (!accepted) return;

  await settings.put('notification_permission_prompted', true);
  if (!await manager.requestPermissions(exactAlarms: false)) {
    if (context.mounted) {
      AppToast.show(context, 'group_notice.blocked'.tr(),
          type: AppToastType.info);
    }
    return;
  }
  unawaited(refreshGroupNotices());
  // 권한을 받기 전에 예약한 아침 알림은 iOS가 버리므로 다시 예약한다.
  if (settings.get('morning_reminder_enabled', defaultValue: true) as bool) {
    await updateReminder(() => scheduleMorningFocusReminder(settings));
  }
}
