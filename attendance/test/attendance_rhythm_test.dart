import 'package:attendance/config/app_theme.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/widgets/history/attendance_rhythm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('heatmap selects recorded days and never labels gaps absent', (
    tester,
  ) async {
    final asOf = DateTime(2026, 11, 17, 12);
    final records = [
      AttendanceRecord(
        id: 'present-1',
        userId: 'employee-1',
        isPresent: true,
        timestamp: DateTime(2026, 11, 16, 9),
        device: 'Android',
      ),
      AttendanceRecord(
        id: 'present-2',
        userId: 'employee-1',
        isPresent: true,
        timestamp: DateTime(2026, 11, 16, 9, 5),
        device: 'Android',
      ),
      AttendanceRecord(
        id: 'absent-1',
        userId: 'employee-1',
        isPresent: false,
        timestamp: DateTime(2026, 11, 15, 9),
        device: 'Android',
      ),
    ];

    DateTime? filter;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => AttendanceRhythm(
                records: records,
                asOf: asOf,
                filterDay: filter,
                onFilter: (day) => setState(() => filter = day),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Attendance rhythm'), findsOneWidget);
    expect(find.text('1 present day'), findsOneWidget);
    expect(find.text('No record'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel(
        RegExp(r'Monday, November 16, 2026: Present, 2 check-ins'),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Sunday, November 15, 2026: Absent')),
      findsOneWidget,
    );

    await tester.tap(
      find.bySemanticsLabel(
        RegExp(r'Monday, November 16, 2026: Present, 2 check-ins'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Present'), findsNWidgets(2));
    expect(find.text('2'), findsOneWidget);
    expect(filter, DateTime.utc(2026, 11, 16));
    await tester.tap(
      find.bySemanticsLabel(RegExp(r'Saturday, November 14, 2026: No record')),
    );
    await tester.pumpAndSettle();
    expect(filter, isNull);
    expect(find.text('Sat, Nov 14'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty history does not invent attendance activity', (
    tester,
  ) async {
    final asOf = DateTime(2026, 12, 10);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
              child: AttendanceRhythm(records: const [], asOf: asOf),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 present days'), findsOneWidget);
    expect(find.text('No record'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reindexes records changed in place', (tester) async {
    final asOf = DateTime(2026, 11, 17, 12);
    final records = <AttendanceRecord>[
      AttendanceRecord(
        id: 'present-1',
        userId: 'employee-1',
        isPresent: true,
        timestamp: DateTime(2026, 11, 16, 9),
        device: 'Android',
      ),
    ];

    Widget app() => MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: SingleChildScrollView(
          child: AttendanceRhythm(records: records, asOf: asOf),
        ),
      ),
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('1 present day'), findsOneWidget);

    records.add(
      AttendanceRecord(
        id: 'present-2',
        userId: 'employee-1',
        isPresent: true,
        timestamp: DateTime(2026, 11, 15, 9),
        device: 'Android',
      ),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('2 present days'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'Sunday, November 15, 2026: Present')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('month headings follow the grid direction in RTL', (
    tester,
  ) async {
    final asOf = DateTime(2026, 11, 17, 12);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: AttendanceRhythm(records: const [], asOf: asOf),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Jun'), findsOneWidget);
    expect(find.text('Nov'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Nov')).dx,
      lessThan(tester.getCenter(find.text('Jun')).dx),
    );
    expect(tester.takeException(), isNull);
  });
}
