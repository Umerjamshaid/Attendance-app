import 'dart:convert';
import 'dart:io';

import 'package:attendance/models/attendance_report.dart';
import 'package:attendance/services/attendance_report_export.dart';
import 'package:attendance/widgets/admin/attendance_report_format_picker.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AttendanceReport fixture(int count) => AttendanceReport.fromJson({
    'office_name': 'North Studio',
    'timezone': 'Asia/Karachi',
    'rows': List.generate(
      count,
      (i) => {
        'office_day': '2026-12-01',
        'check_in_time': '2026-12-01 09:15:00',
        'employee_code': '\t=SUM(1,1)',
        'employee_name': i.isEven ? 'نور احمد' : 'Alex, "AJ"',
      },
    ),
  });
  test('CSV preserves names, quotes and commas, and neutralizes spreadsheet formulas', () {
    final bytes = reportCsv(fixture(2));
    expect(bytes.take(3), [239, 187, 191]);
    final rows = Csv().decode(utf8.decode(bytes));
    expect(rows[1][4], "' =SUM(1,1)");
    expect(rows[1].last, 'نور احمد');
    expect(rows[2].last, 'Alex, "AJ"');
    expect(rows.first.length, 6);
  });
  test('PDF paginates a full report using bundled fonts', () async {
    final bytes = await reportPdf(fixture(1000), '2026-12-01');
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    expect(latin1.decode(bytes), contains('%%EOF'));
    final preview = Platform.environment['ATTENDANCE_TEST_PDF'];
    if (preview != null) await File(preview).writeAsBytes(bytes);
  });
  testWidgets(
    'format selection stays stable at large text with reduced motion',
    (tester) async {
      var value = ReportFormat.csv;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 250,
                  child: StatefulBuilder(
                    builder: (_, set) => AttendanceReportFormatPicker(
                      value: value,
                      onChanged: (next) => set(() => value = next),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final before = tester.getRect(find.byType(AttendanceReportFormatPicker));
      await tester.tap(find.text('PDF'));
      await tester.pump();
      expect(value, ReportFormat.pdf);
      expect(tester.getRect(find.byType(AttendanceReportFormatPicker)), before);
      expect(
        tester.widget<AnimatedAlign>(find.byType(AnimatedAlign)).duration,
        Duration.zero,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
