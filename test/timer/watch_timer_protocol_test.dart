import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/session_config.dart';
import 'package:moldo/timer/watch_timer_protocol.dart';

void main() {
  test('워치 시작 명령이 세션 설정을 보존한다', () {
    final command = WatchTimerCommand.fromMap({
      'version': 1,
      'commandId': 'command-1',
      'action': 'start',
      'config': {
        'focusSeconds': 2700,
        'breakMin': 7,
        'breakMax': 11,
        'preset': 'custom',
        'autoStartBreak': false,
      },
    });

    expect(command.action, WatchTimerAction.start);
    expect(command.config?.focusSeconds, 2700);
    expect(command.config?.breakMin, 7);
    expect(command.config?.breakMax, 11);
  });

  test('중복 명령과 다른 세션 제어 명령을 거부한다', () {
    final gate = WatchTimerCommandGate();
    const command = WatchTimerCommand(
      commandId: 'command-1',
      action: WatchTimerAction.pause,
      sessionId: 'session-a',
    );

    expect(gate.accept(command, activeSessionId: 'session-a'), isTrue);
    expect(gate.accept(command, activeSessionId: 'session-a'), isFalse);
    expect(
      gate.accept(
        const WatchTimerCommand(
          commandId: 'command-2',
          action: WatchTimerAction.resume,
          sessionId: 'session-b',
        ),
        activeSessionId: 'session-a',
      ),
      isFalse,
    );
    expect(
      gate.accept(
        const WatchTimerCommand(
          commandId: 'command-4',
          action: WatchTimerAction.start,
        ),
        activeSessionId: null,
        isStartingSession: true,
      ),
      isFalse,
    );
    expect(
      gate.accept(
        const WatchTimerCommand(
          commandId: 'command-3',
          action: WatchTimerAction.resume,
          sessionId: 'session-a',
        ),
        activeSessionId: 'session-a',
        isCompletingSession: true,
      ),
      isFalse,
    );
  });

  test('처리 실패한 워치 명령은 같은 ID로 재시도할 수 있다', () {
    final gate = WatchTimerCommandGate();
    const command = WatchTimerCommand(
      commandId: 'retry',
      action: WatchTimerAction.pause,
      sessionId: 'session-a',
    );

    expect(gate.accept(command, activeSessionId: 'session-a'), isTrue);
    gate.forget(command.commandId);
    expect(gate.accept(command, activeSessionId: 'session-a'), isTrue);
  });

  test('범위를 벗어난 워치 시작 설정은 거부한다', () {
    expect(
      () => WatchTimerCommand.fromMap({
        'version': 1,
        'commandId': 'invalid',
        'action': 'start',
        'config': {
          'focusSeconds': 300,
          'breakMin': 10,
          'breakMax': 5,
        },
      }),
      throwsFormatException,
    );
    expect(
      () => WatchTimerCommand.fromMap({
        'version': 1,
        'commandId': 'too-long',
        'action': 'start',
        'config': {
          'focusSeconds': 24 * 60 * 60,
          'breakMin': 5,
          'breakMax': 10,
        },
      }),
      throwsFormatException,
    );
  });

  test('워치 상태 페이로드에 현재 단계와 설정을 함께 보낸다', () {
    final payload = buildWatchTimerState(
      sessionId: 'session-a',
      phase: 'pausedFocus',
      remainingSeconds: 1200,
      goalTitle: '영어 공부',
      config: SessionConfig.defaultConfig().copyWith(
        focusSeconds: 1800,
        breakMin: 4,
        breakMax: 8,
      ),
    );

    expect(payload['version'], 1);
    expect(payload['sessionId'], 'session-a');
    expect(payload['phase'], 'pausedFocus');
    expect(payload['remainingSeconds'], 1200);
    expect((payload['config'] as Map)['focusSeconds'], 1800);
    expect((payload['config'] as Map)['breakMin'], 4);
    expect((payload['config'] as Map)['breakMax'], 8);
  });

  test('워치 액션 네 가지를 대응하는 타이머 명령으로 전달한다', () async {
    final calls = <String>[];
    final dispatcher = WatchTimerActionDispatcher(
      onStart: (config) async => calls.add('start:${config?.focusSeconds}'),
      onPause: () async => calls.add('pause'),
      onResume: () async => calls.add('resume'),
      onEnd: () async => calls.add('end'),
    );
    final config = SessionConfig.defaultConfig();

    await dispatcher.dispatch(
      WatchTimerCommand(
        commandId: '1',
        action: WatchTimerAction.start,
        config: config,
      ),
    );
    await dispatcher.dispatch(
      const WatchTimerCommand(
        commandId: '2',
        action: WatchTimerAction.pause,
      ),
    );
    await dispatcher.dispatch(
      const WatchTimerCommand(
        commandId: '3',
        action: WatchTimerAction.resume,
      ),
    );
    await dispatcher.dispatch(
      const WatchTimerCommand(
        commandId: '4',
        action: WatchTimerAction.end,
      ),
    );

    expect(calls, ['start:3000', 'pause', 'resume', 'end']);
  });
}
