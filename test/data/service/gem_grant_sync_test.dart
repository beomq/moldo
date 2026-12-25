import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/data/service/gem_grant_sync.dart';
import 'package:moldo/data/service/profile_restore.dart';

void main() {
  late Directory directory;
  late Box<dynamic> box;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('gem_grant_');
    Hive.init(directory.path);
    box = await Hive.openBox<dynamic>('settings');
    await box.put('moldo_gems', 10);
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  const reward = GemGrant(id: 1, amount: 5);

  test('확인 전에 실패해도 다음 동기화에서 두 번 지급하지 않는다', () async {
    await expectLater(
      applyGemGrants(
        box: box,
        grants: const [reward],
        ack: (_) async => throw StateError('offline'),
      ),
      throwsStateError,
    );
    expect(box.get('moldo_gems'), 15);

    final acked = <int>[];
    final result = await applyGemGrants(
      box: box,
      grants: const [reward],
      ack: (ids) async => acked.addAll(ids),
    );

    expect(result, isNull);
    expect(box.get('moldo_gems'), 15);
    expect(acked, [1]);
  });

  test('서버 프로필을 읽기 전에는 반영하지도 확인하지도 않는다', () async {
    await rememberServerProfileState(box);
    final acked = <int>[];

    final result = await applyGemGrants(
      box: box,
      grants: const [reward],
      ack: (ids) async => acked.addAll(ids),
    );

    expect(result, isNull);
    expect(box.get('moldo_gems'), 10);
    expect(acked, isEmpty);
  });

  test('벌금은 잔액을 0 아래로 내리지 않는다', () async {
    final result = await applyGemGrants(
      box: box,
      grants: const [GemGrant(id: 2, amount: -30), GemGrant(id: 3, amount: 5)],
      ack: (_) async {},
    );
    expect(result, 5);
    expect(box.get('moldo_gems'), 5);
  });
}
