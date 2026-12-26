import 'dart:io';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/data/service/item_sync.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:path_provider/path_provider.dart';

/// Firebase를 쓰던 버전이 이 기기에 남긴 사용자 기록.
class LegacyAccount {
  const LegacyAccount({
    required this.id,
    required this.nickname,
    required this.studyDays,
    required this.gems,
    required this.level,
  });

  final String id;
  final String nickname;
  final int studyDays;
  final int gems;
  final int level;
}

/// Firebase 사용자 ID로 저장된 로컬 기록을 새 계정으로 복사한다.
///
/// 이전 기록이 누구 것인지 자동으로 알 수 없으므로, 첫 로그인 때 사용자가
/// 직접 고르게 한다. 원본 파일은 지우지 않는다.
class LegacyAccountImporter {
  LegacyAccountImporter({Directory? directory}) : _directory = directory;

  static const _claimsBox = 'legacy_account_claims_v1';
  static const _decisionKey = 'legacy_import_decision_v1';
  static const _pendingKey = 'legacy_import_pending_v1';

  // Hive는 파일 이름을 소문자로 저장한다. Supabase ID에는 '-'가 있어 제외된다.
  static final _settingsFile = RegExp(r'^settings_([a-z0-9]{20,128})\.hive$');

  // 이전 서버의 모임이나 진행 중이던 동작을 가리키는 값은 옮기지 않는다.
  static const _skippedKeys = {
    'active_timer_session_v1',
    'group_focus_settlements_v1',
    'last_session_start_choice_v1',
    'profile_sync_outbox_v1',
    _decisionKey,
    _pendingKey,
  };
  static const _skippedPrefixes = [
    'attendance_outbox_v1_',
    'boss_attack_outbox_v1_',
    'boss_reward_local_',
    'group_focus_seconds_',
  ];

  final Directory? _directory;

  /// 아직 가져올지 정하지 않은 이전 기록 목록.
  Future<List<LegacyAccount>> findCandidates(String uid) async {
    final settings = await Hive.openBox<dynamic>('settings_$uid');
    if (settings.containsKey(_decisionKey)) return const [];

    final directory = _directory ?? await getApplicationDocumentsDirectory();
    if (!directory.existsSync()) return const [];
    final claims = await Hive.openBox<dynamic>(_claimsBox);
    final accounts = <LegacyAccount>[];
    for (final file in directory.listSync().whereType<File>()) {
      final id = _settingsFile.firstMatch(file.uri.pathSegments.last)?.group(1);
      if (id == null || claims.containsKey(id)) continue;
      final legacySettings = await Hive.openBox<dynamic>('settings_$id');
      final studies = await Hive.openBox<StudyData>(id);
      final nickname = legacySettings.get('nickname');
      final account = LegacyAccount(
        id: id,
        nickname:
            nickname is String && nickname.isNotEmpty ? nickname : '이름 없는 기록',
        studyDays: studies.values.map((data) => data.date).toSet().length,
        gems: legacySettings.get('moldo_gems', defaultValue: 0) as int,
        level: legacySettings.get('garden_level', defaultValue: 1) as int,
      );
      await legacySettings.close();
      await studies.close();
      if (account.studyDays > 0 || account.gems > 0) accounts.add(account);
    }
    accounts.sort((a, b) => b.studyDays.compareTo(a.studyDays));
    return accounts;
  }

  /// 가져오기를 거절했거나 가져올 기록이 없음을 기억한다.
  Future<void> skip(String uid) async {
    final settings = await Hive.openBox<dynamic>('settings_$uid');
    await settings.put(_decisionKey, 'skipped');
  }

  /// 가져오는 도중 앱이 꺼졌다면 처음부터 다시 복사한다.
  Future<void> resume(String uid) async {
    final settings = await Hive.openBox<dynamic>('settings_$uid');
    final pending = settings.get(_pendingKey);
    if (pending is String) await importInto(uid: uid, legacyId: pending);
  }

  Future<void> importInto({
    required String uid,
    required String legacyId,
  }) async {
    final settings = await Hive.openBox<dynamic>('settings_$uid');
    final claims = await Hive.openBox<dynamic>(_claimsBox);
    await settings.put(_pendingKey, legacyId);
    await claims.put(legacyId, uid);

    final studies = await Hive.openBox<StudyData>(uid);
    final legacyStudies = await Hive.openBox<StudyData>(legacyId);
    await studies.clear();
    await studies.addAll(
      legacyStudies.values.map(
        (data) => StudyData(
          date: data.date,
          targetedStudyTime: data.targetedStudyTime,
          totalStudyTime: data.totalStudyTime,
          totalBreakTime: data.totalBreakTime,
          studyAndBreakTime: List.of(data.studyAndBreakTime),
          focusScore: data.focusScore,
        ),
      ),
    );

    final routines = await Hive.openBox<dynamic>('weekly_routines_$uid');
    final legacyRoutines =
        await Hive.openBox<dynamic>('weekly_routines_$legacyId');
    await routines.putAll(legacyRoutines.toMap());

    final legacySettings = await Hive.openBox<dynamic>('settings_$legacyId');
    await settings.putAll({
      for (final entry in legacySettings.toMap().entries)
        if (!_isSkipped(entry.key)) entry.key: entry.value,
      // 서버 프로필을 읽고 나서 젬과 레벨을 새 서버로 올린다.
      serverProfileUnreadKey: profileRestoreBaseline(legacySettings),
      // 서버가 증감만 받게 되면 값을 올리는 대신 이것을 계정당 한 번 옮긴다.
      legacyImportKey: {
        'gems': legacySettings.get('moldo_gems', defaultValue: 0) as int,
        'exp': legacySettings.get('garden_exp', defaultValue: 0) as int,
        'level': legacySettings.get('garden_level', defaultValue: 1) as int,
        'streak': legacySettings.get('current_streak', defaultValue: 0) as int,
        'lastSuccessDate': legacySettings.get('last_success_date') as String?,
      },
      'profile_sync_outbox_v1': {
        'gems': legacySettings.get('moldo_gems', defaultValue: 0) as int,
        'exp': legacySettings.get('garden_exp', defaultValue: 0) as int,
        'level': legacySettings.get('garden_level', defaultValue: 1) as int,
        'streak': legacySettings.get('current_streak', defaultValue: 0) as int,
        'lastSuccessDate': legacySettings.get('last_success_date') as String?,
      },
      _decisionKey: 'imported',
    });
    await settings.delete(_pendingKey);

    await legacyStudies.close();
    await legacyRoutines.close();
    await legacySettings.close();
  }

  bool _isSkipped(dynamic key) =>
      _skippedKeys.contains(key) ||
      (key is String && _skippedPrefixes.any(key.startsWith));
}
