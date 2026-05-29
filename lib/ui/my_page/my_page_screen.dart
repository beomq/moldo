import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/model/weekly_routine.dart';
import 'package:intl/intl.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/ui/settings/settings_screen.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/main.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:moldo/ui/widget/app_toast.dart';

class MyPageScreen extends StatefulWidget {
  const MyPageScreen({super.key});

  @override
  State<MyPageScreen> createState() => _MyPageScreenState();
}

class _MyPageScreenState extends State<MyPageScreen> {
  final model = MyPageViewModel();
  ValueNotifier<Box<StudyData>?> studyDataNotifier =
      ValueNotifier<Box<StudyData>?>(null);
  int userTargetGoal = 120;
  int currentStreak = 0;
  int gardenExp = 0;
  int gardenLevel = 1;
  List<WeeklyRoutine> _weeklyRoutines = [];

  @override
  void initState() {
    super.initState();
    _initHive();
  }

  Future<void> _initHive() async {
    var box = await Hive.openBox<StudyData>(model.getUserUid());
    studyDataNotifier.value = box;

    final settingsBox = await Hive.openBox('settings_${model.getUserUid()}');
    gardenExp = settingsBox.get('garden_exp', defaultValue: 0) as int;
    gardenLevel = settingsBox.get('garden_level', defaultValue: 1) as int;

    userTargetGoal = await model.getUserTargetGoal();
    currentStreak = await model.getCurrentStreak();
    await _loadWeeklyRoutines();

    // [NEW] 1회성 로컬 데이터 -> 서버 동기화 마이그레이션 구동 (SSOT)
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (isFirebaseInitialized && user != null) {
        final socialService = FirebaseSocialService();
        final localGems = settingsBox.get('moldo_gems', defaultValue: 0) as int;
        final localExp = settingsBox.get('garden_exp', defaultValue: 0) as int;
        final localLevel = settingsBox.get('garden_level', defaultValue: 1) as int;
        final localStreak = currentStreak;
        final localLastSuccess = settingsBox.get('last_success_date', defaultValue: '') as String;

        await socialService.migrateLocalDataToServer(
          user.uid,
          {
            'gems': localGems,
            'exp': localExp,
            'level': localLevel,
            'streak': localStreak,
            'lastSuccessDate': localLastSuccess,
          },
        );
        debugPrint('[Migration] 로컬 데이터가 서버 Firestore에 성공적으로 병합 동기화되었습니다.');
      }
    } catch (e) {
      debugPrint('[Migration] 데이터 마이그레이션 실패: $e');
    }

