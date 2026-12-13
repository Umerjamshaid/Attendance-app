import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/app_icons.dart';

Future<DateTime?> showHistoryCalendar(
  BuildContext context, {
  required DateTime today,
  required Set<DateTime> recordedDays,
  required DateTime? selectedDay,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 420),
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => _HistoryCalendar(
      today: today,
      recordedDays: Set.unmodifiable(recordedDays),
      selectedDay: selectedDay,
    ),
  );
}

class _HistoryCalendar extends StatefulWidget {
  const _HistoryCalendar({
    required this.today,
    required this.recordedDays,
    required this.selectedDay,
  });

  final DateTime today;
  final Set<DateTime> recordedDays;
  final DateTime? selectedDay;

  @override
  State<_HistoryCalendar> createState() => _HistoryCalendarState();
}

class _HistoryCalendarState extends State<_HistoryCalendar> {
  late DateTime _month;
  late final DateTime _firstMonth;
  late final DateTime _lastMonth;

  static DateTime _monthOf(DateTime day) => DateTime.utc(day.year, day.month);

  @override
  void initState() {
    super.initState();
    final todayMonth = _monthOf(widget.today);
    var first = todayMonth;
    var last = todayMonth;
    for (final day in widget.recordedDays) {
      final month = _monthOf(day);
      if (month.isBefore(first)) first = month;
      if (month.isAfter(last)) last = month;
    }
    _firstMonth = first;
    _lastMonth = last;
    _month = _monthOf(widget.selectedDay ?? widget.today);
  }

  void _step(int direction) {
    setState(() {
      _month = DateTime.utc(_month.year, _month.month + direction);
    });
  }

  void _select(DateTime day) {
    HapticFeedback.selectionClick();
    Navigator.pop(context, day);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final firstWeekday = local.firstDayOfWeekIndex;
    final leading = (_month.weekday % 7 - firstWeekday) % 7;
    final hasRecords = widget.recordedDays.any(
      (day) => _monthOf(day) == _month,
    );
    final numberStyle = theme.textTheme.bodyMedium!;
    final numberSize = MediaQuery.textScalerOf(context)
        .scale(numberStyle.fontSize!);
    final tileHeight = (numberSize * (numberStyle.height ?? 1.4) + 12).clamp(
      44.0,
      double.infinity,
    );

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Leave seven 44 dp tap targets on a 320 dp phone.
          final gutter = ((constraints.maxWidth - 7 * 44) / 2).clamp(4.0, 16.0);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text('Calendar', style: theme.textTheme.titleLarge),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    IconButton(
                      tooltip: local.previousMonthTooltip,
                      onPressed: _month.isAfter(_firstMonth)
                          ? () => _step(-1)
                          : null,
                      icon: Icon(
                        rtl ? AppIcons.chevronRight : AppIcons.chevronLeft,
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          local.formatMonthYear(_month),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: local.nextMonthTooltip,
                      onPressed: _month.isBefore(_lastMonth)
                          ? () => _step(1)
                          : null,
                      icon: Icon(
                        rtl ? AppIcons.chevronLeft : AppIcons.chevronRight,
                      ),
                    ),
                  ],
                ),
                ExcludeSemantics(
                  child: Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              local.narrowWeekdays[(firstWeekday + i) % 7],
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                for (var week = 0; week < 6; week++)
                  Row(
                    children: [
                      for (var weekday = 0; weekday < 7; weekday++)
                        Expanded(
                          child: _dayCell(
                            week * 7 + weekday - leading + 1,
                            tileHeight,
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 8),
                if (hasRecords)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _RecordDot(color: colors.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Recorded day',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    'No records this month',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _dayCell(int number, double height) {
    final day = DateTime.utc(_month.year, _month.month, number);
    return _CalendarDay(
      key: ValueKey(day),
      day: day,
      height: height,
      adjacentMonth: day.month != _month.month,
      today: day == widget.today,
      selected: day == widget.selectedDay,
      onTap: day.month == _month.month && widget.recordedDays.contains(day)
          ? () => _select(day)
          : null,
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    super.key,
    required this.day,
    required this.height,
    required this.adjacentMonth,
    required this.today,
    required this.selected,
    required this.onTap,
  });

  final DateTime day;
  final double height;
  final bool adjacentMonth;
  final bool today;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final local = MaterialLocalizations.of(context);
    final recorded = onTap != null;
    final foreground = selected
        ? colors.onPrimary
        : recorded
        ? colors.onSurface
        : colors.onSurfaceVariant;
    final label = [
      local.formatFullDate(day),
      if (today) 'Today',
      if (recorded) 'Recorded' else 'No record',
    ].join(', ');

    final tile = SizedBox(
      height: height + 8,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Center(
          child: Ink(
            width: 40,
            height: height,
            decoration: BoxDecoration(
              color: selected && !adjacentMonth ? colors.primary : null,
              border: today && !selected && !adjacentMonth
                  ? Border.all(color: colors.outline)
                  : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    local.formatDecimal(day.day),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: adjacentMonth
                          ? colors.onSurfaceVariant.withValues(alpha: .64)
                          : foreground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                SizedBox(
                  height: 5,
                  child: recorded
                      ? _RecordDot(
                          color: selected ? colors.onPrimary : colors.primary,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (adjacentMonth) return ExcludeSemantics(child: tile);
    return Semantics(
      label: label,
      button: recorded,
      selected: selected,
      enabled: recorded,
      onTap: onTap,
      child: ExcludeSemantics(child: tile),
    );
  }
}

class _RecordDot extends StatelessWidget {
  const _RecordDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 5,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}
