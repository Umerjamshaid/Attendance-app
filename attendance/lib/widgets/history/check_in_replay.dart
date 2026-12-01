import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:portal_labs/portal_labs.dart' as portal;

import '../../config/app_icons.dart';
import '../../config/ui_tokens.dart';
import '../../models/attendance_record_model.dart';
import '../../screens/profile/settings_sheets.dart';

Future<void> showCheckInReplay(
  BuildContext context,
  List<AttendanceRecord> records,
) {
  if (records.isEmpty) return Future.value();
  final snapshot = List<AttendanceRecord>.of(records);
  return showSettingsSheet<void>(
    context,
    (context) => Theme(
      data: AppTypography.expressiveThemeOf(context),
      child: _CheckInReplaySheet(snapshot),
    ),
  );
}

class _CheckInReplaySheet extends StatefulWidget {
  const _CheckInReplaySheet(this.records);
  final List<AttendanceRecord> records;

  @override
  State<_CheckInReplaySheet> createState() => _CheckInReplaySheetState();
}

class _CheckInReplaySheetState extends State<_CheckInReplaySheet> {
  final _days = <DateTime, List<AttendanceRecord>>{};
  late DateTime _selected, _first, _last;
  bool _forward = false;

  @override
  void initState() {
    super.initState();
    // Use calendar dates in the existing office time zone, not the phone zone
    // or 24-hour durations added to a daylight saving timestamp.
    for (final record in widget.records) {
      final date = record.timestamp;
      final day = DateTime.utc(date.year, date.month, date.day);
      (_days[day] ??= []).add(record);
    }
    final dates = _days.keys.toList()..sort();
    _first = dates.first;
    _selected = _last = dates.last;
  }

  void _step(int direction) {
    final next = _selected.add(Duration(days: direction));
    if (next.isBefore(_first) || next.isAfter(_last)) return;
    if (!MediaQuery.disableAnimationsOf(context)) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      _selected = next;
      _forward = direction > 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final local = MaterialLocalizations.of(context);
    final records = _days[_selected] ?? const <AttendanceRecord>[];
    final checkIns = records.where((record) => record.isPresent).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final digits = theme.textTheme.headlineLarge!.copyWith(
      fontFamily: AppTypography.codeFamily,
      color: colors.onSurface,
      fontSize: 46,
      fontWeight: FontWeight.w600,
      height: 1.1,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return SettingsSheetBody(
      title: 'Check-in replay',
      detail: 'Your attendance by day',
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: const Icon(AppIcons.history),
      ),
      actions: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity == 0) return;
            _step((velocity < 0) != rtl ? 1 : -1);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Previous day',
                    onPressed: _selected == _first ? null : () => _step(-1),
                    icon: Icon(
                      rtl ? AppIcons.chevronRight : AppIcons.chevronLeft,
                    ),
                  ),
                  Expanded(
                    child: Semantics(
                      label: local.formatFullDate(_selected),
                      excludeSemantics: true,
                      liveRegion: true,
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child:
                                reduced ||
                                    MediaQuery.textScalerOf(context).scale(16) >
                                        22
                                ? Text('${_selected.day}', style: digits)
                                : portal.PremiumFlipCounter(
                                    value: _selected.day,
                                    upward: _forward,
                                    padWithZero: false,
                                    style: digits,
                                  ),
                          ),
                          Text(
                            local.formatMonthYear(_selected),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Next day',
                    onPressed: _selected == _last ? null : () => _step(1),
                    icon: Icon(
                      rtl ? AppIcons.chevronLeft : AppIcons.chevronRight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: AppMotion.duration(context, AppMotion.standard),
                switchInCurve: AppMotion.enterCurve,
                child: Column(
                  key: ValueKey(_selected),
                  children: [
                    Text(
                      checkIns.isNotEmpty
                          ? 'Checked in'
                          : records.isNotEmpty
                          ? 'Absent'
                          : 'No check-in recorded',
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    if (checkIns.isNotEmpty)
                      Text(
                        local.formatTimeOfDay(
                          TimeOfDay.fromDateTime(checkIns.first.timestamp),
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: AppTypography.codeFamily,
                        ),
                      ),
                    if (checkIns.length > 1)
                      Text(
                        '${checkIns.length} check-ins',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
