import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../config/app_icons.dart';
import '../../config/app_theme.dart';
import '../../config/ui_tokens.dart';
import '../../models/attendance_record_model.dart';
import '../user-profile/profile_section_card.dart';

/// Compares check-in events by office day. Missing days are not absences.
class WeeklyCheckIns extends StatefulWidget {
  const WeeklyCheckIns({
    super.key,
    required this.groups,
    required this.today,
    this.selected,
  });
  final List<AttendanceGroup> groups;
  final DateTime today;
  final DateTime? selected;

  @override
  State<WeeklyCheckIns> createState() => _WeeklyCheckInsState();
}

class _WeeklyCheckInsState extends State<WeeklyCheckIns> {
  static const week = Duration(days: 7);
  static DateTime monday(DateTime d) =>
      d.subtract(Duration(days: d.weekday - 1));
  late DateTime start = monday(widget.selected ?? widget.today);

  int? selectedDay;

  void moveTo(DateTime date) => setState(() {
    start = date;
    selectedDay = null;
  });

  void select(int day) => setState(() {
    selectedDay = selectedDay == day ? null : day;
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final counts = {
      for (final group in widget.groups)
        group.day: group.records.where((record) => record.isPresent).length,
    };
    final canGoBack = counts.keys.any((day) => day.isBefore(start));
    final canGoForward = start
        .add(week)
        .isBefore(widget.today.add(const Duration(days: 1)));
    final days = List.generate(7, (i) => start.add(Duration(days: i)));
    final current = [for (final day in days) counts[day] ?? 0];
    final previous = [for (final day in days) counts[day.subtract(week)] ?? 0];
    final peak = [...current, ...previous].fold<int>(1, math.max);
    final total = current.fold<int>(0, (a, b) => a + b);
    final date = DateFormat.MMMd();
    final weekday = DateFormat.E();
    String dayLabel(int index) {
      final day = days[index];
      final count = current[index];
      final summary = day.isAfter(widget.today)
          ? 'upcoming'
          : '$count check-in${count == 1 ? '' : 's'}';
      return '${date.format(day)}: $summary, previous week: ${previous[index]}';
    }

    final accent = colors.tertiary;
    final muted = colors.onSurface.withValues(alpha: .25);
    final indices = List.generate(7, (i) => i);
    final order = Directionality.of(context) == TextDirection.rtl
        ? indices.reversed
        : indices;
    final focus = selectedDay;
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous week',
                onPressed: canGoBack
                    ? () => moveTo(start.subtract(week))
                    : null,
                icon: const Icon(AppIcons.chevronLeft),
              ),
              Expanded(
                child: Text(
                  '${date.format(start)} – ${DateFormat.yMMMd().format(days.last)}',
                  textAlign: TextAlign.center,
                  style: ProfileUi.small(context, weight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Next week',
                onPressed: canGoForward ? () => moveTo(start.add(week)) : null,
                icon: const Icon(AppIcons.chevronRight),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 6),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '$total',
                  style: AppTypography.style(
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  total == 1 ? 'check-in' : 'check-ins',
                  style: ProfileUi.body(context),
                ),
              ],
            ),
          ),
          if (focus != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: Semantics(
                liveRegion: true,
                child: Text(dayLabel(focus), style: ProfileUi.small(context)),
              ),
            ),
          const SizedBox(height: 14),
          Stack(
            children: [
              Positioned.fill(
                top: 24,
                bottom: 26,
                child: ExcludeSemantics(
                  child: BarChart(
                    BarChartData(
                      minY: 0,
                      maxY: peak.toDouble(),
                      alignment: BarChartAlignment.spaceAround,
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: (peak / 3).ceilToDouble(),
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: colors.outlineVariant,
                          strokeWidth: 1,
                          dashArray: [3, 5],
                        ),
                      ),
                      barTouchData: BarTouchData(enabled: false),
                      barGroups: [
                        for (final i in order)
                          BarChartGroupData(
                            x: i,
                            barsSpace: 3,
                            barRods: [
                              BarChartRodData(
                                toY: previous[i].toDouble(),
                                width: 9,
                                color: muted,
                              ),
                              BarChartRodData(
                                toY: current[i].toDouble(),
                                width: 9,
                                color: focus == null || i == focus
                                    ? accent
                                    : accent.withValues(alpha: .45),
                              ),
                            ],
                          ),
                      ],
                    ),
                    duration: AppMotion.duration(context, AppMotion.fast),
                    curve: Curves.easeOutCubic,
                  ),
                ),
              ),
              // The whole column remains tappable even when both bars are empty.
              Row(
                children: [
                  for (final i in indices)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == focus,
                        excludeSemantics: true,
                        label: dayLabel(i),
                        onTap: () => select(i),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => select(i),
                            borderRadius: BorderRadius.circular(12),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 24,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      days[i].isAfter(widget.today)
                                          ? '—'
                                          : '${current[i]}',
                                      style: ProfileUi.caption(context),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 118),
                                SizedBox(
                                  height: 26,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      large
                                          ? DateFormat('EEEEE').format(days[i])
                                          : weekday.format(days[i]),
                                      style: ProfileUi.caption(context)
                                          .copyWith(
                                            color: i == focus
                                                ? accent
                                                : colors.onSurfaceVariant,
                                            fontWeight: i == focus
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                _legend(accent, 'Selected week'),
                _legend(muted, 'Previous week'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _legend(Color color, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 9, color: color),
      const SizedBox(width: 5),
      Text(text, style: ProfileUi.caption(context)),
    ],
  );
}
