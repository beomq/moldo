import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/timer/session_choice.dart';
import 'package:moldo/ui/social/sample_labels.dart';

String goalTitle(SessionGoal goal) => switch (goal.type) {
      SessionGoalType.defaultGoal => 'session_start.default_goal'.tr(),
      SessionGoalType.direct => 'session_start.direct_goal'.tr(),
      SessionGoalType.weeklyPlan => goal.title,
      SessionGoalType.group => sampleLabel(goal.groupId ?? '', goal.title),
    };

/// 목표 시간 자리에 보일 글. 목표가 없는 모임은 '자유 집중'이다.
String goalTargetLabel(int targetSeconds) => targetSeconds > 0
    ? focusDurationLabel(targetSeconds)
    : 'session_start.free_focus'.tr();

String focusDurationLabel(int seconds) => formatDurationShort(
      seconds,
      hour: 'common.hour'.tr(),
      minute: 'common.minute'.tr(),
      second: 'common.second'.tr(),
    );
