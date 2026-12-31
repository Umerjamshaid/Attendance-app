import 'dart:async';

import 'package:attendance/config/app_theme.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:attendance/services/office_work_service.dart';
import 'package:attendance/screens/office/office_work_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/overview_fonts.dart';
import 'support/test_fonts.dart';

class _Work implements OfficeWorkService {
  _Work({this.chat = true, this.schedule = false, this.owner = false});
  final bool owner;
  bool chat, schedule, fail = false;
  final ids = <String>[];
  Completer<void>? pending;
  @override
  String get user => 'preview-user';
  @override
  Future<WorkRow> options() async => {
    'daily_updates': chat,
    'scheduling': schedule,
    'owner': owner,
    'office_today': '2026-12-08',
  };
  @override
  Future<List<WorkRow>> today() async => [
    {'name': 'Alex', 'user_id': user, 'status': 'Expected'},
  ];
  @override
  Future<List<WorkRow>> week(String id) async => [
    {'iso_weekday': 2, 'starts_at': '09:00:00', 'grace_minutes': 5},
  ];
  @override
  Future<List<WorkRow>> leave() async => [];
  @override
  Future<List<WorkRow>> updates() async => [];
  @override
  Stream<void> changes() => const Stream.empty();
  @override
  Future<void> post(String id, String body) async {
    ids.add(id);
    if (fail) throw StateError('Disconnected');
    await pending?.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await loadTestFonts();
    await loadOverviewFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<AuthProvider> mount(
    WidgetTester tester,
    _Work work, {
    bool reduced = false,
  }) async {
    final auth = AuthProvider(backend: PreviewCompanyBackend());
    addTearDown(auth.dispose);
    await auth.refreshSession();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: MediaQuery(
            data: MediaQueryData.fromView(tester.view)
                .copyWith(disableAnimations: reduced),
            child: OfficeWorkScreen(work: work, scope: auth.officeScopeKey),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  testWidgets('workspace shows the office day and weekly schedule', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await mount(t, _Work(schedule: true));
    expect(find.text('Tuesday, December 8, 2026'), findsOneWidget);
    await expectLater(find.byType(OfficeWorkScreen),
        matchesGoldenFile('goldens/office_workspace.png'));
  });

  testWidgets(
    'owner can reach feature switches and switch workspace tabs at large text',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 720);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(t, _Work(schedule: true, owner: true));
      await t.tap(find.text('Office features'));
      await t.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNWidgets(2));
      await t.tap(find.text('Office features'));
      await t.pumpAndSettle();
      await t.tap(find.text('Daily updates'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Post update'), 240,
        scrollable: find.byWidgetPredicate((w) =>
            w is Scrollable && w.axisDirection == AxisDirection.down).first,
      );
      await t.pumpAndSettle();
      expect(find.text('Post update').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('check-in only exposes neither schedule nor composer', (t) async {
    await mount(t, _Work(chat: false));
    expect(find.text('Check-in only'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Weekly schedule'), findsNothing);
  });
  testWidgets('employee sees weekly schedule without edit or owner controls', (
    t,
  ) async {
    await mount(t, _Work(chat: false, schedule: true));
    expect(find.text('Expected'), findsOneWidget);
    expect(find.text('09:00 · 5 min grace'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
  });
  for (final reduced in [true, false]) {
    testWidgets(
      'failed send retains draft and retry ID; reduced motion = $reduced',
      (t) async {
        final work = _Work()..fail = true;
        await mount(t, work, reduced: reduced);
        await t.enterText(find.byType(TextField), 'Closed the daily ledger');
        await t.pump();
        await t.tap(find.text('Post update'));
        await t.pumpAndSettle();
        expect(find.text('Closed the daily ledger'), findsOneWidget);
        expect(
          find.text('Not confirmed. Refresh and try again.'),
          findsOneWidget,
        );
        expect(find.text('Update posted'), findsNothing);
        work.fail = false;
        final button = find.widgetWithText(FilledButton, 'Post update');
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        expect(t.widget<FilledButton>(button).onPressed, isNotNull);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(work.ids.length, 2);
        expect(work.ids.first, work.ids.last);
        expect(find.text('Update posted'), findsOneWidget);
        expect(find.byType(Image), reduced ? findsNothing : findsOneWidget);
      },
    );
  }
  testWidgets('sign out hides office data and draft', (t) async {
    final work = _Work()..pending = Completer<void>();
    final auth = await mount(t, work);
    await t.enterText(find.byType(TextField), 'Private office draft');
    await t.pump();
    await t.tap(find.text('Post update'));
    await t.pump();
    expect(work.ids, hasLength(1));
    await auth.logout();
    work.pending!.complete();
    await t.pumpAndSettle();
    expect(find.text('Office changed. Return to Settings.'), findsOneWidget);
    expect(find.text('Private office draft'), findsNothing);
    expect(find.text('Update posted'), findsNothing);
  });
}
