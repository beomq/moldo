import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/data/model/weekly_routine.dart';
import 'package:moldo/ui/my_page/my_page_view_model.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/ui/settings/settings_screen.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/core/constants.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/garden/garden_engine.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/ui/my_page/widget/avatar_preview.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_text_field.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';
import 'package:moldo/timer/personal_goal_store.dart';
import 'package:moldo/timer/session_history.dart';

class MyPageScreen extends StatefulWidget {
  const MyPageScreen({
    super.key,
    this.isActive = true,
  });

  final bool isActive;

  @override
  State<MyPageScreen> createState() => _MyPageScreenState();
}

class _MyPageScreenState extends State<MyPageScreen> {
  final model = MyPageViewModel();
  ValueNotifier<Box<StudyData>?> studyDataNotifier =
      ValueNotifier<Box<StudyData>?>(null);
  int userTargetGoal = PersonalGoalStore.defaultSeconds;
  int currentStreak = 0;
  int gardenExp = 0;
  int gardenLevel = 1;
  String _nickname = '몰두 사용자';
  Map<AvatarDecorationSlot, String> _equippedAvatar = const {};
  final AvatarShopRepository _avatarShopRepository = AvatarShopRepository();
  List<WeeklyRoutine> _weeklyRoutines = [];
  Box<dynamic>? _settingsBox;
  int _refreshGeneration = 0;

  @override
  void initState() {
    super.initState();
    _initHive();
  }

