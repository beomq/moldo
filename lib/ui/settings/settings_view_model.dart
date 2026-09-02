import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/core/biometric_authenticator.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/theme/theme_mode_service.dart';

class SettingsViewModel {
  static const _biometricSettingsBox = 'moldo_bio_settings';
  static const _isBiometricEnabledKey = 'is_bio_enabled';
  static const _biometricEnrollmentPromptSeenKey =
      'biometric_enrollment_prompt_seen';

  SettingsViewModel({BiometricAuthenticator? biometricAuthenticator})
      : _biometricAuthenticator =
            biometricAuthenticator ?? LocalBiometricAuthenticator();

  final BiometricAuthenticator _biometricAuthenticator;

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
      return granted;
    }
    await box.put('realtime_notification_enabled', false);
    return false;
  }

  // 현재 로그아웃 처리
  Future<void> logout() async {
    if (isMockMode) {
      MockAuthSession.signOut();
      return;
    }

    await FirebaseAuth.instance.signOut();
  }

  // 테마 모드 조회 및 변경
  ThemeMode get currentThemeMode => ThemeModeService.current;

  Future<void> setThemeMode(ThemeMode mode) async {
    await ThemeModeService.set(mode);
  }

  // 회원 탈퇴 처리
  Future<void> unregister() async {
    try {
      await FirebaseAuth.instance.currentUser?.delete();
    } catch (_) {}
  }

  // 현재 생체인증(Face ID) 활성화 여부
  bool isBiometricEnabled() {
    final box = Hive.box(_biometricSettingsBox);
    return box.get(_isBiometricEnabledKey, defaultValue: false) as bool;
  }

  Future<bool> isBiometricSupported() {
    return _biometricAuthenticator.isSupported();
  }

  Future<bool> shouldPromptBiometricEnrollment() async {
    try {
      final box = Hive.box(_biometricSettingsBox);
      final hasSeenPrompt =
          box.get(_biometricEnrollmentPromptSeenKey, defaultValue: false)
              as bool;
      return !isBiometricEnabled() && !hasSeenPrompt;
    } catch (_) {
      return false;
    }
  }

  Future<void> dismissBiometricEnrollmentPrompt() async {
    final box = Hive.box(_biometricSettingsBox);
    await box.put(_biometricEnrollmentPromptSeenKey, true);
  }

  // 생체 인증 토글 처리. 활성화 전 실제 Face ID/생체 인증을 완료한다.
  Future<bool> setBiometricsEnabled(bool enabled) async {
    final box = Hive.box(_biometricSettingsBox);
    if (!enabled) {
      await box.put(_isBiometricEnabledKey, false);
      return true;
    }

    if (!await _biometricAuthenticator.isSupported()) {
      return false;
    }
    if (!await _biometricAuthenticator.authenticate()) {
      return false;
    }

    await box.put(_isBiometricEnabledKey, true);
    return true;
  }
}
