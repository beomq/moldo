import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum LiveActivityAuthorization { enabled, disabled, unsupported }

class LiveActivityManager {
  static final LiveActivityManager _instance = LiveActivityManager._internal();
  factory LiveActivityManager() => _instance;
  LiveActivityManager._internal();

  static const MethodChannel _channel =
      MethodChannel('com.random_break_timer/live_activity');
  Future<void> _tail = Future.value();

  bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> startLiveActivity({
    required String title,
    required int remainingSeconds,
    required bool isStudying,
  }) =>
      _upsert(
        title: title,
        remainingSeconds: remainingSeconds,
        isStudying: isStudying,
      );

  Future<void> updateLiveActivity({
    required String title,
    required int remainingSeconds,
    required bool isStudying,
  }) =>
      _upsert(
        title: title,
        remainingSeconds: remainingSeconds,
        isStudying: isStudying,
      );

  Future<void> _upsert({
    required String title,
    required int remainingSeconds,
    required bool isStudying,
  }) {
    if (!_isSupportedPlatform) return Future.value();
    return _enqueue(() async {
      await _invoke('upsertLiveActivity', {
        'title': title,
        'remainingSeconds': remainingSeconds,
        'isStudying': isStudying,
        'endTimeStamp': DateTime.now()
            .add(Duration(seconds: remainingSeconds))
            .millisecondsSinceEpoch,
      });
    });
  }

  Future<void> stopLiveActivity() {
    if (!_isSupportedPlatform) return Future.value();
    return _enqueue(() => _invoke('stopLiveActivity'));
  }

  Future<LiveActivityAuthorization> authorizationStatus() async {
    if (!_isSupportedPlatform) return LiveActivityAuthorization.unsupported;
    try {
      final raw =
          await _channel.invokeMethod<String>('liveActivityAuthorization');
      return LiveActivityAuthorization.values.firstWhere(
        (value) => value.name == raw,
        orElse: () => LiveActivityAuthorization.unsupported,
      );
    } on MissingPluginException {
      return LiveActivityAuthorization.unsupported;
    } on PlatformException catch (error) {
      debugPrint(
          'Failed to read Live Activity authorization: ${error.message}');
      return LiveActivityAuthorization.unsupported;
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>((_) {}, onError: (_, __) {});
    return next;
  }

  Future<void> _invoke(String method, [Map<String, Object>? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Available only in native iOS builds.
    } on PlatformException catch (error) {
      debugPrint('Failed to sync Live Activity: ${error.message}');
    }
  }
}
