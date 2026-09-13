import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/timer/session_history.dart';

void main() {
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('session_history_');
    Hive.init(tempDirectory.path);
  });

  tearDown(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  test('실제 집중이 있으면 1분 미만도 기록한다', () {
    expect(isRecordableSession(Duration.zero), isFalse);
    expect(isRecordableSession(const Duration(seconds: 1)), isTrue);
    expect(isRecordableSession(const Duration(seconds: 59)), isTrue);
  });

  test('정산 세션이 개인 목표와 모임 라벨을 보존한다', () {
    final summary = SettledSessionSummary.fromMap('settlement-1', {
      'version': 1,
      'rewardDay': '2026-09-03',
      'focusedSeconds': 1800,
      'goals': [
        {'label': '영어 공부', 'groupId': null},
        {'label': '아침 몰두', 'groupId': 'g1'},
      ],
    });

    expect(summary.goalLabels, ['영어 공부']);
    expect(summary.groupLabels, ['아침 몰두']);
    expect(summary.focused, const Duration(minutes: 30));
  });

  test('최신 정산 세션이 먼저 표시된다', () {
    final summaries = sortSettledSessionSummaries([
      const SettledSessionSummary(
        settlementId: 'old',
        rewardDay: '2026-09-01',
        focusedSeconds: 1200,
        goalLabels: ['기본 목표'],
        groupLabels: [],
      ),
      const SettledSessionSummary(
        settlementId: 'new',
        rewardDay: '2026-09-03',
        focusedSeconds: 1800,
        goalLabels: ['영어 공부'],
        groupLabels: ['아침 몰두'],
      ),
    ]);

    expect(summaries.map((summary) => summary.settlementId), ['new', 'old']);
  });

  test('같은 정산 ID의 복구 재실행은 최초 요약을 덮어쓰지 않는다', () async {
    final box = await Hive.openBox('settings');
    const original = SettledSessionSummary(
      settlementId: 'settlement-1',
      rewardDay: '2026-09-03',
      focusedSeconds: 60,
      goalLabels: ['기본 목표'],
      groupLabels: [],
    );
    const replay = SettledSessionSummary(
      settlementId: 'settlement-1',
      rewardDay: '2026-09-03',
      focusedSeconds: 1800,
      goalLabels: ['기본 목표'],
      groupLabels: [],
    );

    await sessionHistoryStore.saveIfAbsent(box, original);
    final restored = await sessionHistoryStore.saveIfAbsent(box, replay);

    expect(restored.focusedSeconds, 60);
    final raw = box.get(
      '${SettledSessionSummary.keyPrefix}settlement-1',
    );
    expect(
      SettledSessionSummary.fromMap('settlement-1', raw as Map).focusedSeconds,
      60,
    );
  });

  test('정산 요약은 최근 500개만 보존한다', () async {
    final box = await Hive.openBox('settings');
    for (var index = 0; index <= SessionHistoryStore.maxEntries; index++) {
      await sessionHistoryStore.saveIfAbsent(
        box,
        SettledSessionSummary(
          settlementId: index.toString().padLeft(4, '0'),
          rewardDay: '2026-09-03',
          focusedSeconds: 60,
          goalLabels: const ['기본 목표'],
          groupLabels: const [],
        ),
      );
    }

    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith(SettledSessionSummary.keyPrefix));
    expect(keys.length, SessionHistoryStore.maxEntries);
    expect(
      box.containsKey('${SettledSessionSummary.keyPrefix}0000'),
      isFalse,
    );
  });
}
