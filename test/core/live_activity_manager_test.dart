import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/live_activity_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.random_break_timer/live_activity');

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('start와 update는 하나의 native upsert 계약을 사용한다', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });

    await LiveActivityManager().startLiveActivity(
      title: 'focus',
      remainingSeconds: 60,
      isStudying: true,
    );
    await LiveActivityManager().updateLiveActivity(
      title: 'break',
      remainingSeconds: 30,
      isStudying: false,
    );

    expect(calls.map((call) => call.method),
        ['upsertLiveActivity', 'upsertLiveActivity']);
  });

  test('update와 end는 완료 순서대로 직렬화된다', () async {
    final releaseUpsert = Completer<void>();
    final upsertStarted = Completer<void>();
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'upsertLiveActivity') {
        upsertStarted.complete();
        await releaseUpsert.future;
      }
      return null;
    });

    final upsert = LiveActivityManager().startLiveActivity(
      title: 'focus',
      remainingSeconds: 60,
      isStudying: true,
    );
    await upsertStarted.future;
    final stop = LiveActivityManager().stopLiveActivity();
    expect(calls, ['upsertLiveActivity']);
    releaseUpsert.complete();
    await Future.wait([upsert, stop]);

    expect(calls, ['upsertLiveActivity', 'stopLiveActivity']);
  });

  test('ActivityKit 권한은 알림 권한과 별도 typed 상태로 읽는다', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => 'disabled');

    expect(
      await LiveActivityManager().authorizationStatus(),
      LiveActivityAuthorization.disabled,
    );
  });
}