    setState(() {});
  }

  Future<void> _loadWeeklyRoutines() async {
    final uid = model.getUserUid();
    final routineBox = await Hive.openBox('weekly_routines_$uid');
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    List<WeeklyRoutine> temp = [];
    for (int i = 1; i <= 7; i++) {
      final data = routineBox.get(i);
      if (data != null) {
        var routine = WeeklyRoutine.fromMap(Map<String, dynamic>.from(data));
        // 마지막 완료 날짜가 오늘과 다르면 완료 상태를 false로 자동 리셋
        if (routine.isCompleted && routine.lastUpdatedDate != todayStr) {
          routine = routine.copyWith(isCompleted: false);
          await routineBox.put(i, routine.toMap());
        }
        temp.add(routine);
      } else {
        // 기본값: 비어있음
        temp.add(WeeklyRoutine(
          dayOfWeek: i,
          category: '기타',
          title: '',
          targetMinutes: 30,
          isCompleted: false,
          lastUpdatedDate: '',
        ));
      }
    }
    setState(() {
      _weeklyRoutines = temp;
    });
  }

  @override
  void dispose() {
    studyDataNotifier.dispose();
    super.dispose();
  }

  Duration _getTotalStudyTime(List<StudyData> list) {
    Duration total = Duration.zero;
    for (var item in list) {
      total += model.stringToDuration(item.totalStudyTime);
    }
    return total;
  }

  Duration _getTotalTargetedStudyTime(List<StudyData> list) {
    Duration total = Duration.zero;
    for (var item in list) {
      total += model.stringToDuration(item.targetedStudyTime);
    }
    return total;
  }

  // 차트용 최근 7회 학습 정보 가공
  List<StudyData> _getRecentData(List<StudyData> allData, int count) {
    if (allData.isEmpty) return [];
    return allData.length > count
        ? allData.sublist(allData.length - count)
        : allData;
  }

  String _getEmojiForScore(int? score) {
    switch (score) {
      case 1:
        return '🥱';
      case 2:
        return '😟';
      case 3:
        return '😐';
      case 4:
        return '🙂';
      case 5:
        return '🔥';
      default:
        return '❔';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Box<StudyData>?>(
      valueListenable: studyDataNotifier,
      builder: (context, box, child) {
        if (box == null) {
          return const Scaffold(
            backgroundColor: Color(0xFF0F0F1A),
            body: Center(
              child: CircularProgressIndicator(color: Colors.deepPurpleAccent),
            ),
          );
        }

        final allData = box.values.toList();
        final totalStudy = _getTotalStudyTime(allData);
        final totalTarget = _getTotalTargetedStudyTime(allData);
        final totalAchievement = totalTarget.inSeconds > 0
            ? (totalStudy.inSeconds / totalTarget.inSeconds * 100)
            : 0.0;

        final recentData = _getRecentData(allData, 7);
        final analysis = model.getGoldilocksAnalysis(allData);
        final roadmap = model.getProgressRoadmap(gardenLevel, gardenExp, userTargetGoal, currentStreak);

        return Scaffold(
          backgroundColor: const Color(0xFF0F0F1A), // 프리미엄 다크 네이비 메인 백그라운드
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 상단 프로필 및 타이틀
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Colors.deepPurpleAccent, Colors.cyanAccent],
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 28,
                          backgroundImage: NetworkImage(model.getProfileImageUrl()),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${model.getNickname()}${'main.title_suffix'.tr()}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'main.main_subtitle'.tr(),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined, color: Colors.white70, size: 24),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const SettingsScreen()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // 글래스모피즘 핵심 지표 요약 박스
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withOpacity(0.08),
                          Colors.white.withOpacity(0.03)
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.12),
                        width: 1,
                      ),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStatColumn(
                          Icons.timer_outlined,
                          totalStudy.inHours > 0
                              ? 'main.hours_minutes_unit'.tr(args: [totalStudy.inHours.toString(), (totalStudy.inMinutes % 60).toString()])
                              : 'main.minutes_unit'.tr(args: [totalStudy.inMinutes.toString()]),
                          'main.total_focus'.tr(),
                        ),
                        _buildStatColumn(
                          Icons.offline_bolt_outlined,
                          totalAchievement.isNaN
                              ? '0%'
                              : '${totalAchievement.toStringAsFixed(1)}%',
                          'main.avg_achievement'.tr(),
                        ),
                        _buildStatColumn(
                          Icons.calendar_today_outlined,
                          '${allData.length}${'main.days_unit'.tr()}',
                          'main.accumulated_days'.tr(),
                        ),

                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildRoadmapSection(allData, roadmap),
                  const SizedBox(height: 16),
                  _buildStampBoard(allData, roadmap),
                  const SizedBox(height: 24),
                  _buildWeeklyRoutineSection(),
                  const SizedBox(height: 24),

                  // fl_chart 기반 학습 성과 및 집중 이모티 차트
                  if (recentData.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4.0),
                      child: Text(
                        'main.focus_trend'.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      height: 240,
                      decoration: BoxDecoration(
                        color: const Color(0xFF16162A),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.05)),
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 24, 16, 12),
                      child: BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          maxY: recentData.map((e) => model.stringToDuration(e.totalStudyTime).inMinutes.toDouble()).reduce((a, b) => a > b ? a : b) + 15,
                          barTouchData: BarTouchData(
                            touchTooltipData: BarTouchTooltipData(
                              tooltipBgColor: Colors.deepPurpleAccent,
                              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                                final item = recentData[group.x.toInt()];
                                final min = rod.toY.toInt();
                                final emoji = _getEmojiForScore(item.focusScore);
                                return BarTooltipItem(
                                  'main.trend_tooltip'.tr(args: [emoji, min.toString()]),
                                  const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                );
                              },
                            ),
                          ),
                          titlesData: FlTitlesData(
                            show: true,
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (double value, TitleMeta meta) {
                                  int index = value.toInt();
                                  if (index < 0 || index >= recentData.length) return const SizedBox();
                                  final item = recentData[index];
                                  final dateParts = item.date.split('-');
                                  final dateLabel = dateParts.length > 2
                                      ? '${dateParts[1]}/${dateParts[2]}'
                                      : item.date;
                                  return SideTitleWidget(
                                    axisSide: meta.axisSide,
                                    child: Text(
                                      dateLabel,
                                      style: const TextStyle(color: Colors.grey, fontSize: 10),
                                    ),
                                  );
                                },
                              ),
                            ),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 30,
                                getTitlesWidget: (double value, TitleMeta meta) {
                                  return Text(
                                    '${value.toInt()}m',
                                    style: const TextStyle(color: Colors.grey, fontSize: 9),
                                  );
                                },
                              ),
                            ),
                            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          ),
                          gridData: FlGridData(
                            show: true,
                            drawVerticalLine: false,
                            getDrawingHorizontalLine: (value) => FlLine(
                              color: Colors.white.withOpacity(0.05),
                              strokeWidth: 1,
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          barGroups: List.generate(recentData.length, (index) {
                            final item = recentData[index];
                            final studyMin = model.stringToDuration(item.totalStudyTime).inMinutes.toDouble();
                            return BarChartGroupData(
                              x: index,
                              barRods: [
                                BarChartRodData(
                                  toY: studyMin,
                                  gradient: const LinearGradient(
                                    colors: [Colors.deepPurpleAccent, Colors.purpleAccent],
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                  ),
                                  width: 14,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                )
                              ],
                            );
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // 골디락스 집중-휴식 비율 AI 피드백 패널
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: Text(
                      'main.goldilocks_analysis'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        colors: analysis['hasEnoughData']
                            ? [Colors.deepPurple.shade900.withOpacity(0.4), Colors.purple.shade900.withOpacity(0.2)]
                            : [Colors.white.withOpacity(0.04), Colors.white.withOpacity(0.02)],
                      ),
                      border: Border.all(
                        color: analysis['hasEnoughData']
                            ? Colors.deepPurpleAccent.withOpacity(0.3)
                            : Colors.white.withOpacity(0.08),
                        width: 1.5,
                      ),
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (analysis['hasEnoughData'])
                          Row(
                            children: [
                              const Icon(Icons.auto_awesome, color: Colors.cyanAccent, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'main.goldilocks_has_data_title'.tr(args: [analysis['ratioPercent'].toString()]),
                                style: const TextStyle(
                                  color: Colors.cyanAccent,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          )
                        else
                          Row(
                            children: [
                              Icon(Icons.info_outline, color: Colors.grey.shade400, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'main.goldilocks_no_data_title'.tr(),
                                style: const TextStyle(color: Colors.grey, fontSize: 14),
                              ),
                            ],
                          ),
                        const SizedBox(height: 12),
                        Text(
                          analysis['hasEnoughData']
                              ? 'main.goldilocks_success_msg'.tr(args: [
                                  analysis['avgStudyMinutes'].toString(),
                                  analysis['avgBreakMinutes'].toString(),
                                  (analysis['avgBreakMinutes'] / analysis['avgStudyMinutes']).toStringAsFixed(2)
                                ])
                              : (analysis['message'] as String).tr(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            height: 1.6,
                          ),
                        ),
                      ],

                    ),
                  ),
                  const SizedBox(height: 24),

                  // 지난 기록 상세
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: Text(
                      'main.timeline'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (allData.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40.0),
                        child: Text(
                          'main.no_data'.tr(),
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                        ),
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: allData.length,
                      itemBuilder: (context, index) {
                        final reversedIndex = allData.length - 1 - index;
                        final studyData = allData[reversedIndex];

                        final targetedDuration = model.stringToDuration(studyData.targetedStudyTime);
                        final totalDuration = model.stringToDuration(studyData.totalStudyTime);
                        final double achievementRate = targetedDuration.inSeconds > 0
                            ? totalDuration.inSeconds / targetedDuration.inSeconds * 100
                            : 0.0;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16162A),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withOpacity(0.04)),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Dismissible(
                              key: Key(studyData.date + reversedIndex.toString()),
                              onDismissed: (direction) {
                                model.deleteItemAtIndex(reversedIndex);
                                studyDataNotifier.value = studyDataNotifier.value;
                                AppToast.show(context, 'main.delete_success'.tr(),
                                    type: AppToastType.success);
                              },
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20.0),
                                color: Colors.redAccent.withOpacity(0.8),
                                child: const Icon(Icons.delete_sweep, color: Colors.white, size: 28),
                              ),
                              child: Theme(
                                data: Theme.of(context).copyWith(
                                  dividerColor: Colors.transparent,
                                  unselectedWidgetColor: Colors.white,
                                ),
                                child: ExpansionTile(
                                  iconColor: Colors.deepPurpleAccent,
                                  collapsedIconColor: Colors.grey,
                                  title: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        model.formatDate(studyData.date),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.deepPurpleAccent.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '${'main.focus_score'.tr()}: ${_getEmojiForScore(studyData.focusScore)}',
                                          style: const TextStyle(
                                            color: Colors.cyanAccent,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    '${'main.achievement_rate'.tr()}: ${achievementRate.toStringAsFixed(1)}% | ${'main.focus_title'.tr()}: ${model.formatTime(studyData.totalStudyTime)}',
                                    style: const TextStyle(color: Colors.grey, fontSize: 11),
                                  ),
                                  children: [
                                    const Divider(color: Colors.white12, height: 1),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          _buildDetailRow('main.detail_target'.tr(), model.formatTime(studyData.targetedStudyTime)),
                                          _buildDetailRow('main.detail_actual'.tr(), model.formatTime(studyData.totalStudyTime)),
                                          _buildDetailRow('main.detail_break'.tr(), model.formatTime(studyData.totalBreakTime)),
                                          const SizedBox(height: 8),
                                          Text(
                                            'main.detail_lap'.tr(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                              color: Colors.grey,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          ...List<Widget>.generate(
                                            studyData.studyAndBreakTime.length ~/ 2,
                                            (int subIndex) {
                                              Duration studyDuration = studyData.studyAndBreakTime[subIndex * 2];
                                              Duration breakDuration = studyData.studyAndBreakTime[subIndex * 2 + 1];
                                              return Container(
                                                margin: const EdgeInsets.symmetric(vertical: 4),
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withOpacity(0.03),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  context.locale.languageCode == 'ko'
                                                      ? '${subIndex + 1}${'main.lap_format'.tr()}${model.formatDuration(studyDuration)}${'main.lap_break'.tr()}${model.formatDuration(breakDuration)}'
                                                      : '${'main.lap_format'.tr()}${subIndex + 1}${'\tFocus: '}${model.formatDuration(studyDuration)}${'\tBreak: '}${model.formatDuration(breakDuration)}',
                                                  style: const TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatColumn(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: Colors.cyanAccent, size: 24),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.grey,
            ),
          ),
        ),
      ],
    );
  }


  Widget _buildDetailRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
        ],
      ),
    );
  }

  void _showTargetGoalDialog(BuildContext context) {
    int tempGoal = userTargetGoal;
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: AlertDialog(
                backgroundColor: const Color(0xFF16162A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(color: Colors.white.withOpacity(0.12), width: 1.5),
                ),
                title: Row(
                  children: [
                    const Icon(Icons.track_changes_rounded, color: Colors.cyanAccent),
                    const SizedBox(width: 8),
                    Text(
                      'main.setting_goal_title'.tr(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                  ],
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'main.setting_goal_desc'.tr(),
                      style: TextStyle(color: Colors.grey.shade400, fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                         Text(
                          'main.setting_goal_label'.tr(),
                          style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'input.minutes_format'.tr(args: [tempGoal.toString()]),
                          style: const TextStyle(color: Colors.cyanAccent, fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'MavenPro'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.cyanAccent,
                        inactiveTrackColor: Colors.white.withOpacity(0.08),
                        thumbColor: Colors.cyanAccent,
                        trackHeight: 4.0,
                      ),
                      child: Slider(
                        value: tempGoal.toDouble(),
                        min: 20.0,
                        max: 240.0,
                        divisions: 44, // 5분 단위
                        onChanged: (val) {
                          setModalState(() {
                            tempGoal = val.toInt();
                          });
                        },
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('main.setting_goal_cancel'.tr(), style: TextStyle(color: Colors.grey.shade400)),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.cyanAccent.withOpacity(0.1),
                      foregroundColor: Colors.cyanAccent,
                      side: const BorderSide(color: Colors.cyanAccent, width: 1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      await model.setUserTargetGoal(tempGoal);
                      Navigator.pop(context);
                      _initHive();
                    },
                    child: Text('main.setting_goal_done'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],

              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRoadmapSection(List<StudyData> allData, Map<String, dynamic> roadmap) {
    final int level = roadmap['level'] as int;
    final String levelName = roadmap['levelName'] as String;
    final int currentExp = roadmap['currentExp'] as int;
    final int neededExp = roadmap['neededExp'] as int;
    
    double progressPercent = 0.0;
    String footerText = '';
    
    if (neededExp == 9999) {
      progressPercent = 1.0;
      footerText = 'main.roadmap_max_level_desc'.tr();
    } else {
      progressPercent = currentExp / neededExp;
      progressPercent = progressPercent.clamp(0.0, 1.0);
      
      final int remainingExp = neededExp - currentExp;
      
      String nextLevelNameKey = '';
      if (level == 1) nextLevelNameKey = 'roadmap.level_2_name';
      if (level == 2) nextLevelNameKey = 'roadmap.level_3_name';
      if (level == 3) nextLevelNameKey = 'roadmap.level_4_name';
      if (level == 4) nextLevelNameKey = 'roadmap.level_5_name';
      
      footerText = 'main.roadmap_next_level_desc'.tr(args: [nextLevelNameKey.tr(), remainingExp.toString()]);
    }


    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.diamond_rounded, color: Color(0xFFFF5A36), size: 18),
              const SizedBox(width: 8),
              Text(
                'main.roadmap_title'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _showTargetGoalDialog(context),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.05),
                  ),
                  child: const Icon(Icons.edit_rounded, color: Colors.white70, size: 14),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF5A36).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Level $level',
                  style: const TextStyle(
                    color: Color(0xFFFF5A36),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${'main.current_level'.tr()}${levelName.startsWith('roadmap.') ? levelName.tr() : levelName}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${'main.accumulated_focus_days'.tr()}${allData.length}${'main.days_unit'.tr()}',
                  style: TextStyle(
                    color: Colors.grey.shade400,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),


          const SizedBox(height: 12),
          Stack(
            children: [
              Container(
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                height: 10,
                width: MediaQuery.of(context).size.width * 0.8 * progressPercent,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8E75FF), Color(0xFFFF5A36)],
                  ),
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFF5A36).withOpacity(0.3),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            footerText,
            style: TextStyle(
              color: Colors.grey.shade400,
              fontSize: 11,
              height: 1.4,
            ),
          ),
          if (currentStreak > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFF5A36).withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFF5A36).withOpacity(0.15)),
              ),
              child: Row(
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 8),
                  Text(
                    '${context.locale.languageCode == 'ko' ? '' : '🔥 '}$currentStreak${'main.streak_suffix'.tr()}',
                    style: const TextStyle(color: Color(0xFFFF5A36), fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                  const Spacer(),
                  if ((roadmap['bonusDays'] as int) > 0)
                    Text(
                      '${'main.booster_title'.tr()}${roadmap['bonusDays']}${'main.booster_suffix'.tr()}',
                      style: const TextStyle(color: Colors.amberAccent, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStampBoard(List<StudyData> allData, Map<String, dynamic> currentRoadmap) {
    final Duration recommended = currentRoadmap['recommendedDuration'] as Duration;
    final int recommendedMinutes = recommended.inMinutes;

    List<Map<String, dynamic>> stamps = [];
    DateTime now = DateTime.now();

    for (int i = 6; i >= 0; i--) {
      DateTime date = now.subtract(Duration(days: i));
      String dateStr = model.formatDate(date.toIso8601String().split('T')[0]);
      
      final dayKeys = ['days.mon', 'days.tue', 'days.wed', 'days.thu', 'days.fri', 'days.sat', 'days.sun'];
      String dayName = dayKeys[date.weekday - 1].tr();

      final dailyData = allData.where((d) => d.date == dateStr).toList();

      
      bool hasRecord = dailyData.isNotEmpty;
      bool isSuccess = false;
      Duration actualDuration = Duration.zero;

      if (hasRecord) {
        for (var d in dailyData) {
          actualDuration += model.stringToDuration(d.totalStudyTime);
        }
        isSuccess = actualDuration >= recommended;
      }

      stamps.add({
        'dayName': dayName,
        'hasRecord': hasRecord,
        'isSuccess': isSuccess,
        'dateLabel': '${date.month}/${date.day}',
      });
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFF5A36), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'main.stamp_title'.tr(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${'main.stamp_target_prefix'.tr()}$recommendedMinutes${'main.stamp_target_suffix'.tr()}',
                  style: TextStyle(
                    color: Colors.grey.shade400,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: stamps.map((stamp) {
              Color borderColor = Colors.white.withOpacity(0.08);
              Color bgColor = Colors.white.withOpacity(0.02);
              Widget icon = const Icon(Icons.circle_outlined, color: Colors.grey, size: 16);
              
              if (stamp['isSuccess']) {
                borderColor = const Color(0xFF00F5D4).withOpacity(0.4);
                bgColor = const Color(0xFF00F5D4).withOpacity(0.08);
                icon = const Text('💎', style: TextStyle(fontSize: 18));
              } else if (stamp['hasRecord']) {
                borderColor = const Color(0xFF8E75FF).withOpacity(0.4);
                bgColor = const Color(0xFF8E75FF).withOpacity(0.08);
                icon = const Text('🪨', style: TextStyle(fontSize: 18));
              }

              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor, width: stamp['isSuccess'] || stamp['hasRecord'] ? 1.5 : 1.0),
                  ),
                  child: Column(
                    children: [
                      Text(
                        stamp['dayName'],
                        style: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 24,
                        child: Center(child: icon),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        stamp['dateLabel'],
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyRoutineSection() {
    final Map<String, String> categoryEmojis = {
      '개발': '💻',
      '공부': '📝',
      '독서': '📖',
      '디자인': '🎨',
      '운동': '🏃',
      '러닝': '👟',
      '기타': '⚙️',
    };

    final dayShortNames = ['월', '화', '수', '목', '금', '토', '일'];
    final today = DateTime.now();
    final todayDayOfWeek = today.weekday; // 1: 월 ~ 7: 일

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_rounded, color: Colors.purpleAccent, size: 18),
              const SizedBox(width: 8),
              const Text(
                '퇴근 후 주간 플래너 📅',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const Spacer(),
              Text(
                '탭하여 루틴 수정',
                style: TextStyle(
                  color: Colors.grey.shade500,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 130,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 7,
              itemBuilder: (context, index) {
                final dayOfWeek = index + 1;
                final isToday = (dayOfWeek == todayDayOfWeek);
                final routine = _weeklyRoutines.firstWhere(
                  (r) => r.dayOfWeek == dayOfWeek,
                  orElse: () => WeeklyRoutine(
                    dayOfWeek: dayOfWeek,
                    category: '기타',
                    title: '',
                    targetMinutes: 30,
                  ),
                );

                final hasRoutine = routine.title.isNotEmpty;
                final isCompleted = routine.isCompleted;

                Color borderColor = isToday
                    ? Colors.cyanAccent.withOpacity(0.5)
                    : Colors.white.withOpacity(0.06);
                Color bgColor = isToday
                    ? Colors.cyanAccent.withOpacity(0.03)
                    : Colors.white.withOpacity(0.01);

                if (isCompleted) {
                  borderColor = Colors.greenAccent.withOpacity(0.4);
                  bgColor = Colors.greenAccent.withOpacity(0.04);
                }

                return GestureDetector(
                  onTap: () => _showRoutineEditDialog(routine),
                  child: Container(
                    width: 105,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: borderColor,
                        width: isToday || isCompleted ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${dayShortNames[index]}요일',
                              style: TextStyle(
                                color: isToday ? Colors.cyanAccent : Colors.grey.shade400,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (isToday)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.cyanAccent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  '오늘',
                                  style: TextStyle(
                                    color: Colors.cyanAccent,
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const Spacer(),
                        if (isCompleted) ...[
                          const Center(
                            child: Text(
                              '💎 완주',
                              style: TextStyle(
                                color: Colors.greenAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            routine.title,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 10,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ] else if (hasRoutine) ...[
                          Center(
                            child: Text(
                              categoryEmojis[routine.category] ?? '⚙️',
                              style: const TextStyle(fontSize: 20),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            routine.title,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${routine.targetMinutes}분',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 9,
                            ),
                          ),
                        ] else ...[
                          const Center(
                            child: Icon(
                              Icons.add_circle_outline_rounded,
                              color: Colors.white30,
                              size: 18,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '휴식 🛌',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white30,
                              fontSize: 9.5,
                            ),
                          ),
                        ],
                        const Spacer(),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showRoutineEditDialog(WeeklyRoutine routine) {
    String selectedCategory = routine.category;
    final titleController = TextEditingController(text: routine.title);
    int targetMinutes = routine.targetMinutes;

    final List<String> categories = ['개발', '공부', '독서', '디자인', '운동', '러닝', '기타'];
    final Map<String, String> categoryEmojis = {
      '개발': '💻',
      '공부': '📝',
      '독서': '📖',
      '디자인': '🎨',
      '운동': '🏃',
      '러닝': '👟',
      '기타': '⚙️',
    };

    final dayNames = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
    final dayName = dayNames[routine.dayOfWeek - 1];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF16162A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: Colors.white.withOpacity(0.12), width: 1.5),
              ),
              title: Row(
                children: [
                  const Icon(Icons.edit_calendar_rounded, color: Colors.purpleAccent),
                  const SizedBox(width: 8),
                  Text(
                    '$dayName 루틴 설정 📅',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('집중 카테고리', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F0F1A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          dropdownColor: const Color(0xFF16162A),
                          value: selectedCategory,
                          items: categories.map((cat) {
                            return DropdownMenuItem<String>(
                              value: cat,
                              child: Text(
                                '${categoryEmojis[cat]} $cat',
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() {
                                selectedCategory = val;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('목표 루틴명', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleController,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: '예: 알고리즘 2문제 풀기, 러닝 5km',
                        hintStyle: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                        filled: true,
                        fillColor: const Color(0xFF0F0F1A),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('목표 집중 시간', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                        Text(
                          '$targetMinutes분',
                          style: const TextStyle(color: Colors.cyanAccent, fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.cyanAccent,
                        inactiveTrackColor: Colors.white.withOpacity(0.08),
                        thumbColor: Colors.cyanAccent,
                        trackHeight: 3.0,
                      ),
                      child: Slider(
                        value: targetMinutes.toDouble(),
                        min: 10.0,
                        max: 180.0,
                        divisions: 34, // 5분 단위
                        onChanged: (val) {
                          setModalState(() {
                            targetMinutes = val.toInt();
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                if (routine.title.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      final uid = model.getUserUid();
                      final routineBox = await Hive.openBox('weekly_routines_$uid');
                      await routineBox.delete(routine.dayOfWeek);
                      Navigator.pop(context);
                      await _loadWeeklyRoutines();
                      if (mounted) {
                        AppToast.show(context, '루틴이 삭제되었습니다.',
                            type: AppToastType.success);
                      }
                    },
                    child: const Text('삭제', style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('취소', style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyanAccent.withOpacity(0.1),
                    foregroundColor: Colors.cyanAccent,
                    side: const BorderSide(color: Colors.cyanAccent, width: 0.8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty) {
                      AppToast.show(context, '목표 루틴명을 입력해 주세요.',
                          type: AppToastType.error);
                      return;
                    }
                    final uid = model.getUserUid();
                    final routineBox = await Hive.openBox('weekly_routines_$uid');
                    final newRoutine = WeeklyRoutine(
                      dayOfWeek: routine.dayOfWeek,
                      category: selectedCategory,
                      title: title,
                      targetMinutes: targetMinutes,
                      isCompleted: routine.isCompleted,
                      lastUpdatedDate: routine.lastUpdatedDate,
                    );
                    await routineBox.put(routine.dayOfWeek, newRoutine.toMap());
                    Navigator.pop(context);
                    await _loadWeeklyRoutines();
                  },
                  child: const Text('저장', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

