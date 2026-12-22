import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LiveActivityManager {
  static final LiveActivityManager _instance = LiveActivityManager._internal();
  factory LiveActivityManager() => _instance;
  LiveActivityManager._internal();

  // iOS Live Activities 연동을 위한 Method Channel
  static const MethodChannel _channel =
      MethodChannel('com.random_break_timer/live_activity');

  bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Live Activity 활성화 및 타이머 카운트다운 시작
  ///
  /// [breakAfter]를 넘기면 집중이 끝난 뒤 앱을 열지 않아도 이어서 휴식을 센다.
  Future<void> startLiveActivity({
    required String title,
    required int remainingSeconds,
    required bool isStudying,
    Duration? breakAfter,
  }) async {
    if (!_isSupportedPlatform) return;
    final endTime = DateTime.now().add(Duration(seconds: remainingSeconds));
    try {
      await _channel.invokeMethod('startLiveActivity', {
        'title': title,
        'remainingSeconds': remainingSeconds,
        'isStudying': isStudying,
        'endTimeStamp': endTime.millisecondsSinceEpoch,
        if (breakAfter != null)
          'breakEndTimeStamp': endTime.add(breakAfter).millisecondsSinceEpoch,
      });
    } on MissingPluginException {
      // Live Activity는 iOS 네이티브 구현이 있는 빌드에서만 동작한다.
    } on PlatformException catch (e) {
      debugPrint("Failed to start Live Activity: ${e.message}");
    }
  }

  /// Live Activity 상태 실시간 갱신 (시간 단축이나 일시정지 시 호출)
  Future<void> updateLiveActivity({
    required String title,
    required int remainingSeconds,
    required bool isStudying,
  }) async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod('updateLiveActivity', {
        'title': title,
        'remainingSeconds': remainingSeconds,
        'isStudying': isStudying,
        'endTimeStamp': DateTime.now()
            .add(Duration(seconds: remainingSeconds))
            .millisecondsSinceEpoch,
      });
    } on MissingPluginException {
      // Live Activity는 iOS 네이티브 구현이 있는 빌드에서만 동작한다.
    } on PlatformException catch (e) {
      debugPrint("Failed to update Live Activity: ${e.message}");
    }
  }

  /// Live Activity 즉시 종료 및 화면에서 제거
  Future<void> stopLiveActivity() async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod('stopLiveActivity');
    } on MissingPluginException {
      // Android/테스트 빌드에는 구현이 없으므로 조용히 무시한다.
    } on PlatformException catch (e) {
      debugPrint("Failed to stop Live Activity: ${e.message}");
    }
  }
}
