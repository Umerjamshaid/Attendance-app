import 'package:attendance/config/app_theme.dart';
import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/widgets/user-profile/profile_section_card.dart';
import 'package:easy_date_timeline/easy_date_timeline.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Uses the office calendar day, not the device's local midnight instant.
class HistoryDateStrip extends StatelessWidget {
  const HistoryDateStrip({
    super.key,
    required this.today,
    required this.selected,
    required this.groups,
    required this.onFilter,
  });

  final DateTime today;
  final DateTime? selected;
  final List<AttendanceGroup> groups;
  final ValueChanged<DateTime?> onFilter;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final count = {for (final group in groups) group.day: group.records.length};
    final start = count.keys.fold(
      today.subtract(const Duration(days: 30)),
      (day, next) => next.isBefore(day) ? next : day,
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final weekday = DateFormat.E();
    DateTime officeDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    return EasyDateTimeLinePicker.itemBuilder(
      // Reposition when the full calendar picks a day outside this viewport.
      key: ValueKey((start, today, selected, scale)),
      firstDate: start,
      lastDate: today,
      currentDate: today,
      focusedDate: selected ?? today,
      headerOptions: const HeaderOptions(headerType: HeaderType.none),
      selectionMode: const SelectionMode.none(),
      timelineOptions: TimelineOptions(
        height: 30 + 58 * scale,
        padding: const EdgeInsets.symmetric(horizontal: ProfileUi.gutter),
      ),
      itemExtent: 18 + 35 * scale,
      daySeparatorPadding: 7,
      onDateChange: (date) {
        final day = officeDay(date);
        onFilter(day == selected ? null : day);
      },
      itemBuilder: (context, date, _, disabled, isToday, onTap) {
        final day = officeDay(date);
        final active = day == (selected ?? today);
        final n = count[day] ?? 0;
        final ink = active ? colors.surface : colors.onSurface;
        final label = n == 1 ? '1 log' : '$n logs';
        return Semantics(
          key: ValueKey('agenda-day:${day.toIso8601String()}'),
          button: true,
          selected: day == selected,
          label:
              '${MaterialLocalizations.of(context).formatFullDate(date)}, $label',
          onTap: onTap,
          excludeSemantics: true,
          child: Material(
            color: active ? colors.onSurface : colors.surface,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    weekday.format(date),
                    style: ProfileUi.caption(context).copyWith(
                      fontSize: 12,
                      color: active ? ink : colors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '${date.day}',
                    style: AppTypography.style(
                      fontSize: 21,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: ink,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      n == 0 ? '—' : label,
                      style: ProfileUi.caption(context).copyWith(
                        fontSize: 11,
                        color: active ? ink : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
