import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/timer/personal_goal_store.dart';
import 'package:moldo/timer/session_history.dart';
import 'package:moldo/timer/streak.dart';

/// 지운 기록을 그대로 되살리는 데 필요한 것.
typedef DeletedStudy = ({
  String uid,
  dynamic key,
  StudyData record,
  Map<String, dynamic> summaries,
});

class MyPageViewModel {
  MyPageViewModel({
    String Function()? userUid,
    SocialService Function()? socialServiceFactory,
  })  : _userUid = userUid,
        _socialServiceFactory = socialServiceFactory;

  final String Function()? _userUid;
  final SocialService Function()? _socialServiceFactory;

  Future<void> allDelete() async {
    var box = Hive.box<StudyData>(getUserUid());
    await box.clear();
    IosHomeWidgetService.requestSyncForUser(
      uid: getUserUid(),
      fallbackNickname: currentUserDisplayName,
      renderAvatar: false,
    );
  }

  /// [key]는 상자에서 기록을 가리키는 키라 다른 기록을 지워도 바뀌지 않는다.
  /// 돌려준 값을 [restoreItem]에 넘기면 되살아난다. 지울 기록이 없으면 null이다.
  Future<DeletedStudy?> deleteItem(dynamic key) async {
    final uid = getUserUid();
    final box = Hive.box<StudyData>(uid);
    final record = box.get(key);
    if (record == null) return null;
    // 타이머는 그날의 첫 기록에 세션을 합치므로, 정산 요약은 그 기록의 것이다.
    final ownsSummaries = identical(
        box.values.firstWhere((item) => item.date == record.date), record);
    // 화면이 바로 다시 그려지도록 두 삭제를 기다림 없이 함께 시작한다.
    final (_, summaries) = await (
      box.delete(key),
      ownsSummaries && Hive.isBoxOpen('settings_$uid')
          ? sessionHistoryStore.removeDay(
              Hive.box<dynamic>('settings_$uid'), record.date)
          : Future.value(const <String, dynamic>{}),
    ).wait;
    IosHomeWidgetService.requestSyncForUser(
      uid: uid,
      fallbackNickname: currentUserDisplayName,
      renderAvatar: false,
    );
    return (uid: uid, key: key, record: record, summaries: summaries);
  }

  /// [deleteItem]으로 지운 기록과 정산 요약을 원래 키로 되살린다.
  ///
  /// 키가 같아야 목록의 제자리로 돌아온다. 그사이 사용자가 바뀌어도 지운 사람의 상자에 넣는다.
  Future<void> restoreItem(DeletedStudy deleted) async {
    final (:uid, :key, :record, :summaries) = deleted;
    await Future.wait([
      Hive.box<StudyData>(uid).put(key, record),
      if (summaries.isNotEmpty)
        Hive.box<dynamic>('settings_$uid').putAll(summaries),
    ]);
    IosHomeWidgetService.requestSyncForUser(
      uid: uid,
      fallbackNickname: currentUserDisplayName,
      renderAvatar: false,
    );
  }

  String getNickname() {
    final boxName = 'settings_${getUserUid()}';
    if (Hive.isBoxOpen(boxName)) {
      final saved = Hive.box<dynamic>(boxName).get('nickname');
      if (saved is String && saved.trim().isNotEmpty) return saved.trim();
    }
    return currentUserDisplayName;
  }

  String? getProfileImageUrl() => null;

  Future<void> updateNickname(String nickname) async {
    final normalized = nickname.trim();
    final uid = getUserUid();
    final box = await Hive.openBox<dynamic>('settings_$uid');
    // 서버 프로필을 읽기 전에는 기기에만 두고, 첫 동기화가 함께 올린다.
    if (!isServerProfileUnread(box)) {
      await (_socialServiceFactory?.call() ?? SocialServiceFactory.create())
          .updateUserProfile(uid, nickname: normalized);
    }
    await box.put('nickname', normalized);
    IosHomeWidgetService.requestSyncForUser(
      uid: uid,
      fallbackNickname: normalized,
      renderAvatar: false,
    );
  }

  String getUserUid() {
    return _userUid?.call() ?? currentUserUid;
  }

