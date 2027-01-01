import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/account_service.dart';
import 'package:moldo/core/push_service.dart';

import '../support/fake_push_messaging.dart';

void main() {
  test('서버 탈퇴가 실패하면 기기 데이터와 세션을 그대로 둔다', () async {
    final steps = <String>[];
    await expectLater(
      AccountService.deleteAccount(
        deleteRemote: () async => throw StateError('offline'),
        endSession: () async => steps.add('session'),
        eraseLocal: (_) async => steps.add('local'),
        clearWidget: () async => steps.add('widget'),
      ),
      throwsStateError,
    );
    expect(steps, isEmpty);
  });

  test('서버 삭제 후 세션, 기기 데이터, 위젯 순서로 정리한다', () async {
    final steps = <String>[];
    await AccountService.deleteAccount(
      deleteRemote: () async => steps.add('remote'),
      endSession: () async => steps.add('session'),
      eraseLocal: (uid) async => steps.add('local'),
      clearWidget: () async => steps.add('widget'),
    );
    // 늦게 끝난 알림 작업이 다시 쓴 설정까지 마지막에 지운다.
    expect(steps, ['remote', 'session', 'local', 'widget', 'local']);
  });

  for (final (name, leave) in <(String, Future<void> Function())>[
    ('로그아웃', () => AccountService.signOut(endSession: () async {})),
    (
      '탈퇴',
      () => AccountService.deleteAccount(
            deleteRemote: () async {},
            endSession: () async {},
            eraseLocal: (_) async {},
            clearWidget: () async {},
          ),
    ),
  ]) {
    test('$name하면 이 기기의 푸시 토큰을 버린다', () async {
      final device =
          await Hive.openBox<String>('moldo_app_settings', bytes: Uint8List(0));
      addTearDown(Hive.close);
      final messaging = FakePushMessaging();
      await PushService.instance.start(messaging);
      await device.put('push_token_issued', 'true');

      await leave();
      await pumpEventQueue();
      expect(messaging.deleted, 1);
      expect(device.containsKey('push_token_issued'), isFalse);
    });
  }
}
