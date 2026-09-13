import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/live_activity_manager.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/theme/theme_mode_service.dart';

enum RealtimeNotificationStatus {
  enabled,
  disabledByUser,
  notificationPermissionDenied,
  liveActivityDisabled,
  liveActivityUnsupported,
}

class RealtimeNotificationResult {
  const RealtimeNotificationResult(this.status);

  final RealtimeNotificationStatus status;
  bool get enabled => status == RealtimeNotificationStatus.enabled;
}

class SettingsViewModel {
  SettingsViewModel({
    Future<void> Function()? widgetClear,
    Future<void> Function()? authSignOut,
    Future<LiveActivityAuthorization> Function()? liveActivityAuthorization,
    Future<bool> Function()? notificationPermission,
  })  : _widgetClear = widgetClear ?? IosHomeWidgetService.clearPrivateData,
        _authSignOut = authSignOut,
        _liveActivityAuthorization = liveActivityAuthorization ??
            LiveActivityManager().authorizationStatus,
        _notificationPermission =
            notificationPermission ?? NotificationManager().requestPermissions;

  final Future<void> Function() _widgetClear;
  final Future<void> Function()? _authSignOut;
  final Future<LiveActivityAuthorization> Function() _liveActivityAuthorization;
  final Future<bool> Function() _notificationPermission;

  String _uid() {
    return currentUserUid;
  }

  // 실시간(진행 중) 알림 허용 여부 조회 (기본 ON)
  Future<bool> isRealtimeNotificationEnabled() async {
    final box = await Hive.openBox('settings_${_uid()}');
    return box.get('realtime_notification_enabled', defaultValue: true) as bool;
  }

  // 실시간 알림 토글. 켤 때는 OS 알림 권한을 요청하고 실제 허용 여부를 반환한다.
  Future<RealtimeNotificationResult> setRealtimeNotificationEnabled(
    bool enabled,
  ) async {
    final box = await Hive.openBox('settings_${_uid()}');
    if (!enabled) {
      await box.put('realtime_notification_enabled', false);
      return const RealtimeNotificationResult(
        RealtimeNotificationStatus.disabledByUser,
      );
    }

    final RealtimeNotificationStatus status;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      status = switch (await _liveActivityAuthorization()) {
        LiveActivityAuthorization.enabled => RealtimeNotificationStatus.enabled,
        LiveActivityAuthorization.disabled =>
          RealtimeNotificationStatus.liveActivityDisabled,
        LiveActivityAuthorization.unsupported =>
          RealtimeNotificationStatus.liveActivityUnsupported,
      };
    } else {
      status = await _notificationPermission()
          ? RealtimeNotificationStatus.enabled
          : RealtimeNotificationStatus.notificationPermissionDenied;
    }
    final result = RealtimeNotificationResult(status);
    await box.put('realtime_notification_enabled', result.enabled);
    return result;
  }

  // 현재 로그아웃 처리
  Future<void> logout() async {
    try {
      await _widgetClear();
    } on Object catch (error) {
      debugPrint('[HomeWidget] 로그아웃 데이터 삭제 실패: $error');
    }
    final injectedSignOut = _authSignOut;
    if (injectedSignOut != null) {
      await injectedSignOut();
    } else if (isMockMode) {
      MockAuthSession.signOut();
    } else {
      await FirebaseAuth.instance.signOut();
    }
  }

  // 테마 모드 조회 및 변경
  ThemeMode get currentThemeMode => ThemeModeService.current;

  Future<void> setThemeMode(ThemeMode mode) async {
    await ThemeModeService.set(mode);
  }

  // 회원 탈퇴 처리
  Future<void> unregister() async {
    try {
      await IosHomeWidgetService.clearPrivateData();
      await FirebaseAuth.instance.currentUser?.delete();
    } catch (_) {}
  }
}
