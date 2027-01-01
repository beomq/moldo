import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/mock_auth_session.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/core/push_service.dart';
import 'package:moldo/core/user_session.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 로그아웃과 회원 탈퇴.
abstract final class AccountService {
  static Future<void> signOut({Future<void> Function()? endSession}) async {
    await (endSession ?? _endSession)();
    // 토큰을 버리는 데는 인터넷이 필요하므로 기다리지 않는다. 못 버리면 다음에 버린다.
    unawaited(PushService.instance.sync());
    await cancelRemindersOnSignOut();
  }

  static Future<void> _endSession() async {
    if (isMockMode) {
      MockAuthSession.signOut();
      return;
    }
    final auth = Supabase.instance.client.auth;
    try {
      await auth.signOut(scope: SignOutScope.local);
    } on Object {
      // 오프라인이어도 기기의 세션이 지워졌다면 로그아웃된 것으로 본다.
      if (auth.currentSession != null) rethrow;
    }
  }

  /// 서버 계정과 데이터를 먼저 지우고, 성공했을 때만 기기 데이터를 지운다.
  /// 실패하면 예외를 던지므로 호출한 화면이 사용자에게 알려야 한다.
  static Future<void> deleteAccount({
    Future<void> Function()? deleteRemote,
    Future<void> Function()? endSession,
    Future<void> Function(String uid)? eraseLocal,
    Future<void> Function()? clearWidget,
  }) async {
    final uid = currentUserUid;
    await (deleteRemote ?? _deleteRemote)();
    late final Future<void> reminders;
    try {
      await (endSession ?? _endSession)();
    } finally {
      // 서버 삭제가 끝났으므로 기기 세션 정리에 실패해도 알림은 취소한다.
      reminders = cancelRemindersOnSignOut();
      unawaited(PushService.instance.sync());
    }
    // 앞선 알림 작업이 멈춰 있어도 지운 계정의 기록은 기기에 남기지 않는다.
    await (eraseLocal ?? UserSession.erase)(uid);
    try {
      await (clearWidget ?? IosHomeWidgetService.clearPrivateData)();
    } on Object catch (error) {
      debugPrint('[HomeWidget] 탈퇴 데이터 삭제 실패: $error');
    }
    await reminders;
    // 줄 서 있던 알림 작업이 그사이 지운 설정을 다시 썼을 수 있다.
    await (eraseLocal ?? UserSession.erase)(uid);
  }

  /// 서버 함수가 네이버, 애플과의 연결을 끊은 다음 계정을 지운다.
  static Future<void> _deleteRemote() async {
    if (isMockMode) return;
    await Supabase.instance.client.functions
        .invoke('delete-account')
        .timeout(const Duration(seconds: 25));
  }
}
