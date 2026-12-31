import 'package:attendance/config/app_theme.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/providers/attendance_history_provider.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/screens/history/history_screen.dart';
import 'package:attendance/services/attendance_service.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:attendance/widgets/history/history_header.dart';
import 'package:attendance/widgets/history/history_subgroups.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/overview_fonts.dart';
import 'support/test_fonts.dart';

void main() {
  setUpAll(() async {
    await loadTestFonts();
    await loadOverviewFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('date strip selects an office day, shows empty days and clears', (
    tester,
  ) async {
    await _mount(tester, reducedMotion: true);
    Finder day(int d) => find.byKey(
      ValueKey('agenda-day:${DateTime.utc(2026, 11, d).toIso8601String()}'),
    );
    List<AttendanceGroup> groups() =>
        tester.widget<HistorySubgroups>(find.byType(HistorySubgroups)).groups;
    final initial = groups().length;
    expect(find.text('Check-in'), findsWidgets);
    expect(
      tester.widget<Text>(find.text('1 log').first).style?.fontSize,
      12,
    );
    expect(find.text('Present'), findsNothing);
    await tester.tap(day(5));
    await tester.pumpAndSettle();
    expect(groups().single.day, DateTime.utc(2026, 11, 5));
    await tester.tap(day(6));
    await tester.pumpAndSettle();
    expect(groups(), isEmpty);
    expect(find.text('No records on this date'), findsOneWidget);
    await tester.tap(day(6));
    await tester.pumpAndSettle();
    expect(groups(), hasLength(initial));
  });

  testWidgets(
    'statistics compares office weeks without changing the timeline',
    (tester) async {
      await _mount(tester);
      final count = tester
          .widget<HistorySubgroups>(find.byType(HistorySubgroups))
          .groups
          .length;
      expect(find.text('Show heatmap'), findsNothing);
      await tester.tap(find.byTooltip('Statistics'));
      await tester.pumpAndSettle();
      expect(find.text('Nov 2 – Nov 8, 2026'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Nov 4: 1 check-in, previous week: 2'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Nov 5: 1 check-in, previous week: 0'),
        findsOneWidget,
      );
      const comparison = 'Nov 4: 1 check-in, previous week: 2';
      await tester.tap(find.bySemanticsLabel(comparison));
      await tester.pumpAndSettle();
      expect(find.text(comparison), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (item) => item is IconButton && item.tooltip == 'Next week',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Previous week'));
      await tester.pumpAndSettle();
      expect(find.text('Oct 26 – Nov 1, 2026'), findsOneWidget);
      expect(find.text(comparison), findsNothing);
      await tester.tap(find.byTooltip('Next week'));
      await tester.pumpAndSettle();
      expect(find.text('Nov 2 – Nov 8, 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Check-in replay'));
      await tester.pumpAndSettle();
      expect(find.text('Check-in replay'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<HistorySubgroups>(find.byType(HistorySubgroups)).groups,
        hasLength(count),
      );
    },
  );

  testWidgets('statistics sheet follows history updates', (tester) async {
    final history = await _mount(tester);
    await tester.tap(find.byTooltip('Statistics'));
    await tester.pumpAndSettle();
    HistoryHeader sheetHeader() => tester.widget<HistoryHeader>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(HistoryHeader),
      ),
    );
    final initialPresent = sheetHeader().present;
    expect(
      find.bySemanticsLabel('Nov 4: 1 check-in, previous week: 2'),
      findsOneWidget,
    );
    history.acceptSubmittedRecord(
      AttendanceRecord(
        id: 'november-6-live',
        userId: 'DEMO001',
        isPresent: true,
        timestamp: DateTime.utc(2026, 11, 6, 10),
        device: 'Test phone',
      ),
    );
    await tester.pump();
    expect(
      find.bySemanticsLabel('Nov 6: 1 check-in, previous week: 0'),
      findsOneWidget,
    );
    expect(sheetHeader().present, initialPresent + 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'month browsing filters full dates and clearing restores history',
    (tester) async {
      await _mount(tester);
      List<AttendanceGroup> groups() =>
          tester.widget<HistorySubgroups>(find.byType(HistorySubgroups)).groups;
      final daysBefore = groups().map((group) => group.day).toList();
      expect(daysBefore, containsAll([DateTime.utc(2020, 10, 1), _selected]));
      expect(
        groups().singleWhere((group) => group.day == _selected).records,
        hasLength(2),
      );

      await _open(tester);
      expect(find.text('November 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      await tester.tap(_day(DateTime.utc(2026, 11, 6)));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('October 2026'), findsOneWidget);
      await tester.tap(_day(_selected));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(groups().map((group) => group.day), [_selected]);
      expect(groups().single.records, hasLength(2));
      await tester.tap(find.byTooltip('Statistics'));
      await tester.pumpAndSettle();
      expect(find.text('Overall rate'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Oct 1: 2 check-ins, previous week: 0'),
        findsOneWidget,
      );
      expect(find.byTooltip('Check-in replay'), findsOneWidget);
      await tester.tap(find.byTooltip('Close statistics'));
      await tester.pumpAndSettle();

      await _open(tester);
      expect(find.text('October 2026'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(groups().single.day, _selected);
      await tester.tap(find.byTooltip('Clear date filter'));
      await tester.pumpAndSettle();
      expect(groups().map((group) => group.day), daysBefore);
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    testWidgets('calendar ${dark ? 'dark' : 'light'} and large text', (
      tester,
    ) async {
      await _mount(tester, dark: dark, reducedMotion: true);
      await _open(tester);
      await expectLater(
        find.byType(BottomSheet),
        matchesGoldenFile(
          'goldens/history_calendar_${dark ? 'dark' : 'light'}.png',
        ),
      );
      tester.view.physicalSize = const Size(320, 540);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      final day = _day(DateTime.utc(2026, 11, 3));
      await tester.ensureVisible(day);
      expect(tester.getSize(day).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(day).height, greaterThanOrEqualTo(44));
      expect(day.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

final _selected = DateTime.utc(2026, 10, 1);

Finder _day(DateTime day) => find.descendant(
  of: find.byType(BottomSheet),
  matching: find.byKey(ValueKey(day)),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Filter by date'));
  await tester.pumpAndSettle();
}

Future<AttendanceHistoryProvider> _mount(
  WidgetTester tester, {
  bool dark = false,
  bool reducedMotion = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final backend = _CalendarBackend();
  final auth = AuthProvider(backend: backend);
  final history = AttendanceHistoryProvider(
    service: AttendanceService(backend: backend),
  );
  addTearDown(auth.dispose);
  addTearDown(history.dispose);
  await history.loadHistory('DEMO001');
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: history),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reducedMotion),
          child: child!,
        ),
        home: const HistoryScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return history;
}

class _CalendarBackend extends PreviewCompanyBackend {
  @override
  bool get isPreview => false;

  @override
  DateTime get companyNow => DateTime.utc(2026, 11, 6, 12);

  @override
  Future<List<AttendanceRecord>> history({
    String? employeeId,
    bool todayOnly = false,
  }) async => [
    for (final day in [5, 4, 3, 2])
      _record('november-$day', DateTime.utc(2026, 11, day, 9)),
    _record('october-28-morning', DateTime.utc(2026, 10, 28, 9)),
    _record('october-28-afternoon', DateTime.utc(2026, 10, 28, 14)),
    _record('october-afternoon', _selected.add(const Duration(hours: 14))),
    _record('october-morning', _selected.add(const Duration(hours: 9))),
    _record('older-october', DateTime.utc(2020, 10, 1, 9)),
  ];

  AttendanceRecord _record(String id, DateTime timestamp) => AttendanceRecord(
    id: id,
    userId: 'DEMO001',
    isPresent: true,
    timestamp: timestamp,
    device: 'Sample Android device',
  );
}
