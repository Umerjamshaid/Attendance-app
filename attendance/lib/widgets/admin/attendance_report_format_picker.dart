import 'package:flutter/material.dart';
import 'package:portal_labs/portal_labs.dart' as portal;

import '../../config/ui_tokens.dart';
import '../../models/attendance_report.dart';

/// A single sliding ink tile keeps both file formats in place during selection.
class AttendanceReportFormatPicker extends StatelessWidget {
  const AttendanceReportFormatPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final ReportFormat value;
  final ValueChanged<ReportFormat>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                alignment: value == ReportFormat.csv
                    ? AlignmentDirectional.centerStart
                    : AlignmentDirectional.centerEnd,
                duration: AppMotion.duration(context, AppMotion.entrance),
                curve: const portal.PortalSpringCurve(
                  stiffness: 120,
                  damping: 18,
                ),
                child: FractionallySizedBox(
                  widthFactor: .5,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: Row(
                children: [
                  for (final format in ReportFormat.values)
                    Expanded(
                      child: Semantics(
                        selected: value == format,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            foregroundColor: value == format
                                ? colors.onPrimaryContainer
                                : colors.onSurfaceVariant,
                          ),
                          onPressed: onChanged == null
                              ? null
                              : () => onChanged!(format),
                          child: Text(format.name.toUpperCase()),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
