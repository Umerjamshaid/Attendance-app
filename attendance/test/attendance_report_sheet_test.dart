import 'package:attendance/models/attendance_report.dart';
import 'package:attendance/models/employees_model.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/screens/admin/attendance_report_sheet.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend extends PreviewCompanyBackend {
  DateTime? today = DateTime(2026, 12, 1);
  final requests = <(String, String, String?)>[];
  @override
  Future<Employee> restoreSession() async =>
      (await super.restoreSession())!.copyWith(role: 'admin');
  @override
  Future<DateTime?> attendanceReportToday() async => today;
  @override
  Future<AttendanceReport> attendanceReport(
    DateTime start,
    DateTime end, {
    String? employee,
  }) async {
    requests.add((reportDay(start), reportDay(end), employee));
    return AttendanceReport.fromJson({
      'office_name': 'North Studio',
      'timezone': 'Asia/Karachi',
      'rows': [],
    });
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final enabled in [true, false]) {
    testWidgets('employee report sheet with entitlement: $enabled', (
      tester,
    ) async {
      final backend = _Backend();
      if (!enabled) backend.today = null;
      final auth = AuthProvider(backend: backend);
      addTearDown(auth.dispose);
      await auth.refreshSession();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showAttendanceReport(
                    context,
                    backend,
                    employee: auth.currentUser,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      if (!enabled) {
        expect(
          find.text('Attendance reports are not enabled for this office.'),
          findsOneWidget,
        );
        expect(find.text('Save CSV'), findsNothing);
        expect(backend.requests, isEmpty);
        return;
      }
      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save PDF'));
      await tester.pumpAndSettle();
      expect(backend.requests.single, (
        '2026-11-25',
        '2026-12-01',
        'preview-user',
      ));
      expect(find.text('No check-ins in this date range.'), findsOneWidget);
    });
  }
}
