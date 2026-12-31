import 'package:attendance/config/app_icons.dart';
import 'package:attendance/config/app_theme.dart';
import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/models/attendance_record_model.dart';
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

  const CompactAttendanceCard({super.key, required this.record, this.onTap});

  static String _formatTime(DateTime dt) {
    final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $period';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isPresent = record.isPresent;

    final time = _formatTime(record.timestamp);
    final title = isPresent ? 'Check-in' : 'Absent';
    final device = record.device.isEmpty || record.device == 'unknown'
        ? 'Mobile app'
        : record.device;
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final clock = Text.rich(
      TextSpan(
        text: time.split(' ').first,
        children: [
          TextSpan(
            text: (large ? ' ' : '\n') + time.split(' ').last,
            style: ProfileUi.small(context).copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ),
      style: AppTypography.style(
        fontSize: 16,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: c.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final card = Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ProfileUi.cardRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: c.surfaceContainer,
                child: Icon(
                  isPresent ? AppIcons.circleCheck : AppIcons.circleX,
                  size: 20,
                  color: isPresent ? c.onSurface : c.error,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: ProfileUi.body(context, weight: FontWeight.w600),
                    ),
                    Text(
                      device,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ProfileUi.caption(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label: '${isPresent ? 'Present' : 'Absent'}, $time, $device',
      excludeSemantics: true,
      child: large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [clock, const SizedBox(height: 6), card],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 68,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 12, end: 8),
                    child: FittedBox(
                      alignment: AlignmentDirectional.centerStart,
                      fit: BoxFit.scaleDown,
                      child: clock,
                    ),
                  ),
                ),
                Expanded(child: card),
              ],
            ),
    );
  }
}
