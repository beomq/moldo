import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/timer/daily_quest_store.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> settings;
  late Box<StudyData> studies;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('daily_quest_test_');
    Hive.init(tempDirectory.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(StudyDataAdapter());
    }
    settings = await Hive.openBox<dynamic>('settings');
    studies = await Hive.openBox<StudyData>('studies');
  });

  tearDown(() async {
    await settings.close();
    await studies.close();
    await tempDirectory.delete(recursive: true);
  });

  test('집중 미션은 정산 카운터가 아니라 당일 StudyData 합계에서 파생된다', () async {
    await settings.put('daily_quest_completed_date', '2026-09-13');
    await settings.put('quest_progress_1', 3);
    await studies.add(StudyData(
      date: '2026-09-13',
      totalStudyTime: '00:12:30.000',
      targetedStudyTime: '00:30:00.000',
      totalBreakTime: '00:00:00.000',
      studyAndBreakTime: const [],
    ));
    await studies.add(StudyData(
      date: '2026-09-13',
      totalStudyTime: '00:18:45.000',
      targetedStudyTime: '00:30:00.000',
      totalBreakTime: '00:00:00.000',
      studyAndBreakTime: const [],
    ));

    final state = await DailyQuestStore().refresh(
      settingsBox: settings,
      studyBox: studies,
      now: DateTime(2026, 9, 13, 18),
    );

    expect(state.focusMinutes, 31);
    expect(settings.get('quest_progress_1'), 31);
  });

  test('날짜가 바뀌면 클레임과 세션 미션을 초기화하고 새 날짜 기록만 센다', () async {
    await settings.putAll({
      'daily_quest_completed_date': '2026-09-12',
      'quest_claimed_1': true,
      'quest_progress_2': 4,
      'quest_progress_3': 2,
    });
    await studies.add(StudyData(
      date: '2026-09-12',
      totalStudyTime: '02:00:00.000',
      targetedStudyTime: '01:00:00.000',
      totalBreakTime: '00:10:00.000',
      studyAndBreakTime: const [],
    ));

    final state = await DailyQuestStore().refresh(
      settingsBox: settings,
      studyBox: studies,
      now: DateTime(2026, 9, 13),
    );

    expect(state.focusMinutes, 0);
    expect(state.sessionCount, 0);
    expect(state.intervalCount, 0);
    expect(state.isClaimed(1), isFalse);
  });

  test('날짜 전환 refresh가 먼저 요청된 전날 클레임을 지우지 않는다', () async {
    await settings.putAll({
      'daily_quest_completed_date': '2026-09-12',
      'quest_progress_2': 1,
      'moldo_gems': 100,
    });
    final store = DailyQuestStore();

    final claim = store.claim(
      settingsBox: settings,
      questNumber: 2,
      now: DateTime(2026, 9, 12, 23, 59),
    );
    final refresh = store.refresh(
      settingsBox: settings,
      studyBox: studies,
      now: DateTime(2026, 9, 13),
    );

    expect((await claim).awarded, isTrue);
    await refresh;
    expect(settings.get('moldo_gems'), 115);
    expect(settings.get('daily_quest_completed_date'), '2026-09-13');
    expect(settings.get('quest_progress_2'), 0);
    expect(settings.get('quest_claimed_2'), isFalse);
  });

  test('정산 기록과 refresh는 같은 큐에서 날짜 초기화와 증가를 보존한다', () async {
    await settings.put('daily_quest_completed_date', '2026-09-12');
    final store = DailyQuestStore();

    final settlement = store.recordSettlement(
      settingsBox: settings,
      settlementId: 'session-1',
      isInterval: true,
      now: DateTime(2026, 9, 13),
    );
    final refresh = store.refresh(
      settingsBox: settings,
      studyBox: studies,
      now: DateTime(2026, 9, 13),
    );
    await Future.wait([settlement, refresh]);
    await store.recordSettlement(
      settingsBox: settings,
      settlementId: 'session-1',
      isInterval: true,
      now: DateTime(2026, 9, 13),
    );

    expect(settings.get('quest_progress_2'), 1);
    expect(settings.get('quest_progress_3'), 1);
  });

  test('동시 클레임은 한 번만 15젬을 지급한다', () async {
    await settings.putAll({
      'daily_quest_completed_date': '2026-09-13',
      'quest_progress_2': 1,
      'moldo_gems': 100,
    });
    final store = DailyQuestStore();

    final results = await Future.wait([
      store.claim(
          settingsBox: settings, questNumber: 2, now: DateTime(2026, 9, 13)),
      store.claim(
          settingsBox: settings, questNumber: 2, now: DateTime(2026, 9, 13)),
    ]);

    expect(results.where((result) => result.awarded).length, 1);
    expect(settings.get('moldo_gems'), 115);
    expect(settings.get('quest_claimed_2'), isTrue);
  });
}
