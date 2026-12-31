import 'dart:async';

import 'package:attendance/app.dart';
import 'package:attendance/bootstrap.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/providers/office_provider.dart';
import 'package:attendance/providers/attendance_history_provider.dart';
import 'package:attendance/providers/profile_provider.dart';
import 'package:attendance/providers/theme_provider.dart';
import 'package:attendance/screens/login/login_screen.dart';
import 'package:attendance/widgets/bottom_nav.dart';
import 'package:attendance/widgets/office/office_selector_header.dart';
import 'package:attendance/widgets/office/office_switcher_sheet.dart';
import 'package:attendance/widgets/office/office_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'office_provider_test.dart' show ControlledOfficeBackend;
import 'support/test_fonts.dart';
import 'support/overview_fonts.dart';

void main() {
  setUpAll(() async {
    await loadTestFonts();
    await loadOverviewFonts();
  });

  testWidgets(
    "What's new shows only once per version, not on install or downgrade",
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() => rootBundle.loadString('CHANGELOG.md'));
      final installed = DateTime(2026, 11, 1);
      Future<void> launch(
        String version,
        String build, {
        bool updated = true,
      }) async {
        await tester.pumpWidget(const SizedBox.shrink());
        _mockPackage(
          build,
          version: version,
          installTime: installed,
          updateTime: updated
              ? installed.add(const Duration(days: 1))
              : installed,
        );
        runAttendanceApp(backend: ControlledOfficeBackend());
        await _pumpLaunch(tester);
      }

      final prefs = await SharedPreferences.getInstance();
      Finder sheetText(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text, findRichText: true),
      );

      await launch('1.1.1', '6038', updated: false);
      expect(find.byType(BottomSheet), findsNothing);
      expect(prefs.getString('last_seen_release'), '1.1.1');
      await prefs.setString('last_seen_release', '1.1.1+6038');

      await launch('1.1.3', '8040');
      expect(sheetText("What's new"), findsOneWidget);
      expect(sheetText('Version 1.1.3 (Build 8040)'), findsOneWidget);
      for (
        var attempt = 0;
        attempt < 40 && find.byType(GptMarkdown).evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      final notes = tester.widget<GptMarkdown>(find.byType(GptMarkdown));
      expect(notes.data, contains('History refresh'));
      expect(notes.data, contains('Attendance rhythm'));
      expect(notes.data, isNot(contains('### Details')));
      expect(prefs.getString('last_seen_release'), '1.1.3');

      // Restart without dismissing the sheet.
      await launch('1.1.3', '8040');
      expect(find.byType(BottomSheet), findsNothing);

      await launch('1.1.1', '6038');
      expect(find.byType(BottomSheet), findsNothing);
      expect(prefs.getString('last_seen_release'), '1.1.3');
      await launch('1.1.3', '8043');
      expect(find.byType(BottomSheet), findsNothing);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await launch('1.1.4', '8044');
      expect(sheetText('Version 1.1.4 (Build 8044)'), findsOneWidget);
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.animationController!.duration, Duration.zero);
      expect(sheet.animationController!.reverseDuration, Duration.zero);
      expect(prefs.getString('last_seen_release'), '1.1.4');
      await launch('1.1.4', '8044');
      expect(find.byType(BottomSheet), findsNothing);
      await launch('1.1.5', '8045');
      expect(sheetText('Version 1.1.5 (Build 8045)'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.bySemanticsLabel('New release delivered'), findsOneWidget);
      await tester.tap(sheetText('OK'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(prefs.getString('last_seen_release'), '1.1.5');
      await launch('1.1.5', '8045');
      expect(find.byType(BottomSheet), findsNothing);
      await launch('1.1.6', '8046');
      expect(sheetText('Version 1.1.6 (Build 8046)'), findsOneWidget);
      expect(prefs.getString('last_seen_release'), '1.1.6');
      await launch('1.1.6', '8046');
      expect(find.byType(BottomSheet), findsNothing);
      await launch('1.1.7', '8047');
      expect(sheetText('Version 1.1.7 (Build 8047)'), findsOneWidget);
      expect(prefs.getString('last_seen_release'), '1.1.7');
      await launch('1.1.7', '8047');
      expect(find.byType(BottomSheet), findsNothing);
      await launch('1.1.8', '8048');
      expect(sheetText('Version 1.1.8 (Build 8048)'), findsOneWidget);
      expect(prefs.getString('last_seen_release'), '1.1.8');
      await launch('1.1.8', '8048');
      expect(find.byType(BottomSheet), findsNothing);
      await launch('1.1.9', '8049');
      expect(sheetText('Version 1.1.9 (Build 8049)'), findsOneWidget);
      expect(prefs.getString('last_seen_release'), '1.1.9');
      await launch('1.1.9', '8049');
      expect(find.byType(BottomSheet), findsNothing);
      await launch('1.1.10', '8050');
      expect(sheetText('Version 1.1.10 (Build 8050)'), findsOneWidget);
      expect(prefs.getString('last_seen_release'), '1.1.10');
      await launch('1.1.10', '8050');
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('an update from a legacy build waits until Home is current', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _mockPackage(
      '4027',
      installTime: DateTime(2026, 11, 1),
      updateTime: DateTime(2026, 11, 2),
    );
    final backend = ControlledOfficeBackend()..state.signedIn = false;
    var released = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider(backend: backend)),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(
            create: (_) => ProfileProvider(backend: backend),
          ),
          ChangeNotifierProvider(
            create: (context) => OfficeProvider(context.read<AuthProvider>()),
          ),
        ],
        child: AttendanceApp(onReady: () => released = true),
      ),
    );
    await _pumpLaunch(tester);
    final login = find.byType(LoginScreen);
    expect(login, findsOneWidget);
    expect(released, isTrue);
    expect(find.byType(BottomSheet), findsNothing);

    final loginContext = tester.element(login);
    final auth = loginContext.read<AuthProvider>();
    final navigator = Navigator.of(loginContext);
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Cover'))),
      ),
    );
    await _pumpLaunch(tester);
    backend.state.signedIn = true;
    await auth.refreshSession();
    await _pumpLaunch(tester);
    expect(find.text('Cover'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    navigator.pop();
    await _pumpLaunch(tester);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.byType(BottomNav), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await _pumpLaunch(tester);
    expect(find.byType(BottomSheet), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_seen_release'), '1.1.0');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'real bootstrap hides old content, replaces office providers and preserves profile state',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      PackageInfo.setMockInitialValues(
        appName: 'Attendance',
        packageName: 'test.attendance',
        version: '1.1.0',
        buildNumber: '6',
        buildSignature: '',
      );
      final backend = ControlledOfficeBackend();
      await tester.pumpWidget(const SizedBox.shrink());
      runAttendanceApp(backend: backend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final context = tester.element(find.byType(OfficeSelectorHeader));
      final auth = context.read<AuthProvider>();
      final offices = context.read<OfficeProvider>();
      final profile = context.read<ProfileProvider>();
      final oldHistory = context.read<AttendanceHistoryProvider>();
      expect(oldHistory.records.single.id, 'record-a');
      expect(tester.widget<BottomNav>(find.byType(BottomNav)).isAdmin, isTrue);
      backend.state.switchGate = Completer<void>();
      final pending = offices.switchOffice('b');
      await tester.pump();
      expect(find.bySemanticsLabel('Loading office'), findsOneWidget);
      final overlay = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('office-loading-overlay')),
      );
      expect(
        overlay.color.a,
        1,
        reason: 'old-office evidence cannot show through the loading layer',
      );
      backend.state.switchGate!.complete();
      await pending;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final next = tester.element(find.byType(OfficeSelectorHeader));
      expect(next.read<AuthProvider>(), same(auth));
      expect(next.read<ProfileProvider>(), same(profile));
      expect(next.read<AttendanceHistoryProvider>(), isNot(same(oldHistory)));
      expect(
        next.read<AttendanceHistoryProvider>().records.single.id,
        'record-b',
      );
      expect(tester.widget<BottomNav>(find.byType(BottomNav)).isAdmin, isFalse);
      expect(find.text('Office B'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading office'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'the account switcher survives real office route invalidation and nested Back works',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final backend = ControlledOfficeBackend();
      await tester.pumpWidget(const SizedBox.shrink());
      runAttendanceApp(backend: backend);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final home = tester.element(find.byType(OfficeSelectorHeader));
      final rootNavigator = Navigator.of(home, rootNavigator: true);
      final navigation = home.read<OfficeNavigatorController>();
      final oldOfficeNavigator = navigation.navigator;
      await tester.tap(find.byKey(const ValueKey('office-selector')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final switcher = tester.state(find.byType(OfficeSwitcherSheet));
      backend.state.switchGate = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('office-option-b')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(
        find.byKey(const ValueKey('office-loading-overlay')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('office-flying-avatar')),
        findsOneWidget,
      );
      backend.state.switchGate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 650));
      expect(tester.state(find.byType(OfficeSwitcherSheet)), same(switcher));
      final next = tester.element(find.byType(OfficeSelectorHeader));
      expect(Navigator.of(next, rootNavigator: true), same(rootNavigator));
      expect(navigation.navigator, isNot(same(oldOfficeNavigator)));
      expect(
        next.read<AttendanceHistoryProvider>().records.single.id,
        'record-b',
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pump(const Duration(milliseconds: 350));
      unawaited(
        navigation.navigator!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Office B detail')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Office B detail'), findsOneWidget);
      await tester.pump();
      expect(navigation.navigator!.canPop(), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(navigation.navigator!.canPop(), isFalse);
      expect(find.text('Office B detail'), findsNothing);
      expect(find.byType(OfficeSelectorHeader), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

void _mockPackage(
  String build, {
  String version = '1.1.0',
  required DateTime installTime,
  required DateTime updateTime,
}) => PackageInfo.setMockInitialValues(
  appName: 'Attendance',
  packageName: 'test.attendance',
  version: version,
  buildNumber: build,
  buildSignature: '',
  installTime: installTime,
  updateTime: updateTime,
);

Future<void> _pumpLaunch(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}
