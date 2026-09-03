import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:moldo/core/constants.dart';

/// GA4 이벤트 래퍼. 모든 이벤트는 DebugView에서 실시간 확인 가능.
/// Firebase가 초기화되지 않았거나 Analytics 채널이 준비되지 않으면 조용히 무시합니다.
class AnalyticsService {
  FirebaseAnalytics? _analytics;

  AnalyticsService({FirebaseAnalytics? analytics}) : _analytics = analytics;

  Future<void> _safeLog(
    Future<void> Function(FirebaseAnalytics analytics) log,
  ) async {
    if (!isFirebaseInitialized) {
      debugPrint('[Analytics] Skipped: Firebase not initialized');
      return;
    }
    try {
      final analytics = _analytics ??= FirebaseAnalytics.instance;
      await log(analytics);
    } catch (e) {
      debugPrint('[Analytics] Log skipped (channel not ready): $e');
    }
  }

  Future<void> logTimerStart({required int focusMinutes}) async {
    await _safeLog((analytics) => analytics.logEvent(
          name: 'timer_start',
          parameters: {'focus_minutes': focusMinutes},
        ));
  }

  Future<void> logTimerComplete({
    required int focusMinutes,
    required int earnedExp,
    required int earnedGems,
    required int earnedFocusPoints,
  }) async {
    await _safeLog((analytics) => analytics.logEvent(
          name: 'timer_complete',
          parameters: {
            'focus_minutes': focusMinutes,
            'earned_exp': earnedExp,
            'earned_gems': earnedGems,
            'earned_focus_points': earnedFocusPoints,
          },
        ));
  }

  Future<void> logTimerCancel({required int elapsedMinutes}) async {
    await _safeLog((analytics) => analytics.logEvent(
          name: 'timer_cancel',
          parameters: {'elapsed_minutes': elapsedMinutes},
        ));
  }

  Future<void> logRestBreakTaken({required int breakMinutes}) async {
    await _safeLog((analytics) => analytics.logEvent(
          name: 'rest_break_taken',
          parameters: {'break_minutes': breakMinutes},
        ));
  }

  Future<void> logLevelUp({required int newLevel}) async {
    await _safeLog((analytics) => analytics.logEvent(
          name: 'level_up',
          parameters: {'new_level': newLevel},
        ));
  }
}
