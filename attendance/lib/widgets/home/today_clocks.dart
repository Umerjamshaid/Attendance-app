import 'package:attendance/config/app_icons.dart';
import 'package:attendance/config/app_theme.dart';
import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/widgets/user-profile/profile_section_card.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TodayClocks extends StatelessWidget {
  const TodayClocks({
    super.key,
    required this.records,
    required this.today,
    required this.unavailable,
  });

  final List<AttendanceRecord> records;
  final DateTime today;
  final bool unavailable;

  @override
  Widget build(BuildContext context) {
    DateTime? first;
    DateTime? latest;
    var total = 0;
    for (final record in records) {
      final time = record.timestamp;
      if (!record.isPresent || !DateUtils.isSameDay(time, today)) continue;
      total++;
      if (first == null || time.isBefore(first)) first = time;
      if (latest == null || time.isAfter(latest)) latest = time;
    }
    final format = DateFormat.Hm();
    String display(DateTime? time) =>
        unavailable || time == null ? '--:--' : format.format(time);
    final metrics = [
      (
        AppIcons.firstClock,
        const Color(0xFFF2A922),
        'First in',
        display(first),
      ),
      (
        AppIcons.latestClock,
        const Color(0xFFE44E57),
        'Latest in',
        display(latest),
      ),
      (
        AppIcons.totalClock,
        const Color(0xFF8560F5),
        'Check-ins',
        unavailable ? '—' : '$total',
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ProfileUi.gutter,
        vertical: 8,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wideText = MediaQuery.textScalerOf(context).scale(14) > 19;
          final stacked = wideText || constraints.maxWidth < 270;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (icon, color, label, value) in metrics)
                SizedBox(
                  width: stacked
                      ? constraints.maxWidth
                      : (constraints.maxWidth - 16) / 3,
                  child: Semantics(
                    label:
                        '$label: ${unavailable
                            ? 'unavailable'
                            : value == '--:--'
                            ? 'no check-in'
                            : value}',
                    excludeSemantics: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.colors.surfaceContainerLowest,
                        border: Border.all(
                          color: context.colors.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Flex(
                          direction: stacked ? Axis.horizontal : Axis.vertical,
                          crossAxisAlignment: stacked
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.start,
                          children: [
                            Icon(icon, size: 22, color: color),
                            const SizedBox(width: 10, height: 12),
                            if (stacked)
                              Expanded(
                                child: Text(
                                  label,
                                  style: ProfileUi.caption(context),
                                ),
                              ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: AnimatedSwitcher(
                                duration: AppMotion.duration(
                                  context,
                                  AppMotion.fast,
                                ),
                                child: Text(
                                  value,
                                  key: ValueKey(value),
                                  style: AppTypography.style(
                                    color: context.colors.onSurface,
                                    fontSize: 18,
                                    height: 1.25,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (!stacked) ...[
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  label,
                                  style: ProfileUi.caption(context),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
