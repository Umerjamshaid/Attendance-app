import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../models/attendance_report.dart';
import '../../models/employees_model.dart';
import '../../providers/auth_provider.dart';
import '../../services/attendance_report_export.dart';
import '../../services/company_backend.dart';
import '../../widgets/admin/attendance_report_format_picker.dart';
import '../profile/settings_sheets.dart';

Future<void> showAttendanceReport(
  BuildContext context,
  CompanyBackend backend, {
  Employee? employee,
}) {
  final auth = context.read<AuthProvider>();
  final scope = auth.officeScopeKey;
  final name =
      employee?.name ?? auth.currentUser?.officeName ?? 'Current office';
  return showSettingsSheet<void>(
    context,
    (_) => _ReportSheet(
      backend: backend,
      employee: employee?.authUserId,
      name: name,
      inScope: () =>
          auth.officeScopeKey == scope && auth.currentUser?.isAdmin == true,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.backend,
    required this.employee,
    required this.name,
    required this.inScope,
  });
  final CompanyBackend backend;
  final String? employee;
  final String name;
  final bool Function() inScope;
  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  late Future<DateTime?> _access = widget.backend.attendanceReportToday();
  ReportFormat _format = ReportFormat.csv;
  DateTimeRange? _selection;
  String? _progress;
  bool get _busy => _progress != null;
  String? _message;

  bool get _current =>
      mounted && widget.inScope() && ModalRoute.of(context)?.isCurrent == true;

  Future<void> _pick(DateTime today, DateTimeRange range) async {
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: today,
      currentDate: today,
      initialDateRange: range,
    );
    if (!_current || result == null) return;
    final days = DateUtils.dateOnly(result.end)
        .copyWith(isUtc: true)
        .difference(DateUtils.dateOnly(result.start).copyWith(isUtc: true))
        .inDays;
    setState(() {
      if (days >= 31) {
        _message = 'Choose a range of up to 31 days.';
      } else {
        _selection = result;
        _message = null;
      }
    });
  }

  Future<void> _save(DateTimeRange range) async {
    if (_busy || !_current) return;
    setState(() {
      _progress = 'Preparing report...';
      _message = null;
    });
    String? result;
    try {
      final report = await widget.backend.attendanceReport(
        range.start,
        range.end,
        employee: widget.employee,
      );
      if (!_current) return;
      if (report.rows.isEmpty) {
        result = 'No check-ins in this date range.';
      } else {
        setState(() => _progress = 'Saving ${_format.name.toUpperCase()}...');
        if (await saveAttendanceReport(
          report,
          _format,
          range.start,
          range.end,
          () {
            if (!_current) return false;
            widget.backend.validateContext();
            return true;
          },
        )) {
          result = 'Report saved.';
        }
      }
    } on CompanyException catch (e) {
      result = e.message;
    } catch (_) {
      result = 'Could not save the report. Please try again.';
    } finally {
      if (mounted) {
        setState(() {
          _progress = null;
          _message = result;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return FutureBuilder<DateTime?>(
      future: _access,
      builder: (context, snapshot) {
        final today = snapshot.data;
        final range = today == null
            ? null
            : _selection ??
                  DateTimeRange(
                    start: DateTime(today.year, today.month, today.day - 6),
                    end: today,
                  );
        final dates = MaterialLocalizations.of(context);
        return SettingsSheetBody(
          title: widget.employee == null
              ? 'Office attendance report'
              : 'Employee report',
          detail: widget.inScope()
              ? widget.name
              : 'The office changed. Close this report.',
          leading: const Icon(AppIcons.download, size: 28),
          actions: [
            if (!widget.inScope())
              const SizedBox.shrink()
            else if (snapshot.connectionState != ConnectionState.done)
              const LinearProgressIndicator(
                semanticsLabel: 'Checking report access',
              )
            else if (snapshot.hasError) ...[
              const Text(
                'Could not load report access. Check your connection.',
              ),
              OutlinedButton(
                onPressed: () => setState(
                  () => _access = widget.backend.attendanceReportToday(),
                ),
                child: const Text('Retry'),
              ),
            ] else if (range == null)
              const Text('Attendance reports are not enabled for this office.')
            else ...[
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(today!, range),
                icon: const Icon(Icons.date_range_outlined),
                label: Text(
                  '${dates.formatShortDate(range.start)} to ${dates.formatShortDate(range.end)}',
                ),
              ),
              AttendanceReportFormatPicker(
                value: _format,
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _format = value;
                        _message = null;
                      }),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : () => _save(range),
                icon: const Icon(AppIcons.download),
                label: Semantics(
                  liveRegion: true,
                  child: Text(
                    _progress ?? 'Save ${_format.name.toUpperCase()}',
                  ),
                ),
              ),
              if (_message != null)
                Semantics(liveRegion: true, child: Text(_message!)),
            ],
          ],
        );
      },
    );
  }
}
