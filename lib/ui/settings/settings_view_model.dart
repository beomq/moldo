import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/core/theme/theme_mode_service.dart';

class SettingsViewModel {
  String _uid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    } catch (_) {
      return 'local_test_user';
    }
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
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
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
    final box = Hive.box('moldo_bio_settings');
    return box.get('is_bio_enabled', defaultValue: false) as bool;
  }

  // 생체 인증 토글 처리
  Future<void> toggleBiometrics(bool enabled) async {
    final box = Hive.box('moldo_bio_settings');
    if (enabled) {
      final info = _getCurrentProviderInfo();
      if (info != null) {
        await box.put('is_bio_enabled', true);
        await box.put('last_provider', info['provider']);
        await box.put('last_uid', info['uid']);
        await box.put('last_email', info['email']);
      } else {
        await box.put('is_bio_enabled', true);
      }
    } else {
      await box.put('is_bio_enabled', false);
    }
  }

  // 현재 사용자의 소셜 로그인 연동 정보 분석
  Map<String, String>? _getCurrentProviderInfo() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;

    String provider = '';
    String socialUid = user.uid;
    String email = user.email ?? '';

    // Firebase ProviderId 검사 (Google, Apple 등)
    for (final info in user.providerData) {
      if (info.providerId == 'google.com') {
        provider = 'Google';
        break;
      } else if (info.providerId == 'apple.com') {
        provider = 'Apple';
        break;
      }
    }

    // Provider 정보가 비어 있는 경우 카카오/네이버 가상 계정 매핑 역검출
    if (provider.isEmpty) {
      if (email.endsWith('@moldo.login')) {
        final localPart = email.split('@')[0];
        if (localPart.startsWith('kakao_')) {
          provider = 'Kakao';
          socialUid = localPart.replaceFirst('kakao_', '');
        } else if (localPart.startsWith('naver_')) {
          provider = 'Naver';
          socialUid = localPart.replaceFirst('naver_', '');
        }
      }
    }

    if (provider.isEmpty) {
      provider = 'Google'; // 기본 대체값
    }

    return {
      'provider': provider,
      'uid': socialUid,
      'email': email,
    };
  }
}
