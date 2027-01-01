import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/meet_start_reminder.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 권한이나 설정이 바뀌면 서버에 등록한 것과 기기에 예약한 것을 함께 맞춘다.
Future<void> refreshGroupNotices() =>
    Future.wait([PushService.instance.sync(), MeetStartReminder.replan()]);

/// FCM을 감싼 얇은 경계. 테스트에서는 가짜 구현으로 바꾼다.
abstract interface class PushMessaging {
  Future<String?> token();
  Future<void> deleteToken();
  Stream<String> get tokenChanges;

  /// 앱을 보고 있을 때 온 알림
  Stream<RemoteMessage> get received;

  /// 누른 알림. 꺼진 앱을 연 알림이 가장 먼저 온다.
  Stream<RemoteMessage> get opened;
}

// 토큰 API는 설치 ID(FID) 등록으로 바뀌는 중이지만, Android에서 설치 ID로 보내면
// UNREGISTERED만 돌아오는 문제가 있어 아직 토큰을 쓴다.
// https://github.com/firebase/firebase-android-sdk/issues/8874
class FirebasePushMessaging implements PushMessaging {
  final _messaging = FirebaseMessaging.instance;

  @override
  Future<String?> token() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // 애플이 기기 주소를 줄 때까지 FCM 토큰을 만들 수 없고, 온 것을 알려 주는
      // 이벤트도 없다. 끝내 오지 않으면 다음에 앱을 열 때 다시 한다.
      for (var i = 0; await _messaging.getAPNSToken() == null; i++) {
        if (i == 10) return null;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    return _messaging.getToken();
  }

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Stream<String> get tokenChanges => _messaging.onTokenRefresh;

  @override
  Stream<RemoteMessage> get received => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get opened async* {
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      sound: true,
    );
    final initial = await _messaging.getInitialMessage();
    if (initial != null) yield initial;
    yield* FirebaseMessaging.onMessageOpenedApp;
  }
}

/// 서버가 보내는 모임 알림을 이 기기에서 받게 한다.
///
/// 토큰은 로그인했고, 휴대폰이 알림을 허용했고, 받을 종류가 있을 때만 둔다.
/// 그렇지 않으면 토큰을 버려 서버가 보내도 오지 않게 한다.
class PushService {
  PushService({
    String? Function()? uid,
    Future<void> Function(String function, Map<String, dynamic> params)? rpc,
  })  : _uid = uid ?? (() => currentAuthUser?.id),
        _rpc = rpc ??
            ((function, params) =>
                Supabase.instance.client.rpc<void>(function, params: params));

  static final PushService instance = PushService();

  static const _deviceBox = 'moldo_app_settings';
  static const _tokenIssuedKey = 'push_token_issued';

  final String? Function() _uid;
  final Future<void> Function(String function, Map<String, dynamic> params)
      _rpc;

  PushMessaging? _messaging;
  String _locale = 'ko';
  String? _registered;
  Future<void> _tail = Future.value();

  /// Firebase가 켜진 뒤 한 번 부른다.
  Future<void> start(PushMessaging messaging) {
    _messaging = messaging;
    messaging.tokenChanges.listen((_) => unawaited(sync()));
    messaging.received.listen((message) => unawaited(_showWhileOpen(message)));
    messaging.opened.listen((message) {
      final notice = GroupNotice.fromData(message.data);
      if (notice != null) tappedGroupNotice.value = notice;
    });
    return sync();
  }

  /// 알림 문구의 언어. 서버가 이 언어로 적어 보낸다.
  Future<void> setLocale(String languageCode) {
    _locale = languageCode;
    return sync();
  }

  /// 계정, 권한, 설정, 언어가 바뀔 때마다 부른다. 겹쳐 불러도 차례로 처리해
  /// 마지막 상태가 남고, 실패하면 다음에 앱을 열 때 다시 맞춘다.
  Future<void> sync() => _tail = _tail.then((_) async {
        try {
          await _sync();
        } on Object catch (error) {
          debugPrint('[Push] 등록을 맞추지 못함: $error');
        }
      });

  Future<void> _sync() async {
    final messaging = _messaging;
    if (messaging == null) return;
    final device = await Hive.openBox<String>(_deviceBox);
    final uid = _uid();
    final kinds = uid == null
        ? const <String>[]
        : [
            for (final kind in enabledGroupNotices(
                await Hive.openBox<dynamic>('settings_$uid')))
              if (kind.isPush) kind.id,
          ];
    if (kinds.isEmpty ||
        !await NotificationManager().areNotificationsEnabled()) {
      if (!device.containsKey(_tokenIssuedKey)) return;
      _registered = null;
      // 오프라인이면 표시가 남아, 로그아웃한 채 다시 열어도 마저 버린다.
      await messaging.deleteToken();
      await device.delete(_tokenIssuedKey);
      return;
    }
    await device.put(_tokenIssuedKey, 'true');
    final token = await messaging.token();
    // 기다리는 동안 계정이 바뀌었으면 뒤에 줄 선 차례가 맞춘다.
    if (token == null || _uid() != uid) return;
    final params = {'p_token': token, 'p_locale': _locale, 'p_kinds': kinds};
    final registration = '$uid $params';
    if (registration == _registered) return;
    await _rpc('register_push_device', params);
    _registered = registration;
  }

  /// iOS는 시스템이 배너를 띄우지만, Android는 앱이 직접 띄워야 한다.
  Future<void> _showWhileOpen(RemoteMessage message) async {
    final notice = GroupNotice.fromData(message.data);
    final content = message.notification;
    if (defaultTargetPlatform != TargetPlatform.android ||
        notice == null ||
        content == null) {
      return;
    }
    await NotificationManager().showGroupNotice(
      notice,
      title: content.title ?? '',
      body: content.body ?? '',
    );
  }
}
