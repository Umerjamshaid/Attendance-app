import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:portal_labs/portal_labs.dart' as portal;

import '../../config/app_theme.dart';
import '../../config/ui_tokens.dart';
import '../../models/attendance_record_model.dart';
import '../user-profile/profile_section_card.dart';

/// A compact, interactive six-month view of recorded attendance.
///
/// Days without records stay neutral; they are never inferred as absences.
class AttendanceRhythm extends StatefulWidget {
  const AttendanceRhythm({
    super.key,
    required this.records,
    required this.asOf,
    this.filterDay,
    this.onFilter,
  });

  final List<AttendanceRecord> records;
  final DateTime asOf;
  final DateTime? filterDay;
  final ValueChanged<DateTime?>? onFilter;

  @override
  State<AttendanceRhythm> createState() => _AttendanceRhythmState();
}

class _AttendanceRhythmState extends State<AttendanceRhythm> {
  static const int _weeks = 26;
  late DateTime _selectedDay;
  late Map<DateTime, List<AttendanceRecord>> _byDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = _date(widget.filterDay ?? widget.asOf);
    _indexRecords();
  }

  @override
  void didUpdateWidget(AttendanceRhythm oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The Provider mutates its record list in place for local check-in changes.
    _indexRecords();
    if (!DateUtils.isSameDay(oldWidget.asOf, widget.asOf) ||
        !DateUtils.isSameDay(oldWidget.filterDay, widget.filterDay)) {
      // An empty-day tap clears the list filter, not the detail selection.
      final keepTappedDay =
          widget.filterDay == null &&
          oldWidget.filterDay != null &&
          !DateUtils.isSameDay(_selectedDay, oldWidget.filterDay) &&
          DateUtils.isSameDay(oldWidget.asOf, widget.asOf);
      if (!keepTappedDay) _selectedDay = _date(widget.filterDay ?? widget.asOf);
    }
  }

  static DateTime _date(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  void _indexRecords() {
    _byDay = {};
    for (final record in widget.records) {
      (_byDay[_date(record.timestamp)] ??= []).add(record);
    }
  }

  DateTime get _startDay {
    final monday = DateTime.utc(
      widget.asOf.year,
      widget.asOf.month,
      widget.asOf.day - widget.asOf.weekday + DateTime.monday,
    );
    return monday.subtract(const Duration(days: (_weeks - 1) * 7));
  }

  List<AttendanceRecord> _recordsFor(DateTime day) =>
      _byDay[_date(day)] ?? const [];

  bool _isFuture(DateTime day) => _date(day).isAfter(_date(widget.asOf));

  String _status(DateTime day) {
    if (_isFuture(day)) return 'Future date';
    final records = _recordsFor(day);
    if (records.any((record) => record.isPresent)) return 'Present';
    if (records.isNotEmpty) return 'Absent';
    return 'No record';
  }

  void _select(DateTime day) {
    if (_isFuture(day)) return;
    if (!MediaQuery.disableAnimationsOf(context)) {
      HapticFeedback.selectionClick();
    }
    setState(() => _selectedDay = day);
    // Match the provider's calendar key without converting office wall time.
    if (_recordsFor(day).isNotEmpty) {
      widget.onFilter?.call(widget.filterDay == day ? null : day);
    } else if (widget.filterDay != null) {
      widget.onFilter?.call(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final selectedRecords = _recordsFor(_selectedDay);
    final selectedPresent = selectedRecords
        .where((record) => record.isPresent)
        .length;
    final selectedStatus = _status(_selectedDay);
    final presentDays = _byDay.entries
        .where(
          (entry) =>
              !entry.key.isBefore(_startDay) &&
              !entry.key.isAfter(_date(widget.asOf)) &&
              entry.value.any((record) => record.isPresent),
        )
        .length;

    return ProfileSectionCard(
      label: 'Attendance rhythm',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Last 6 months',
                      style: ProfileUi.caption(context),
                    ),
                  ),
                  Text(
                    '$presentDays present ${presentDays == 1 ? 'day' : 'days'}',
                    style: AppTypography.style(
                      textStyle: ProfileUi.caption(context).copyWith(
                        color: context.attendancePresent,
                        fontWeight: FontWeight.w600,
                      ),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Heatmap(
                startDay: _startDay,
                asOf: _date(widget.asOf),
                statusFor: _status,
                onSelect: _select,
                selectedDay: _selectedDay,
                recordsFor: _recordsFor,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      localizations.formatMediumDate(_selectedDay),
                      style: ProfileUi.small(context, weight: FontWeight.w600),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: Row(
                      key: ValueKey('$_selectedDay:$selectedStatus'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _StatusDot(status: selectedStatus),
                        const SizedBox(width: 6),
                        Text(selectedStatus, style: ProfileUi.caption(context)),
                      ],
                    ),
                  ),
                ],
              ),
              if (selectedPresent > 0) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('Check-ins', style: ProfileUi.caption(context)),
                    const SizedBox(width: 8),
                    _SelectedCount(value: selectedPresent),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 14,
                runSpacing: 8,
                children: const [
                  _LegendItem(label: 'Present', status: 'Present'),
                  _LegendItem(label: 'Absent', status: 'Absent'),
                  _LegendItem(label: 'No record', status: 'No record'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Heatmap extends StatelessWidget {
  const _Heatmap({
    required this.startDay,
    required this.asOf,
    required this.statusFor,
    required this.onSelect,
    required this.selectedDay,
    required this.recordsFor,
  });

  final DateTime startDay;
  final DateTime asOf;
  final String Function(DateTime) statusFor;
  final ValueChanged<DateTime> onSelect;
  final DateTime selectedDay;
  final List<AttendanceRecord> Function(DateTime) recordsFor;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final textStyle = ProfileUi.caption(context).copyWith(fontSize: 10);
    const labelWidth = 17.0;
    const gap = 2.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth = constraints.maxWidth - labelWidth - 8;
        final cellSize = ((gridWidth - 25 * gap) / 26).clamp(6.0, 10.0);
        final stride = cellSize + gap;
        final gridWidthUsed = cellSize * 26 + gap * 25;
        final start = startDay;
        final months = <({int column, String label})>[];
        var previousMonth = -1;
        for (var column = 0; column < 26; column++) {
          final monthDate = start.add(Duration(days: column * 7));
          final month = monthDate.month;
          if (month != previousMonth) {
            months.add((
              column: column,
              label: DateFormat.MMM().format(monthDate),
            ));
            previousMonth = month;
          }
        }
        // A month can begin just one week after the previous visible month,
        // which makes two three-letter labels collide on narrow screens. Keep
        // the more recent label when there is not enough room for both.
        final visibleMonths = <({int column, String label})>[];
        for (final month in months.reversed) {
          final painter = TextPainter(
            text: TextSpan(text: month.label, style: textStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final fits =
              visibleMonths.isEmpty ||
              month.column * stride + painter.width + 4 <=
                  visibleMonths.last.column * stride;
          painter.dispose();
          if (fits) visibleMonths.add(month);
        }
        final monthLabels = visibleMonths.reversed.toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(width: labelWidth + 8),
                SizedBox(
                  width: gridWidthUsed,
                  height: 15,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final month in monthLabels)
                        PositionedDirectional(
                          start: month.column * stride,
                          child: Text(month.label, style: textStyle),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: labelWidth,
                  child: Column(
                    children: [
                      for (var weekday = 0; weekday < 7; weekday++)
                        SizedBox(
                          height: cellSize + gap,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: weekday.isEven
                                ? Text(
                                    const [
                                      'M',
                                      '',
                                      'W',
                                      '',
                                      'F',
                                      '',
                                      '',
                                    ][weekday],
                                    style: textStyle,
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: gridWidthUsed,
                  height: cellSize * 7 + gap * 6,
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: 26 * 7,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 26,
                      mainAxisSpacing: gap,
                      crossAxisSpacing: gap,
                      mainAxisExtent: cellSize,
                    ),
                    itemBuilder: (context, index) {
                      final day = start.add(
                        Duration(days: (index % 26) * 7 + (index ~/ 26)),
                      );
                      final status = statusFor(day);
                      final future = day.isAfter(asOf);
                      final selected = DateUtils.isSameDay(day, selectedDay);
                      final count = recordsFor(day)
                          .where((record) => record.isPresent)
                          .length;
                      final label =
                          '${localizations.formatFullDate(day)}: $status'
                          '${count > 0 ? ', $count ${count == 1 ? 'check-in' : 'check-ins'}' : ''}';
                      return Semantics(
                        button: !future,
                        selected: selected,
                        label: label,
                        child: Tooltip(
                          message: label,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: future ? null : () => onSelect(day),
                              child: AnimatedContainer(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 140),
                                decoration: BoxDecoration(
                                  color: _statusColor(context, status),
                                  borderRadius: BorderRadius.circular(3),
                                  border: selected
                                      ? Border.all(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                          width: 1.5,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

Color _statusColor(BuildContext context, String status) {
  final theme = Theme.of(context);
  return switch (status) {
    'Present' => context.attendancePresent,
    'Absent' => context.attendanceAbsent.withValues(alpha: 0.78),
    'No record' => theme.colorScheme.onSurface.withValues(alpha: 0.10),
    _ => theme.colorScheme.onSurface.withValues(alpha: 0.035),
  };
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      color: _statusColor(context, status),
      shape: BoxShape.circle,
    ),
  );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.label, required this.status});
  final String label;
  final String status;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _StatusDot(status: status),
      const SizedBox(width: 5),
      Text(label, style: ProfileUi.caption(context)),
    ],
  );
}

class _SelectedCount extends StatelessWidget {
  const _SelectedCount({required this.value});
  final int value;

  @override
  Widget build(BuildContext context) {
    final style = AppTypography.style(
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: context.colors.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return MediaQuery.disableAnimationsOf(context)
        ? Text('$value', style: style)
        : portal.PremiumFlipCounter(
            value: value,
            upward: true,
            padWithZero: false,
            style: style,
          );
  }
}
