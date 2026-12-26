import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/morning_reminder.dart';

void main() {
  test('목표를 저장하지 못해도 타이머 쪽으로 실패를 넘기지 않는다', () async {
    await expectLater(
      prepareMorningReminder(
        _FullDiskBox(),
        goalTitle: '기본 목표',
        focusSeconds: 1500,
      ),
      completes,
    );
  });
}

class _FullDiskBox implements Box<dynamic> {
  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) =>
      Future.error(StateError('저장 공간 없음'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