  @override
  void didUpdateWidget(covariant MyPageScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _initHive();
    }
  }

  Future<void> _initHive() async {
    final generation = ++_refreshGeneration;
    var box = await Hive.openBox<StudyData>(model.getUserUid());
    if (!mounted || generation != _refreshGeneration) return;
    studyDataNotifier.value = box;

    final settingsBox = await Hive.openBox('settings_${model.getUserUid()}');
    if (!mounted || generation != _refreshGeneration) return;
    _settingsBox = settingsBox;
    gardenExp = settingsBox.get('garden_exp', defaultValue: 0) as int;
    gardenLevel = settingsBox.get('garden_level', defaultValue: 1) as int;
    _nickname = settingsBox.get(
      'nickname',
      defaultValue: model.getNickname(),
    ) as String;
    _equippedAvatar = _avatarShopRepository.readEquipped(settingsBox);

    final loadedUserTargetGoal = await model.getUserTargetGoal();
    final loadedCurrentStreak = await model.getCurrentStreak();
    if (!mounted || generation != _refreshGeneration) return;
    userTargetGoal = loadedUserTargetGoal;
    currentStreak = loadedCurrentStreak;
    await _loadWeeklyRoutines(generation);

    // [NEW] 1회성 로컬 데이터 -> 서버 동기화 마이그레이션 구동 (SSOT)
    try {
      final user = currentFirebaseUser;
      if (isFirebaseInitialized && user != null) {
        final socialService = FirebaseSocialService();
        final localGems = settingsBox.get('moldo_gems', defaultValue: 0) as int;
        final localExp = settingsBox.get('garden_exp', defaultValue: 0) as int;
        final localLevel =
            settingsBox.get('garden_level', defaultValue: 1) as int;
        final localStreak = currentStreak;
        final localLastSuccess =
            settingsBox.get('last_success_date', defaultValue: '') as String;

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

    if (!mounted || generation != _refreshGeneration) return;
    setState(() {});
  }

  Future<void> _loadWeeklyRoutines([int? generation]) async {
    final uid = model.getUserUid();
    final routineBox = await Hive.openBox('weekly_routines_$uid');
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    List<WeeklyRoutine> temp = [];
    for (int i = 1; i <= 7; i++) {
      final data = routineBox.get(i);
      if (data != null) {
        var routine = WeeklyRoutine.fromMap(Map<String, dynamic>.from(data));
        // 마지막 완료 날짜가 오늘과 다류면 완료 상태를 false로 자동 리셋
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
    if (!mounted || (generation != null && generation != _refreshGeneration)) {
      return;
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

  List<SettledSessionSummary> _getSettledSessions() {
    final box = _settingsBox;
    if (box == null) return const [];
    final summaries = <SettledSessionSummary>[];
    for (final key in box.keys.whereType<String>()) {
      if (!key.startsWith(SettledSessionSummary.keyPrefix)) continue;
      final raw = box.get(key);
      if (raw is! Map) continue;
      try {
        summaries.add(
          SettledSessionSummary.fromMap(
            key.substring(SettledSessionSummary.keyPrefix.length),
            raw,
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return sortSettledSessionSummaries(summaries);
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
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);

    return ValueListenableBuilder<Box<StudyData>?>(
      valueListenable: studyDataNotifier,
      builder: (context, box, child) {
        if (box == null) {
          return Scaffold(
            backgroundColor: c.dark,
            body: Center(
              child: CircularProgressIndicator(color: c.brand),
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
        final settledSessions = _getSettledSessions();
        final analysis = model.getGoldilocksAnalysis(allData);
        final roadmap = GardenEngine.getProgressRoadmap(
          currentLevel: gardenLevel,
          currentExp: gardenExp,
          targetGoalMinutes: userTargetGoal ~/ 60,
          currentStreak: currentStreak,
        );

        return Scaffold(
          backgroundColor: c.dark,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 상단 프로필 및 타이틀
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [c.brand, c.secondaryBrand],
                            ),
                          ),
                          child: StoneAvatar(
                            level: gardenLevel,
                            equipped: _equippedAvatar,
                            size: 56,
                            backgroundColor: c.neutralPrimaryStrong,
                            semanticLabel: '$_nickname 원석 캐릭터',
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '$_nickname${'main.title_suffix'.tr()}',
                                      style: SegaTextStyles.pixelH4.copyWith(
                                        color: c.heading,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey('edit_nickname_button'),
                                    tooltip: '닉네임 수정',
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      Icons.edit_outlined,
                                      color: c.bodySubtle,
                                      size: 18,
                                    ),
                                    onPressed: () =>
                                        _showNicknameDialog(context),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'main.main_subtitle'.tr(),
                                style: SegaTextStyles.caption.copyWith(
                                  color: c.bodySubtle,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.settings_outlined,
                              color: c.body, size: 24),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const SettingsScreen()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 핵심 지표 요약 카드
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: SegaCard(
                      backgroundColor: c.neutralPrimaryMedium,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildStatColumn(
                            Icons.timer_outlined,
                            totalStudy.inHours > 0
                                ? 'main.hours_minutes_unit'.tr(args: [
                                    totalStudy.inHours.toString(),
                                    (totalStudy.inMinutes % 60).toString()
                                  ])
                                : 'main.minutes_unit'.tr(
                                    args: [totalStudy.inMinutes.toString()]),
                            'main.total_focus'.tr(),
                            c,
                          ),
                          _buildStatColumn(
                            Icons.offline_bolt_outlined,
                            totalAchievement.isNaN
                                ? '0%'
                                : '${totalAchievement.toStringAsFixed(1)}%',
                            'main.avg_achievement'.tr(),
                            c,
                          ),
                          _buildStatColumn(
                            Icons.calendar_today_outlined,
                            '${allData.length}${'main.days_unit'.tr()}',
                            'main.accumulated_days'.tr(),
                            c,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildRoadmapSection(allData, roadmap, c),
                  const SizedBox(height: 24),
                  _buildStampBoard(allData, roadmap, c),
                  const SizedBox(height: 24),
                  _buildWeeklyRoutineSection(c),
                  const SizedBox(height: 24),

                  // fl_chart 기반 학습 성과 및 집중 이모티 차트
                  if (recentData.isNotEmpty) ...[
                    Container(
                      color: c.dark,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SegaCard(
                        backgroundColor: c.neutralPrimaryMedium,
                        border: Border.all(color: c.borderPurple, width: 1),
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'main.focus_trend'.tr(),
                              style: SegaTextStyles.caption.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              height: 240,
                              child: BarChart(
                                BarChartData(
                                  alignment: BarChartAlignment.spaceAround,
                                  maxY: recentData
                                          .map((e) => model
                                              .stringToDuration(
                                                  e.totalStudyTime)
                                              .inMinutes
                                              .toDouble())
                                          .reduce((a, b) => a > b ? a : b) +
                                      15,
                                  barTouchData: BarTouchData(
                                    touchTooltipData: BarTouchTooltipData(
                                      tooltipBgColor: c.brand,
                                      getTooltipItem:
                                          (group, groupIndex, rod, rodIndex) {
                                        final item =
                                            recentData[group.x.toInt()];
                                        final min = rod.toY.toInt();
                                        final emoji =
                                            _getEmojiForScore(item.focusScore);
                                        return BarTooltipItem(
                                          'main.trend_tooltip'.tr(
                                              args: [emoji, min.toString()]),
                                          SegaTextStyles.caption.copyWith(
                                            color: c.heading,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  titlesData: FlTitlesData(
                                    show: true,
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        getTitlesWidget:
                                            (double value, TitleMeta meta) {
                                          int index = value.toInt();
                                          if (index < 0 ||
                                              index >= recentData.length) {
                                            return const SizedBox();
                                          }
                                          final item = recentData[index];
                                          final dateParts =
                                              item.date.split('-');
                                          final dateLabel = dateParts.length > 2
                                              ? '${dateParts[1]}/${dateParts[2]}'
                                              : item.date;
                                          return SideTitleWidget(
                                            axisSide: meta.axisSide,
                                            child: Text(
                                              dateLabel,
                                              style: SegaTextStyles.caption
                                                  .copyWith(
                                                      color: c.bodySubtle),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    leftTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: 30,
                                        getTitlesWidget:
                                            (double value, TitleMeta meta) {
                                          return Text(
                                            '${value.toInt()}m',
                                            style: SegaTextStyles.caption
                                                .copyWith(color: c.bodySubtle),
                                          );
                                        },
                                      ),
                                    ),
                                    topTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false)),
                                    rightTitles: const AxisTitles(
                                        sideTitles:
                                            SideTitles(showTitles: false)),
                                  ),
                                  gridData: FlGridData(
                                    show: true,
                                    drawVerticalLine: false,
                                    getDrawingHorizontalLine: (value) => FlLine(
                                      color: c.borderDefault
                                          .withValues(alpha: 0.1),
                                      strokeWidth: 1,
                                    ),
                                  ),
                                  borderData: FlBorderData(show: false),
                                  barGroups:
                                      List.generate(recentData.length, (index) {
                                    final item = recentData[index];
                                    final studyMin = model
                                        .stringToDuration(item.totalStudyTime)
                                        .inMinutes
                                        .toDouble();
                                    return BarChartGroupData(
                                      x: index,
                                      barRods: [
                                        BarChartRodData(
                                          toY: studyMin,
                                          gradient: LinearGradient(
                                            colors: [c.brand, c.secondaryBrand],
                                            begin: Alignment.bottomCenter,
                                            end: Alignment.topCenter,
                                          ),
                                          width: 14,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                  top: Radius.circular(6)),
                                        )
                                      ],
                                    );
                                  }),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // 골디락스 집중-휴식 비율 AI 피드백 패널
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: SegaCard(
                      backgroundColor: c.neutralPrimaryMedium,
                      border: Border.all(color: c.borderPurple, width: 1),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'main.goldilocks_analysis'.tr(),
                            style: SegaTextStyles.caption.copyWith(
                              color: c.heading,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (analysis['hasEnoughData'])
                            Row(
                              children: [
                                Icon(Icons.auto_awesome,
                                    color: c.fgCyan, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'main.goldilocks_has_data_title'.tr(args: [
                                    analysis['ratioPercent'].toString()
                                  ]),
                                  style: SegaTextStyles.caption.copyWith(
                                    color: c.fgCyan,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            )
                          else
                            Row(
                              children: [
                                Icon(Icons.info_outline,
                                    color: c.bodySubtle, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'main.goldilocks_no_data_title'.tr(),
                                  style: SegaTextStyles.caption
                                      .copyWith(color: c.bodySubtle),
                                ),
                              ],
                            ),
                          const SizedBox(height: 12),
                          Text(
                            analysis['hasEnoughData']
                                ? 'main.goldilocks_success_msg'.tr(args: [
                                    analysis['avgStudyMinutes'].toString(),
                                    analysis['avgBreakMinutes'].toString(),
                                    (analysis['avgBreakMinutes'] /
                                            analysis['avgStudyMinutes'])
                                        .toStringAsFixed(2)
                                  ])
                                : (analysis['message'] as String).tr(),
                            style: SegaTextStyles.bodySmall.copyWith(
                              color: c.body,
                              height: 1.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (settledSessions.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: SegaCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '정산된 몰두',
                              style: SegaTextStyles.caption.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final summary in settledSessions.take(20))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: SegaCard(
                                  backgroundColor: c.neutralPrimaryStrong,
                                  border: const Border(),
                                  shadow: false,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        '${model.formatDate(summary.rewardDay)} · ${model.formatDuration(summary.focused)}',
                                        style:
                                            SegaTextStyles.bodySmall.copyWith(
                                          color: c.heading,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        summary.goalLabels.isEmpty
                                            ? '개인 몰두'
                                            : summary.goalLabels.join(' · '),
                                        style: SegaTextStyles.caption.copyWith(
                                          color: c.body,
                                        ),
                                      ),
                                      if (summary.groupLabels.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          '모임 · ${summary.groupLabels.join(' · ')}',
                                          style:
                                              SegaTextStyles.caption.copyWith(
                                            color: c.brand,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // 지난 기록 상세
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: SegaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'main.timeline'.tr(),
                            style: SegaTextStyles.caption.copyWith(
                              color: c.heading,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (allData.isEmpty)
                            Center(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 40.0),
                                child: Text(
                                  'main.no_data'.tr(),
                                  style: SegaTextStyles.caption
                                      .copyWith(color: c.bodySubtle),
                                ),
                              ),
                            )
                          else
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: allData.length,
                              itemBuilder: (context, index) {
                                final reversedIndex =
                                    allData.length - 1 - index;
                                final studyData = allData[reversedIndex];

                                final targetedDuration = model.stringToDuration(
                                    studyData.targetedStudyTime);
                                final totalDuration = model
                                    .stringToDuration(studyData.totalStudyTime);
                                final double achievementRate =
                                    targetedDuration.inSeconds > 0
                                        ? totalDuration.inSeconds /
                                            targetedDuration.inSeconds *
                                            100
                                        : 0.0;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: SegaCard(
                                    backgroundColor: c.neutralPrimaryStrong,
                                    border: const Border(),
                                    shadow: false,
                                    padding: EdgeInsets.zero,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.zero,
                                      child: Dismissible(
                                        key: Key(studyData.date +
                                            reversedIndex.toString()),
                                        onDismissed: (direction) {
                                          model
                                              .deleteItemAtIndex(reversedIndex);
                                          studyDataNotifier.value =
                                              studyDataNotifier.value;
                                          AppToast.show(context,
                                              'main.delete_success'.tr(),
                                              type: AppToastType.success);
                                        },
                                        background: Container(
                                          alignment: Alignment.centerRight,
                                          padding: const EdgeInsets.only(
                                              right: 20.0),
                                          color:
                                              c.danger.withValues(alpha: 0.8),
                                          child: Icon(Icons.delete_sweep,
                                              color: c.heading, size: 28),
                                        ),
                                        child: Theme(
                                          data: Theme.of(context).copyWith(
                                            dividerColor: Colors.transparent,
                                            unselectedWidgetColor: c.heading,
                                          ),
                                          child: ExpansionTile(
                                            iconColor: c.brand,
                                            collapsedIconColor: c.bodySubtle,
                                            title: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  model.formatDate(
                                                      studyData.date),
                                                  style: SegaTextStyles.caption
                                                      .copyWith(
                                                    fontWeight: FontWeight.bold,
                                                    color: c.heading,
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8,
                                                      vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: c.neutralPrimarySoft,
                                                    borderRadius:
                                                        BorderRadius.zero,
                                                    border: Border.all(
                                                        color: c.borderBrand),
                                                  ),
                                                  child: Text(
                                                    '${'main.focus_score'.tr()}: ${_getEmojiForScore(studyData.focusScore)}',
                                                    style: SegaTextStyles
                                                        .caption
                                                        .copyWith(
                                                      color: c.fgCyan,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            subtitle: Text(
                                              '${'main.achievement_rate'.tr()}: ${achievementRate.toStringAsFixed(1)}% | ${'main.focus_title'.tr()}: ${model.formatTime(studyData.totalStudyTime)}',
                                              style: SegaTextStyles.caption
                                                  .copyWith(
                                                      color: c.bodySubtle),
                                            ),
                                            children: [
                                              Divider(
                                                  color: c.borderDefault
                                                      .withValues(alpha: 0.2),
                                                  height: 1),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 12),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    _buildDetailRow(
                                                        'main.detail_target'
                                                            .tr(),
                                                        model.formatTime(studyData
                                                            .targetedStudyTime),
                                                        c),
                                                    _buildDetailRow(
                                                        'main.detail_actual'
                                                            .tr(),
                                                        model.formatTime(
                                                            studyData
                                                                .totalStudyTime),
                                                        c),
                                                    _buildDetailRow(
                                                        'main.detail_break'
                                                            .tr(),
                                                        model.formatTime(
                                                            studyData
                                                                .totalBreakTime),
                                                        c),
                                                    const SizedBox(height: 8),
                                                    Text(
                                                      'main.detail_lap'.tr(),
                                                      style: SegaTextStyles
                                                          .caption
                                                          .copyWith(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: c.bodySubtle,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    ...List<Widget>.generate(
                                                      studyData
                                                              .studyAndBreakTime
                                                              .length ~/
                                                          2,
                                                      (int subIndex) {
                                                        Duration studyDuration =
                                                            studyData
                                                                    .studyAndBreakTime[
                                                                subIndex * 2];
                                                        Duration breakDuration =
                                                            studyData
                                                                    .studyAndBreakTime[
                                                                subIndex * 2 +
                                                                    1];
                                                        return Container(
                                                          margin:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 4),
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      10,
                                                                  vertical: 8),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: c
                                                                .neutralPrimarySoft,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .zero,
                                                            border: Border.all(
                                                                color: c
                                                                    .borderDefault
                                                                    .withValues(
                                                                        alpha:
                                                                            0.1)),
                                                          ),
                                                          child: Text(
                                                            context.locale
                                                                        .languageCode ==
                                                                    'ko'
                                                                ? '${subIndex + 1}${'main.lap_format'.tr()}${model.formatDuration(studyDuration)}${'main.lap_break'.tr()}${model.formatDuration(breakDuration)}'
                                                                : '${'main.lap_format'.tr()}${subIndex + 1}${'\tFocus: '}${model.formatDuration(studyDuration)}${'\tBreak: '}${model.formatDuration(breakDuration)}',
                                                            style:
                                                                SegaTextStyles
                                                                    .caption
                                                                    .copyWith(
                                                              color: c.body,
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
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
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

  Widget _buildStatColumn(
      IconData icon, String value, String label, SegaColorTokens c) {
    return Column(
      children: [
        Icon(icon, color: c.fgCyan, size: 24),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: SegaTextStyles.pixelNumberSmall.copyWith(
              color: c.heading,
            ),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: SegaTextStyles.caption.copyWith(
              color: c.bodySubtle,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String title, String value, SegaColorTokens c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: SegaTextStyles.caption.copyWith(color: c.body)),
          Text(value,
              style: SegaTextStyles.caption
                  .copyWith(color: c.heading, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  void _showNicknameDialog(BuildContext context) {
    final controller = TextEditingController(text: _nickname);
    String? errorText;
    var isSaving = false;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => SegaDialog(
          title: '닉네임 수정',
          body: SegaTextField(
            key: const ValueKey('nickname_field'),
            controller: controller,
            label: '닉네임',
            hint: '1~12자로 입력해 주세요',
            errorText: errorText,
            enabled: !isSaving,
            textInputAction: TextInputAction.done,
          ),
          actions: [
            SegaButton(
              label: '취소',
              variant: SegaButtonVariant.ghost,
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
            ),
            SegaButton(
              key: const ValueKey('save_nickname_button'),
              label: isSaving ? '저장 중' : '저장',
              variant: SegaButtonVariant.brand,
              onPressed: isSaving
                  ? null
                  : () async {
                      final nickname = controller.text.trim();
                      if (nickname.isEmpty || nickname.characters.length > 12) {
                        setDialogState(() {
                          errorText = '닉네임은 1~12자로 입력해 주세요.';
                        });
                        return;
                      }
                      setDialogState(() {
                        isSaving = true;
                        errorText = null;
                      });
                      try {
                        await model.updateNickname(nickname);
                        if (!mounted || !dialogContext.mounted) return;
                        setState(() => _nickname = nickname);
                        Navigator.pop(dialogContext);
                        AppToast.show(
                          this.context,
                          '닉네임이 변경되었습니다.',
                          type: AppToastType.success,
                        );
                      } on Object catch (_) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          isSaving = false;
                          errorText = '저장하지 못했습니다. 다시 시도해 주세요.';
                        });
                      }
                    },
            ),
          ],
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  void _showTargetGoalDialog(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    int tempGoal =
        userTargetGoal.clamp(PersonalGoalStore.minimumSeconds, 14400).toInt();
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SegaDialog(
              title: 'main.setting_goal_title'.tr(),
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'main.setting_goal_desc'.tr(),
                    style: SegaTextStyles.bodySmall.copyWith(color: c.body),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'main.setting_goal_label'.tr(),
                        style: SegaTextStyles.caption.copyWith(
                            color: c.body, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        formatDurationShort(tempGoal),
                        style: SegaTextStyles.body.copyWith(
                          color: c.fgCyan,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: c.fgCyan,
                      inactiveTrackColor: c.neutralPrimarySoft,
                      thumbColor: c.fgCyan,
                      trackHeight: 4.0,
                    ),
                    child: Slider(
                      value: tempGoal.toDouble(),
                      min: PersonalGoalStore.minimumSeconds.toDouble(),
                      max: 14400.0,
                      divisions: 225, // 15분부터 4시간까지 1분 단위
                      onChanged: (val) {
                        setModalState(() {
                          tempGoal = (val / 60).round() * 60;
                        });
                      },
                    ),
                  ),
                ],
              ),
              actions: [
                SegaButton(
                  label: 'main.setting_goal_cancel'.tr(),
                  variant: SegaButtonVariant.ghost,
                  onPressed: () => Navigator.pop(context),
                ),
                SegaButton(
                  label: 'main.setting_goal_done'.tr(),
                  variant: SegaButtonVariant.brand,
                  onPressed: () async {
                    await model.setUserTargetGoal(tempGoal);
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                    _initHive();
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildRoadmapSection(List<StudyData> allData,
      Map<String, dynamic> roadmap, SegaColorTokens c) {
    final int level = roadmap['level'] as int;
    final String levelName = roadmap['levelName'] as String;
    final int currentExp = roadmap['currentExp'] as int;
    final int neededExp = roadmap['neededExp'] as int;

    final progressData =
        GardenEngine.roadmapProgress(level, currentExp, neededExp);
    final double progressPercent = progressData['progressPercent'] as double;
    final int remainingExp = progressData['remainingExp'] as int;
    final String nextLevelKey = progressData['nextLevelKey'] as String;

    String footerText = '';
    if (neededExp == 9999) {
      footerText = 'main.roadmap_max_level_desc'.tr();
    } else {
      footerText = 'main.roadmap_next_level_desc'
          .tr(args: [nextLevelKey.tr(), remainingExp.toString()]);
    }

    return Container(
      color: c.dark,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SegaCard(
        backgroundColor: c.neutralPrimaryMedium,
        border: Border.all(color: c.borderBrand, width: 1),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.diamond_rounded, color: c.orange, size: 18),
                const SizedBox(width: 8),
                Text(
                  'main.roadmap_title'.tr(),
                  style: SegaTextStyles.caption.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _showTargetGoalDialog(context),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.neutralPrimarySoft,
                    ),
                    child: Icon(Icons.edit_rounded, color: c.body, size: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.zero,
                    border: Border.all(color: c.orange),
                  ),
                  child: Text(
                    'Level $level',
                    style: SegaTextStyles.pixelCaption.copyWith(
                      color: c.orange,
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
                      style: SegaTextStyles.caption.copyWith(
                        color: c.heading,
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
                    style: SegaTextStyles.caption.copyWith(
                      color: c.bodySubtle,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  children: [
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: c.neutralPrimarySoft,
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      height: 10,
                      width: constraints.maxWidth * progressPercent,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [c.brandMedium, c.orange],
                        ),
                        borderRadius: BorderRadius.zero,
                        boxShadow: [
                          BoxShadow(
                            color: c.orange.withValues(alpha: 0.3),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Text(
              footerText,
              style: SegaTextStyles.caption.copyWith(
                color: c.bodySubtle,
                height: 1.4,
              ),
            ),
            if (currentStreak > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: c.orange.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: c.orange.withValues(alpha: 0.15)),
                ),
                child: Row(
                  children: [
                    const Text('🔥', style: TextStyle(fontSize: 14)),
                    const SizedBox(width: 8),
                    Text(
                      '${context.locale.languageCode == 'ko' ? '' : '🔥 '}$currentStreak${'main.streak_suffix'.tr()}',
                      style: SegaTextStyles.caption.copyWith(
                        color: c.orange,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    if ((roadmap['bonusDays'] as int) > 0)
                      Text(
                        '${'main.booster_title'.tr()}${roadmap['bonusDays']}${'main.booster_suffix'.tr()}',
                        style: SegaTextStyles.caption.copyWith(
                          color: c.fgWarning,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStampBoard(List<StudyData> allData,
      Map<String, dynamic> currentRoadmap, SegaColorTokens c) {
    final Duration recommended =
        currentRoadmap['recommendedDuration'] as Duration;
    final int recommendedMinutes = recommended.inMinutes;

    List<Map<String, dynamic>> stamps = [];
    DateTime now = DateTime.now();

    for (int i = 6; i >= 0; i--) {
      DateTime date = now.subtract(Duration(days: i));
      String dateStr = model.formatDate(date.toIso8601String().split('T')[0]);

      final dayKeys = [
        'days.mon',
        'days.tue',
        'days.wed',
        'days.thu',
        'days.fri',
        'days.sat',
        'days.sun'
      ];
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
      color: c.dark,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SegaCard(
        backgroundColor: c.neutralPrimaryMedium,
        border: Border.all(color: c.borderPurple, width: 1),
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.workspace_premium_rounded,
                    color: c.orange, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'main.stamp_title'.tr(),
                      style: SegaTextStyles.caption.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${'main.stamp_target_prefix'.tr()}$recommendedMinutes${'main.stamp_target_suffix'.tr()}',
                    style: SegaTextStyles.caption.copyWith(
                      color: c.bodySubtle,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: stamps.map((stamp) {
                Color borderColor = c.borderDefault.withValues(alpha: 0.1);
                Color bgColor = c.neutralPrimarySoft;
                Widget icon =
                    Icon(Icons.circle_outlined, color: c.bodySubtle, size: 16);

                if (stamp['isSuccess']) {
                  borderColor = c.fgCyan;
                  bgColor = c.fgCyan.withValues(alpha: 0.08);
                  icon = const Text('💎', style: TextStyle(fontSize: 18));
                } else if (stamp['hasRecord']) {
                  borderColor = c.purple;
                  bgColor = c.purple.withValues(alpha: 0.08);
                  icon = const Text('🪨', style: TextStyle(fontSize: 18));
                }

                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.zero,
                      border: Border.all(
                          color: borderColor,
                          width:
                              stamp['isSuccess'] || stamp['hasRecord'] ? 2 : 1),
                    ),
                    child: Column(
                      children: [
                        Text(
                          stamp['dayName'],
                          style: SegaTextStyles.caption.copyWith(
                            color: c.bodySubtle,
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
                          style: SegaTextStyles.caption.copyWith(
                            color: c.bodySubtle,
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
      ),
    );
  }

  Widget _buildWeeklyRoutineSection(SegaColorTokens c) {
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
      color: c.dark,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SegaCard(
        backgroundColor: c.neutralPrimaryMedium,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.calendar_month_rounded,
                    color: c.tertiaryBrandStrong, size: 18),
                const SizedBox(width: 8),
                Text(
                  '퇴근 후 주간 플래너 📅',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text(
                  '탭하여 루틴 수정',
                  style: SegaTextStyles.caption.copyWith(
                    color: c.bodySubtle,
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
                      ? c.fgCyan
                      : c.borderDefault.withValues(alpha: 0.1);
                  Color bgColor = isToday
                      ? c.fgCyan.withValues(alpha: 0.03)
                      : c.neutralPrimarySoft;

                  if (isCompleted) {
                    borderColor = c.success;
                    bgColor = c.neutralPrimarySoft;
                  }

                  return GestureDetector(
                    onTap: () => _showRoutineEditDialog(routine),
                    child: Container(
                      width: 105,
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(
                          color: borderColor,
                          width: isToday || isCompleted ? 2 : 1,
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
                                style: SegaTextStyles.caption.copyWith(
                                  color: isToday ? c.fgCyan : c.bodySubtle,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (isToday)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: c.fgCyan.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.zero,
                                  ),
                                  child: Text(
                                    '오늘',
                                    style: SegaTextStyles.caption.copyWith(
                                      color: c.fgCyan,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const Spacer(),
                          if (isCompleted) ...[
                            Center(
                              child: Text(
                                '💎 완주',
                                style: SegaTextStyles.caption.copyWith(
                                  color: c.fgSuccessStrong,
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
                              style: SegaTextStyles.caption.copyWith(
                                color: c.bodySubtle,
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
                              style: SegaTextStyles.caption.copyWith(
                                color: c.heading,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${routine.targetMinutes}분',
                              textAlign: TextAlign.center,
                              style: SegaTextStyles.caption.copyWith(
                                color: c.bodySubtle,
                              ),
                            ),
                          ] else ...[
                            Center(
                              child: Icon(
                                Icons.add_circle_outline_rounded,
                                color: c.heading.withValues(alpha: 0.3),
                                size: 18,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '휴식 🛌',
                              textAlign: TextAlign.center,
                              style: SegaTextStyles.caption.copyWith(
                                color: c.heading.withValues(alpha: 0.3),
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
      ),
    );
  }

  void _showRoutineEditDialog(WeeklyRoutine routine) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    String selectedCategory = routine.category;
    final titleController = TextEditingController(text: routine.title);
    int targetMinutes = routine.targetMinutes < 15 ? 15 : routine.targetMinutes;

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
            return SegaDialog(
              title: '$dayName 루틴 설정 📅',
              body: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('집중 카테고리',
                        style: SegaTextStyles.caption.copyWith(
                            color: c.body, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: c.neutralPrimarySoft,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(
                            color: c.borderDefault.withValues(alpha: 0.5)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          dropdownColor: c.neutralPrimaryMedium,
                          value: selectedCategory,
                          items: categories.map((cat) {
                            return DropdownMenuItem<String>(
                              value: cat,
                              child: Text(
                                '${categoryEmojis[cat]} $cat',
                                style: SegaTextStyles.caption
                                    .copyWith(color: c.heading),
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
                    Text('목표 루틴명',
                        style: SegaTextStyles.caption.copyWith(
                            color: c.body, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    SegaTextField(
                      controller: titleController,
                      hint: '예: 알고리즘 2문제 풀기, 러닝 5km',
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('목표 집중 시간',
                            style: SegaTextStyles.caption.copyWith(
                                color: c.body, fontWeight: FontWeight.bold)),
                        Text(
                          '$targetMinutes분',
                          style: SegaTextStyles.body.copyWith(
                            color: c.fgCyan,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: c.fgCyan,
                        inactiveTrackColor: c.neutralPrimarySoft,
                        thumbColor: c.fgCyan,
                        trackHeight: 3.0,
                      ),
                      child: Slider(
                        value: targetMinutes.toDouble(),
                        min: 15.0,
                        max: 180.0,
                        divisions: 33, // 5분 단위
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
                  SegaButton(
                    label: '삭제',
                    variant: SegaButtonVariant.danger,
                    size: SegaButtonSize.xs,
                    onPressed: () async {
                      final uid = model.getUserUid();
                      final routineBox =
                          await Hive.openBox('weekly_routines_$uid');
                      await routineBox.delete(routine.dayOfWeek);
                      if (context.mounted) {
                        Navigator.pop(context);
                      }
                      await _loadWeeklyRoutines();
                      if (context.mounted) {
                        AppToast.show(context, '루틴이 삭제되었습니다.',
                            type: AppToastType.success);
                      }
                    },
                  ),
                SegaButton(
                  label: '취소',
                  variant: SegaButtonVariant.ghost,
                  size: SegaButtonSize.xs,
                  onPressed: () => Navigator.pop(context),
                ),
                SegaButton(
                  label: '저장',
                  variant: SegaButtonVariant.brand,
                  size: SegaButtonSize.xs,
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty) {
                      AppToast.show(context, '목표 루틴명을 입력해 주세요.',
                          type: AppToastType.error);
                      return;
                    }
                    final uid = model.getUserUid();
                    final routineBox =
                        await Hive.openBox('weekly_routines_$uid');
                    final newRoutine = WeeklyRoutine(
                      dayOfWeek: routine.dayOfWeek,
                      category: selectedCategory,
                      title: title,
                      targetMinutes: targetMinutes,
                      isCompleted: routine.isCompleted,
                      lastUpdatedDate: routine.lastUpdatedDate,
                    );
                    await routineBox.put(routine.dayOfWeek, newRoutine.toMap());
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                    await _loadWeeklyRoutines();
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
