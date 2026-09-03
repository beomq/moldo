import 'package:moldo/data/model/session_config.dart';

enum WatchTimerAction { start, pause, resume, end }

class WatchTimerCommand {
  const WatchTimerCommand({
    required this.commandId,
    required this.action,
    this.sessionId,
    this.config,
  });

  static const version = 1;

  final String commandId;
  final WatchTimerAction action;
  final String? sessionId;
  final SessionConfig? config;

  factory WatchTimerCommand.fromMap(Map<dynamic, dynamic> map) {
    if (map['version'] != version) {
      throw const FormatException('지원하지 않는 워치 명령 버전입니다.');
    }
    final commandId = map['commandId'];
    final action = map['action'];
    if (commandId is! String || commandId.isEmpty || action is! String) {
      throw const FormatException('워치 명령 형식이 올바르지 않습니다.');
    }
    try {
      final rawConfig = map['config'];
      final config = rawConfig is Map
          ? SessionConfig.fromMap(Map<String, dynamic>.from(rawConfig))
          : null;
      if (config != null &&
          (config.focusSeconds < 15 * 60 ||
              config.focusSeconds > 4 * 60 * 60 ||
              config.breakMin < 1 ||
              config.breakMax > 30 ||
              config.breakMin > config.breakMax)) {
        throw const FormatException('워치 세션 설정 범위를 벗어났습니다.');
      }
      return WatchTimerCommand(
        commandId: commandId,
        action: WatchTimerAction.values.byName(action),
        sessionId: map['sessionId'] as String?,
        config: config,
      );
    } on Object catch (error) {
      throw FormatException('워치 명령을 해석할 수 없습니다.', error);
    }
  }
}

class WatchTimerCommandGate {
  final Set<String> _handledCommandIds = {};

  bool accept(
    WatchTimerCommand command, {
    required String? activeSessionId,
    bool isCompletingSession = false,
    bool isStartingSession = false,
  }) {
    if (isCompletingSession || isStartingSession) return false;
    if (_handledCommandIds.contains(command.commandId)) return false;
    final targetsCurrentSession = command.action == WatchTimerAction.start
        ? activeSessionId == null
        : activeSessionId != null && command.sessionId == activeSessionId;
    if (!targetsCurrentSession) return false;
    _handledCommandIds.add(command.commandId);
    return true;
  }

  void forget(String commandId) {
    _handledCommandIds.remove(commandId);
  }
}

class WatchTimerActionDispatcher {
  const WatchTimerActionDispatcher({
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onEnd,
  });

  final Future<void> Function(SessionConfig? config) onStart;
  final Future<void> Function() onPause;
  final Future<void> Function() onResume;
  final Future<void> Function() onEnd;

  Future<void> dispatch(WatchTimerCommand command) {
    return switch (command.action) {
      WatchTimerAction.start => onStart(command.config),
      WatchTimerAction.pause => onPause(),
      WatchTimerAction.resume => onResume(),
      WatchTimerAction.end => onEnd(),
    };
  }
}

Map<String, dynamic> buildWatchTimerState({
  required String? sessionId,
  required String phase,
  required int remainingSeconds,
  required String goalTitle,
  required SessionConfig config,
}) {
  return {
    'version': 1,
    'sessionId': sessionId,
    'phase': phase,
    'remainingSeconds': remainingSeconds < 0 ? 0 : remainingSeconds,
    'goalTitle': goalTitle,
    'config': config.toMap(),
  };
}
