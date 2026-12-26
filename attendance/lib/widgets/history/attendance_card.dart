import 'package:attendance/config/app_icons.dart';
import 'package:attendance/config/app_theme.dart';
import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/widgets/history/state_chip.dart';
import 'package:attendance/widgets/user-profile/profile_section_card.dart';
import 'package:flutter/material.dart';

/// A date heading followed by that day's attendance cards.
class AttendanceGroupCard extends StatelessWidget {
  final AttendanceGroup group;

  /// Optional tap handler for each record card.
  final ValueChanged<AttendanceRecord>? onRecordTap;

  const AttendanceGroupCard({super.key, required this.group, this.onRecordTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 24, 8, 12),
          child: Semantics(
            header: true,
            child: Text(
              group.date,
              style: ProfileUi.small(context, weight: FontWeight.w600),
            ),
          ),
        ),
        for (final record in group.records)
          CompactAttendanceCard(
            key: ValueKey('attendance-card:${record.id}'),
            record: record,
            onTap: onRecordTap == null ? null : () => onRecordTap!(record),
          ),
      ],
    );
  }
}

class CompactAttendanceCard extends StatelessWidget {
  final AttendanceRecord record;

  /// Optional tap handler; when set the card shows ink ripple feedback.
  final VoidCallback? onTap;
  final bool grouped;

  const CompactAttendanceCard({
    super.key,
    required this.record,
    this.onTap,
    this.grouped = false,
  });

  static String _formatTime(DateTime dt) {
    final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $period';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isPresent = record.isPresent;
    final color = isPresent
        ? context.attendancePresent
        : context.attendanceAbsent;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final time = _formatTime(record.timestamp);
    final title = isPresent ? 'Present' : 'Absent';
    final device = record.device.isEmpty || record.device == 'unknown'
        ? 'Mobile App'
        : record.device;
    final radius = BorderRadius.circular(ProfileUi.cardRadius);

    final content = Semantics(
      container: true,
      button: onTap != null,
      label: '$title, $time, $device${isPresent ? ', verified' : ''}',
      excludeSemantics: true,
      child: Material(
        color: grouped ? Colors.transparent : c.surfaceContainerLow,
        shape: grouped
            ? null
            : RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: c.outlineVariant),
              ),
        clipBehavior: grouped ? Clip.none : Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: grouped
                ? const EdgeInsets.symmetric(
                    horizontal: ProfileUi.rowInset,
                    vertical: 12,
                  )
                : const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.22 : 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isPresent ? AppIcons.circleCheck : AppIcons.circleX,
                    size: 22,
                    color: color,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: AppTypography.style(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: c.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        device,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ProfileUi.caption(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      time,
                      style: AppTypography.style(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    StatChip(
                      label: isPresent ? 'Verified' : 'Missed',
                      color: color,
                      dense: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (grouped) return content;
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: content);
  }
}
