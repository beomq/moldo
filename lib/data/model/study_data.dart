import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/timer/timer_engine.dart';

part 'study_data.g.dart';

@HiveType(typeId: 0)
class StudyData extends HiveObject {
  @HiveField(0)
  String date;

  @HiveField(1)
  String totalStudyTime;

  @HiveField(2)
  String targetedStudyTime;

  @HiveField(3)
  String totalBreakTime;

  @HiveField(4)
  List<Duration> studyAndBreakTime;

  @HiveField(5)
  int? focusScore; // 주관적 집중 점수 (1 ~ 5점)

  StudyData({
    required this.date,
    required this.totalStudyTime,
    required this.targetedStudyTime,
    required this.totalBreakTime,
    required this.studyAndBreakTime,
    this.focusScore,
  });

  /// 목표가 없는 집중은 시간으로만 세고 달성률에는 넣지 않는다.
  bool get hasGoal => TimerEngine.hasTarget(targetedStudyTime);
}
