import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/data/model/study_data.dart';

/// 현재 로그인한 사용자의 로컬 저장소.
///
/// 로그인하거나 계정을 바꿀 때마다 [open]을 다시 호출해, 화면이 항상
/// 현재 사용자의 기록만 읽게 한다.
abstract final class UserSession {
  static Box<StudyData>? _studies;

  static Box<StudyData> get studies {
    final box = _studies;
    if (box == null || !box.isOpen) {
      throw StateError('UserSession.open()을 먼저 호출해야 합니다.');
    }
    return box;
  }

  static Future<void> open(String uid) async {
    await Hive.openBox<dynamic>('settings_$uid');
    await Hive.openBox<dynamic>('weekly_routines_$uid');
    _studies = await Hive.openBox<StudyData>(uid);
  }

  /// 탈퇴한 사용자의 로컬 데이터를 비운다.
  static Future<void> erase(String uid) async {
    await (await Hive.openBox<dynamic>('settings_$uid')).clear();
    await (await Hive.openBox<dynamic>('weekly_routines_$uid')).clear();
    await (await Hive.openBox<StudyData>(uid)).clear();
  }
}
