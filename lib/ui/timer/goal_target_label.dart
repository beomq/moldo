import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/utils/duration_formatter.dart';

/// 목표 시간 자리에 보일 글. 목표가 없는 모임은 '자유 집중'이다.
String goalTargetLabel(int targetSeconds) => targetSeconds > 0
    ? formatDurationShort(targetSeconds)
    : 'session_start.free_focus'.tr();
