import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/core/account_service.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/notification_permission_flow.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/core/theme/theme_mode_service.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingsViewModel {
  SettingsViewModel({
    Future<void> Function()? widgetClear,
    Future<void> Function()? authSignOut,
  })  : _widgetClear = widgetClear ?? IosHomeWidgetService.clearPrivateData,
        _authSignOut = authSignOut;

  final Future<void> Function() _widgetClear;
  final Future<void> Function()? _authSignOut;

  String _uid() {
    return currentUserUid;
  }

  // 실시간(진행 중) 알림 허용 여부 조회 (기본 ON)
  Future<bool> isRealtimeNotificationEnabled() async {
    final box = await Hive.openBox('settings_${_uid()}');
    return box.get('realtime_notification_enabled', defaultValue: true) as bool;
  }

  // 실시간 알림 토글. 켤 때는 OS 알림 권한을 요청하고 실제 허용 여부를 반환한다.
  Future<bool> setRealtimeNotificationEnabled(bool enabled) async {
    final box = await Hive.openBox('settings_${_uid()}');
    if (enabled) {
      final granted = await NotificationManager().requestPermissions();
      // 권한이 거부되면 토글을 켜지 않는다.
      await box.put('realtime_notification_enabled', granted);
      if (granted) unawaited(refreshGroupNotices());
      return granted;
    }
    await box.put('realtime_notification_enabled', false);
    return false;
  }

  // 아침 8시 알림 여부 (기본 ON)
  Future<bool> isMorningReminderEnabled() async {
    final box = await Hive.openBox('settings_${_uid()}');
    return box.get('morning_reminder_enabled', defaultValue: true) as bool;
  }

  // 알림을 먼저 예약하거나 취소하고 저장해, 실패하면 저장된 값이 그대로다.
  // 켰는데 휴대폰이 알림을 보여 주지 않으면 false를 돌려준다.
  Future<bool> setMorningReminderEnabled(bool enabled) {
    final uid = _uid();
    return updateReminder(() async {
      final box = await Hive.openBox('settings_$uid');
      final manager = NotificationManager();
      var arrives = true;
      if (enabled) {
        arrives = await _allowNotifications(box, manager);
        await scheduleMorningFocusReminder(box);
        arrives = arrives && await manager.acceptsScheduledAlarms();
      } else {
        await manager.cancelNotification(NotificationManager.morningReminderId);
      }
      await box.put('morning_reminder_enabled', enabled);
      return arrives;
    });
  }

  // 모임 알림 설정. 키가 없으면 켜진 것으로 본다.
  Future<Map<String, bool>> groupNoticeSettings() async {
    final box = await Hive.openBox('settings_${_uid()}');
    return {
      for (final key in [
        groupNoticesEnabledKey,
        for (final kind in GroupNoticeKind.values) kind.settingKey,
      ])
        key: box.get(key, defaultValue: true) as bool,
    };
  }

  // 켰는데 휴대폰이 알림을 보여 주지 않으면 false를 돌려준다.
  Future<bool> setGroupNotice(String key, bool enabled) async {
    final box = await Hive.openBox('settings_${_uid()}');
    await box.put(key, enabled);
    final arrives = !enabled ||
        await _allowNotifications(box, NotificationManager(),
            exactAlarms: false);
    unawaited(refreshGroupNotices());
    return arrives;
  }

  Future<bool> _allowNotifications(
      Box<dynamic> box, NotificationManager manager,
      {bool exactAlarms = true}) async {
    final action = notificationPermissionAction(
      hasPrompted: box.get('notification_permission_prompted',
          defaultValue: false) as bool,
      isGranted: await manager.areNotificationsEnabled(),
      isAppEnabled: true,
      shouldWarnLateAlarm: false,
    );
    if (action != NotificationPermissionAction.request) {
      return action == NotificationPermissionAction.proceed;
    }
    await box.put('notification_permission_prompted', true);
    return manager.requestPermissions(exactAlarms: exactAlarms);
  }

  // 현재 로그아웃 처리
  Future<void> logout() async {
    try {
      await _widgetClear();
    } on Object catch (error) {
      debugPrint('[HomeWidget] 로그아웃 데이터 삭제 실패: $error');
    }
    await AccountService.signOut(endSession: _authSignOut);
  }

  // 테마 모드 조회 및 변경
  ThemeMode get currentThemeMode => ThemeModeService.current;

  Future<void> setThemeMode(ThemeMode mode) async {
    await ThemeModeService.set(mode);
  }

  // 설치된 앱의 버전. 예: 1.0.10 (16)
  Future<String> appVersion() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version} (${info.buildNumber})';
  }

  // 회원 탈퇴 처리. 실패하면 예외를 던진다.
  Future<void> unregister() => AccountService.deleteAccount();
}
