import 'package:attendance/config/app_theme.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/providers/attendance_history_provider.dart';
import 'package:attendance/providers/attendance_provider.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/providers/profile_provider.dart';
import 'package:attendance/screens/history/history_screen.dart';
import 'package:attendance/screens/home/attendance_screen.dart';
import 'package:attendance/services/attendance_service.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:attendance/widgets/home/attendance_button.dart';
import 'package:attendance/widgets/home/attendance_summary_card.dart';
import 'package:attendance/widgets/home/today_clocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_fonts.dart';
import 'support/overview_fonts.dart';

void main() {
  setUpAll(() async {
    await loadTestFonts();
    await loadOverviewFonts();
    await (FontLoader('packages/tabler_icons_plus/tabler-icons-filled')
          ..addFont(
            rootBundle.load(
              'packages/tabler_icons_plus/lib/fonts/tabler-icons-filled.ttf',
            ),
          ))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'Home summary ${brightness.name} reference and responsive labels',
      (tester) async {
        _setView(tester, const Size(390, 250));
        await tester.pumpWidget(
          _app(
            brightness,
            const Scaffold(
              body: AttendanceSummaryCard(
                isCheckedIn: false,
                monthlyRate: 1 / 3,
                streak: 1,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile(
            'goldens/attendance_summary_${brightness.name}.png',
          ),
        );
        for (final size in [const Size(320, 560), const Size(800, 500)]) {
          tester.view.physicalSize = size;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          await tester.pumpAndSettle();
          expect(find.text('Not yet'), findsOneWidget);
          expect(find.text('Today'), findsOneWidget);
          expect(find.text('This month'), findsOneWidget);
          expect(find.text('Day streak'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets('History ${brightness.name} keeps the original overview', (
      tester,
    ) async {
      _setView(tester, const Size(390, 844));
      final backend = _FixtureBackend(preview: false);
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
          child: _app(
            brightness,
            const HistoryScreen(),
            palette: AppPalette.buzz,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Statistics'));
      await tester.pumpAndSettle();
      _expectOverview();
      // Three submissions on two days must not lower the recorded-day rate.
      expect(history.totalCount, 3);
      expect(history.presentCount, 2);
      expect(find.text('100%'), findsOneWidget);
      await expectLater(
        find.byType(BottomSheet),
        matchesGoldenFile('goldens/history_overview_${brightness.name}.png'),
      );
      for (final size in [const Size(320, 560), const Size(800, 500)]) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        await tester.pumpAndSettle();
        _expectOverview();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final preview in [true, false]) {
    testWidgets(
      'Home keeps today status in ${preview ? 'demo' : 'company'} mode',
      (tester) async {
        _setView(tester, const Size(390, 1100));
        final backend = _FixtureBackend(preview: preview);
        final employee = (await backend.restoreSession())!;
        final history = AttendanceHistoryProvider(
          service: AttendanceService(backend: backend),
        );
        final attendance = _UiAttendanceProvider(backend);
        final profile = ProfileProvider(backend: backend);
        addTearDown(history.dispose);
        addTearDown(attendance.dispose);
        addTearDown(profile.dispose);
        await history.loadHistory(employee.id);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: history),
              ChangeNotifierProvider<AttendanceProvider>.value(
                value: attendance,
              ),
              ChangeNotifierProvider.value(value: profile),
            ],
            child: _app(Brightness.light, AttendanceScreen(employee: employee)),
          ),
        );
        // The idle check-in halo keeps scheduling frames in company mode.
        await tester.pump();
        expect(find.byType(AttendanceSummaryCard), findsOneWidget);
        expect(find.text('Your attendance'), findsOneWidget);
        expect(find.text('Not yet'), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Check-in activity'), findsNothing);
        expect(
          tester
              .widget<AttendanceButton>(find.byType(AttendanceButton))
              .isUploadEnabled,
          !preview,
        );
        history.acceptSubmittedRecord(
          AttendanceRecord(
            id: 'today',
            userId: employee.id,
            isPresent: true,
            timestamp: backend.companyNow,
            device: 'Test phone',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Present'), findsOneWidget);
        expect(find.text('Not yet'), findsNothing);
        expect(find.byKey(const ValueKey('check-in-pulse')), findsNothing);
        expect(
          find.text(preview ? 'Read-only preview' : 'Check in'),
          findsOneWidget,
        );
        final checkIn = find.descendant(
          of: find.byType(AttendanceButton),
          matching: find.byType(InkWell),
        );
        expect(
          tester.widget<InkWell>(checkIn).onTap,
          preview ? isNull : isNotNull,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('Home rolls over at office midnight without a provider notification', (
    tester,
  ) async {
    _setView(tester, const Size(390, 1100));
    final backend = _RolloverBackend();
    final employee = (await backend.restoreSession())!;
    final history = AttendanceHistoryProvider(
      service: AttendanceService(backend: backend),
    );
    final attendance = _UiAttendanceProvider(backend);
    final profile = ProfileProvider(backend: backend);
    addTearDown(history.dispose);
    addTearDown(attendance.dispose);
    addTearDown(profile.dispose);
    await history.loadHistory(employee.id);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: history),
          ChangeNotifierProvider<AttendanceProvider>.value(value: attendance),
          ChangeNotifierProvider.value(value: profile),
        ],
        child: _app(Brightness.light, AttendanceScreen(employee: employee)),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Today: Present'), findsOneWidget);
    expect(find.bySemanticsLabel('Check-ins: 1'), findsOneWidget);
    // Advance the office clock without notifying the history provider.
    backend.now = DateTime.utc(2026, 11, 7, 0, 0, 1);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.bySemanticsLabel('Today: Not yet'), findsOneWidget);
    expect(find.bySemanticsLabel('Check-ins: 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Home clocks use only present records for this office day', (
    tester,
  ) async {
    _setView(tester, const Size(390, 300));
    final today = DateTime.utc(2026, 12, 29);
    await tester.pumpWidget(
      _app(
        Brightness.light,
        Scaffold(
          body: TodayClocks(
            today: today,
            unavailable: false,
            records: [
              for (final hour in [17, 9, -1, 18, 12])
                AttendanceRecord(
                  id: '$hour',
                  userId: 'sample',
                  isPresent: hour != 18,
                  timestamp: today.add(Duration(hours: hour)),
                  device: 'Phone',
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('17:00'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/home_clocks.png'),
    );
    tester.view.physicalSize = const Size(320, 560);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home summary respects reduced motion and loading placeholders', (
    tester,
  ) async {
    _setView(tester, const Size(320, 300));
    await tester.pumpWidget(
      _app(
        Brightness.dark,
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(
            body: AttendanceSummaryCard(
              isCheckedIn: false,
              monthlyRate: 0,
              streak: 0,
              isLoading: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('—'), findsNWidgets(2));
    for (final switcher in tester.widgetList<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    )) {
      expect(switcher.duration, Duration.zero);
    }
    expect(tester.takeException(), isNull);
  });
}

void _setView(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget _app(Brightness brightness, Widget home, {AppPalette? palette}) {
  final theme = palette != null
      ? AppTheme.forPalette(palette, brightness)
      : brightness == Brightness.dark
      ? AppTheme.darkTheme
      : AppTheme.theme;
  return MaterialApp(
    theme: theme.copyWith(
      textTheme: theme.textTheme.apply(fontFamily: 'Roboto'),
    ),
    home: home,
  );
}

void _expectOverview() {
  for (final label in [
    'Overview',
    'This month',
    'Current streak',
    'Overall rate',
    'Days present',
    'Days absent',
  ]) {
    expect(find.text(label, skipOffstage: false), findsOneWidget);
  }
  expect(find.text('Check-in activity'), findsNothing);
}

class _FixtureBackend extends PreviewCompanyBackend {
  _FixtureBackend({required this.preview});
  final bool preview;
  @override
  bool get isPreview => preview;
  @override
  DateTime get companyNow => DateTime(2026, 11, 6, 12);
  @override
  Future<List<AttendanceRecord>> history({
    String? employeeId,
    bool todayOnly = false,
  }) async => [
    for (var i = 0; i < 3; i++)
      AttendanceRecord(
        id: 'sample-$i',
        userId: 'DEMO001',
        isPresent: true,
        timestamp: DateTime(2026, 11, i == 2 ? 4 : 5, 9, 5),
        device: 'Sample Android device',
      ),
  ];
}

class _RolloverBackend extends _FixtureBackend {
  _RolloverBackend() : super(preview: false);
  DateTime now = DateTime.utc(2026, 11, 6, 23, 59, 59);
  @override
  DateTime get companyNow => now;
  @override
  Future<List<AttendanceRecord>> history({
    String? employeeId,
    bool todayOnly = false,
  }) async => [
    AttendanceRecord(
      id: 'rollover',
      userId: 'DEMO001',
      isPresent: true,
      timestamp: DateTime.utc(2026, 11, 6, 9),
      device: 'Test phone',
    ),
  ];
}

class _UiAttendanceProvider extends AttendanceProvider {
  _UiAttendanceProvider(_FixtureBackend backend) : super(backend: backend);
  @override
  Future<void> initialize() => loadWindowConfig();
}
