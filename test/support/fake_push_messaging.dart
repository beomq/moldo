import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:moldo/core/push_service.dart';

/// FCM 대신 토큰과 알림을 내주고, 부른 횟수를 센다.
class FakePushMessaging implements PushMessaging {
  final changes = StreamController<String>.broadcast();
  final messages = StreamController<RemoteMessage>.broadcast();
  final taps = StreamController<RemoteMessage>.broadcast();
  final asked = Completer<void>();
  String value = 'token-1';
  Completer<void>? hold;
  bool isOffline = false;
  int issued = 0;
  int deleted = 0;

  @override
  Future<String?> token() async {
    issued++;
    if (!asked.isCompleted) asked.complete();
    await hold?.future;
    return value;
  }

  @override
  Future<void> deleteToken() async {
    if (isOffline) throw StateError('offline');
    deleted++;
  }

  @override
  Stream<String> get tokenChanges => changes.stream;

  @override
  Stream<RemoteMessage> get received => messages.stream;

  @override
  Stream<RemoteMessage> get opened => taps.stream;
}
