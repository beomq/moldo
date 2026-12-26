import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/core/utils/duration_formatter.dart';
import 'package:moldo/data/model/study_data.dart';
import 'package:moldo/timer/timer_engine.dart';

/// 이번 주와 이번 달 합계, 그리고 몰두가 길수록 진한 한 달 달력.
class FocusCalendar extends StatefulWidget {
  const FocusCalendar({
    super.key,
    required this.records,
    required this.today,
  });

  /// 지난 기록 목록과 같은 기록이라 합계가 서로 어긋나지 않는다.
  final List<StudyData> records;
  final DateTime today;

  @override
  State<FocusCalendar> createState() => _FocusCalendarState();
}

class _FocusCalendarState extends State<FocusCalendar> {
  late DateTime _month = DateTime(widget.today.year, widget.today.month);

  void _move(int months) {
    setState(() => _month = DateTime(_month.year, _month.month + months));
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final localizations = MaterialLocalizations.of(context);
    final today = DateUtils.dateOnly(widget.today);
    final focused = <DateTime, Duration>{};
    for (final record in widget.records) {
      final day = DateUtils.dateOnly(DateTime.parse(record.date));
      final duration = tryParseStudyDuration(record.totalStudyTime) ??
          TimerEngine.stringToDuration(record.totalStudyTime);
      focused[day] = (focused[day] ?? Duration.zero) + duration;
    }

    var week = Duration.zero;
    for (var i = 0; i < DateTime.daysPerWeek; i++) {
      week += focused[DateTime(
              today.year, today.month, today.day - today.weekday + 1 + i)] ??
          Duration.zero;
    }
    var month = Duration.zero;
    for (final entry in focused.entries) {
      if (DateUtils.isSameMonth(entry.key, today)) month += entry.value;
    }

    // 달력은 월요일부터 시작한다.
    final blanks = _month.weekday - DateTime.monday;
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final cells = <Widget>[
      for (var i = 0; i < blanks; i++) const SizedBox(),
      for (var day = 1; day <= days; day++)
        _buildDay(DateTime(_month.year, _month.month, day), today, focused, c),
    ];
    while (cells.length % DateTime.daysPerWeek != 0) {
      cells.add(const SizedBox());
    }
    final weekdays = localizations.narrowWeekdays;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildSum('main.calendar_week'.tr(), week, c)),
              const SizedBox(width: 8),
              Expanded(child: _buildSum('main.calendar_month'.tr(), month, c)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              tooltip: localizations.previousMonthTooltip,
              icon: Icon(Icons.chevron_left, color: c.heading),
              onPressed: () => _move(-1),
            ),
            Expanded(
              child: Text(
                localizations.formatMonthYear(_month),
                textAlign: TextAlign.center,
                style: SegaTextStyles.caption
                    .copyWith(color: c.heading, fontSize: 18),
              ),
            ),
            // 이번 달 뒤로는 넘기지 않는다. 자리는 남겨 제목이 움직이지 않는다.
            Visibility(
              visible: _month.isBefore(DateTime(today.year, today.month)),
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: IconButton(
                tooltip: localizations.nextMonthTooltip,
                icon: Icon(Icons.chevron_right, color: c.heading),
                onPressed: () => _move(1),
              ),
            ),
          ],
        ),
        Row(
          children: [
            for (var i = 0; i < DateTime.daysPerWeek; i++)
              Expanded(
                child: Text(
                  weekdays[(i + DateTime.monday) % DateTime.daysPerWeek],
                  textAlign: TextAlign.center,
                  style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
                ),
              ),
          ],
        ),
        for (var row = 0; row < cells.length; row += DateTime.daysPerWeek)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                for (final cell
                    in cells.sublist(row, row + DateTime.daysPerWeek))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: cell,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  String _hoursAndMinutes(Duration value) =>
      '${value.inHours}${'common.hour'.tr()} '
      '${value.inMinutes % 60}${'common.minute'.tr()}';

  Widget _buildSum(String label, Duration value, SegaColorTokens c) {
    // 어두운 테마에서 글자색을 면에 쓰면 화면에서 가장 밝은 상자가 된다.
    final dark = c.brightness == Brightness.dark;
    final ink = dark ? c.heading : c.neutralPrimary;
    return ColoredBox(
      color: dark ? c.neutralPrimaryStrong : c.heading,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: SegaTextStyles.caption.copyWith(color: ink),
            ),
            const SizedBox(height: 4),
            Text(
              _hoursAndMinutes(value),
              style: SegaTextStyles.bodySmall.copyWith(
                color: ink,
                fontSize: 24,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDay(
    DateTime day,
    DateTime today,
    Map<DateTime, Duration> focused,
    SegaColorTokens c,
  ) {
    final future = day.isAfter(today);
    final value = focused[day] ?? Duration.zero;
    // 0은 빈 날, 그 뒤로는 한 시간마다 한 단계씩이고 3시간부터는 가장 진하다.
    final level =
        value == Duration.zero ? 0 : (value.inHours + 1).clamp(1, 4).toInt();
    final dark = c.brightness == Brightness.dark;
    // 어두운 바탕에서는 밝을수록 진하게 보이므로 밝기 간격을 벌린다.
    Color tone(double amount) =>
        Color.lerp(c.neutralPrimary, c.brandMedium, amount)!;
    final shades = dark
        ? [
            tone(0.4),
            tone(0.7),
            c.brandMedium,
            Color.lerp(c.brandMedium, c.heading, 0.55)!,
          ]
        : [c.brandSofter, c.brandSoft, c.brand, c.brandStrong];
    final fill = future
        ? null
        : level > 0
            ? shades[level - 1]
            : dark
                ? c.neutralPrimaryStrong
                : c.neutralPrimaryMedium;
    final text = future
        ? c.bodySubtle.withValues(alpha: 0.5)
        : level < 3
            ? c.heading
            : dark
                ? c.neutralPrimary
                : Colors.white;

    Widget number = Text(
      '${day.day}',
      style: SegaTextStyles.caption.copyWith(color: text),
    );
    // 어두운 테마의 가장 밝은 칸에서도 오늘이 보이도록 테두리 안에 어두운 선을 둔다.
    if (dark && day == today) {
      number = Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 38),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: c.neutralPrimary, width: 2),
        ),
        child: number,
      );
    }

    return Semantics(
      label: future
          ? null
          : '${MaterialLocalizations.of(context).formatShortMonthDay(day)}, '
              '${_hoursAndMinutes(value)}',
      child: Container(
        key: ValueKey('focus_day_${DateFormat('yyyy-MM-dd').format(day)}'),
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          border: day == today ? Border.all(color: c.heading, width: 3) : null,
        ),
        child: number,
      ),
    );
  }
}
