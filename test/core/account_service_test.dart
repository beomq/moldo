import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/account_service.dart';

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
    expect(steps, ['remote', 'session', 'local', 'widget']);
  });
}