  String formatDate(String date) {
    DateTime parsedDate = DateTime.parse(date);
    return DateFormat('yyyy-MM-dd').format(parsedDate);
  }

  String formatTime(String timeString) {
    List<String> timeParts = timeString.split(':');
    double hours = double.parse(timeParts[0]);
    double minutes = double.parse(timeParts[1]);
    double seconds = double.parse(timeParts[2]);

    List<String> formattedParts = [];
    if (hours > 0) {
      formattedParts.add('${hours.toInt()}${'common.hour'.tr()}');
    }
    if (minutes > 0) {
      formattedParts.add('${minutes.toInt()}${'common.minute'.tr()}');
    }
    if (seconds > 0) {
      formattedParts.add('${seconds.toInt()}${'common.second'.tr()}');
    }

    return formattedParts.join(' ');
  }

  String formatDuration(Duration duration) {
    String hours =
        duration.inHours > 0 ? '${duration.inHours}${'common.hour'.tr()} ' : '';
    String minutes = duration.inMinutes % 60 > 0
        ? '${duration.inMinutes % 60}${'common.minute'.tr()} '
        : '';
    String seconds = duration.inSeconds % 60 > 0
        ? '${duration.inSeconds % 60}${'common.second'.tr()}'
        : '0${'common.second'.tr()}';
    return '$hours$minutes$seconds'.trim();
  }

  Duration stringToDuration(String durationString) {
    final duration = tryParseStudyDuration(durationString);
    if (duration != null) return duration;

    List<String> parts = durationString.split(':');
    int hours = int.parse(parts[0]);
    int minutes = int.parse(parts[1]);
    int seconds = int.parse(parts[2].split('.')[0]);
    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }

  Map<String, dynamic> getGoldilocksAnalysis(List<StudyData> list) {
    if (list.isEmpty) {
      return {'message': 'main.goldilocks_no_data', 'hasEnoughData': false};
    }

    final intervalSessions = list.where((data) {
      return stringToDuration(data.totalStudyTime).inSeconds > 0 &&
          stringToDuration(data.totalBreakTime).inSeconds > 0;
    }).toList();

    if (intervalSessions.length < 2) {
      return {'message': 'main.goldilocks_not_enough', 'hasEnoughData': false};
    }

    double totalRatio = 0.0;
    int validCount = 0;
    double avgStudySeconds = 0;
    double avgBreakSeconds = 0;

    for (var session in intervalSessions) {
      final studySec = stringToDuration(session.totalStudyTime).inSeconds;
      final breakSec = stringToDuration(session.totalBreakTime).inSeconds;

      if (studySec > 0 && breakSec > 0) {
        totalRatio += (breakSec / studySec);
        avgStudySeconds += studySec;
        avgBreakSeconds += breakSec;
        validCount++;
      }
    }

    if (validCount == 0) {
      return {'message': 'main.goldilocks_invalid', 'hasEnoughData': false};
    }

    avgStudySeconds /= validCount;
    avgBreakSeconds /= validCount;
    final avgRatioPercent = (totalRatio / validCount) * 100;

    final studyMin = (avgStudySeconds / 60).round();
    final breakMin = (avgBreakSeconds / 60).round();

    return {
      'hasEnoughData': true,
      'avgStudyMinutes': studyMin,
      'avgBreakMinutes': breakMin,
      'ratioPercent': avgRatioPercent.toStringAsFixed(1),
      'message': 'main.goldilocks_success_msg'
    };
  }

  // 최종 목표 가져오기
  Future<int> getUserTargetGoal() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    return personalGoalStore.read(box);
  }

  // 최종 목표 설정하기 (초 단위)
  Future<void> setUserTargetGoal(int seconds) async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    await personalGoalStore.write(box, seconds);
    IosHomeWidgetService.requestSyncForUser(
      uid: getUserUid(),
      fallbackNickname: currentUserDisplayName,
      renderAvatar: false,
    );
  }

  // 현재 스트릭 가져오기
  Future<int> getCurrentStreak() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    return visibleStreak(
      (
        count: box.get('current_streak', defaultValue: 0) as int,
        lastDay: box.get('last_success_date') as String?,
      ),
      today: DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
  }
}
