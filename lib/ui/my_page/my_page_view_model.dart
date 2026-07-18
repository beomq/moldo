import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:intl/intl.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/garden/garden_engine.dart';

class MyPageViewModel {
  void logout() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }

  void unregister() async {
    try {
      await FirebaseAuth.instance.currentUser?.delete();
    } catch (_) {}
  }

  void allDelete() async {
    var box = Hive.box<StudyData>(getUserUid());
    await box.clear();
  }

  void deleteItemAtIndex(int index) async {
    var box = Hive.box<StudyData>(getUserUid());
    if (index < box.length) {
      await box.deleteAt(index);
    }
  }

  String getNickname() {
    try {
      return FirebaseAuth.instance.currentUser?.displayName ?? '테스트 유저';
    } catch (_) {
      return '테스트 유저';
    }
  }

  String getProfileImageUrl() {
    try {
      return FirebaseAuth.instance.currentUser?.photoURL ??
          'https://cdn.pixabay.com/photo/2023/06/03/17/11/giraffe-8038107_1280.jpg';
    } catch (_) {
      return 'https://cdn.pixabay.com/photo/2023/06/03/17/11/giraffe-8038107_1280.jpg';
    }
  }

  String getUserUid() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'local_test_user';
    } catch (_) {
      return 'local_test_user';
    }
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
    if (hours > 0) formattedParts.add('${hours.toInt()}${'common.hour'.tr()}');
    if (minutes > 0) formattedParts.add('${minutes.toInt()}${'common.minute'.tr()}');
    if (seconds > 0) formattedParts.add('${seconds.toInt()}${'common.second'.tr()}');

    return formattedParts.join(' ');
  }

  String formatDuration(Duration duration) {
    String hours = duration.inHours > 0 ? '${duration.inHours}${'common.hour'.tr()} ' : '';
    String minutes =
        duration.inMinutes % 60 > 0 ? '${duration.inMinutes % 60}${'common.minute'.tr()} ' : '';
    String seconds =
        duration.inSeconds % 60 > 0 ? '${duration.inSeconds % 60}${'common.second'.tr()}' : '0${'common.second'.tr()}';
    return '$hours$minutes$seconds'.trim();
  }

  Duration stringToDuration(String durationString) {
    List<String> parts = durationString.split(':');
    int hours = int.parse(parts[0]);
    int minutes = int.parse(parts[1]);
    int seconds = int.parse(parts[2].split('.')[0]);
    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }


  Map<String, dynamic> getGoldilocksAnalysis(List<StudyData> list) {
    if (list.isEmpty) {
      return {
        'message': 'main.goldilocks_no_data',
        'hasEnoughData': false
      };
    }

    // focusScore가 4점(좋음) 또는 5점(최고)인 세션만 필터
    final highFocusSessions =
        list.where((data) => data.focusScore != null && data.focusScore! >= 4).toList();

    if (highFocusSessions.length < 2) {
      return {
        'message': 'main.goldilocks_not_enough',
        'hasEnoughData': false
      };
    }

    double totalRatio = 0.0;
    int validCount = 0;
    double avgStudySeconds = 0;
    double avgBreakSeconds = 0;

    for (var session in highFocusSessions) {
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
      return {
        'message': 'main.goldilocks_invalid',
        'hasEnoughData': false
      };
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
    final seconds = box.get('user_target_goal_seconds') as int?;
    if (seconds != null) return seconds;
    final minutes = box.get('user_target_goal_minutes', defaultValue: 120) as int;
    return minutes * 60;
  }

  // 최종 목표 설정하기 (초 단위)
  Future<void> setUserTargetGoal(int seconds) async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    await box.put('user_target_goal_seconds', seconds);
  }

  // 현재 스트릭 가져오기
  Future<int> getCurrentStreak() async {
    final box = await Hive.openBox('settings_${getUserUid()}');
    final String? lastSuccess = box.get('last_success_date') as String?;
    if (lastSuccess != null) {
      final lastDate = DateTime.parse(lastSuccess);
      final todayDate = DateTime.parse(DateFormat('yyyy-MM-dd').format(DateTime.now()));
      final difference = todayDate.difference(lastDate).inDays;
      if (difference > 1) {
        await box.put('current_streak', 0);
      }
    }
    return box.get('current_streak', defaultValue: 0) as int;
  }
}
