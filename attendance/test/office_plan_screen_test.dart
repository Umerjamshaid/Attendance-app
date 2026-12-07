import 'dart:async';

import 'package:attendance/config/app_theme.dart';
import 'package:attendance/config/backend_config.dart';
import 'package:attendance/models/employees_model.dart';
import 'package:attendance/models/office_model.dart';
import 'package:attendance/models/office_plan_usage.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/providers/office_provider.dart';
import 'package:attendance/screens/office/manage_offices_screen.dart';
import 'package:attendance/services/company_backend.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/test_fonts.dart';

const _free = OfficePlanUsage(
  planName: 'Free',
  status: 'active',
  activeEmployees: 5,
  activeAdmins: 1,
  storageBytes: 5242880,
  maxEmployees: 5,
  maxAdmins: 1,
  maxOfficesPerOwner: 1,
  evidenceRetentionDays: 30,
);
const _legacy = OfficePlanUsage(
  planName: 'Grandfathered',
  status: 'active',
  activeEmployees: 0,
  activeAdmins: 2,
  storageBytes: 0,
  maxEmployees: null,
  maxAdmins: null,
  maxOfficesPerOwner: null,
  evidenceRetentionDays: 90,
);

class _Backend extends PreviewCompanyBackend {
  _Backend({
    this.owner = true,
    this.role = 'admin',
    this.ownsSecondOffice = false,
  });
  final bool owner;
  final String role;
  final bool ownsSecondOffice;
  final requests = <String>[];
  int get reads => requests.length;
  Future<OfficePlanUsage>? request;

  @override
  bool get isPreview => false;
  @override
  CompanyBackend forOffice(Employee employee) => this;

  @override
  Future<Employee> restoreSession() async => Employee(
    id: 'EMP1',
    authUserId: 'viewer',
    organizationId: 'office-a',
    name: 'Alex',
    email: 'alex@example.invalid',
    role: role,
    department: '',
    time: '',
  );

  @override
  Future<List<Office>> offices() async => [
    Office(
      id: 'office-a',
      name: 'North Studio',
      role: role,
      createdBy: owner ? 'viewer' : 'another-owner',
    ),
    Office(
      id: 'office-b',
      name: 'South Studio',
      role: 'admin',
      createdBy: ownsSecondOffice ? 'viewer' : 'another-owner',
    ),
  ];

  @override
  Future<OfficePlanUsage> officePlanUsage(String officeId) {
    requests.add(officeId);
    return request ?? Future.value(officeId == 'office-a' ? _free : _legacy);
  }
}

Future<AuthProvider> _mount(
  WidgetTester tester,
  _Backend backend, {
  ThemeData? theme,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  final auth = AuthProvider(backend: backend);
  addTearDown(auth.dispose);
  await auth.refreshSession();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => OfficeProvider(auth)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? AppTheme.theme,
        home: const ManageOfficesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _openPlan(WidgetTester tester) async {
  await tester.tap(find.text('Plan & usage'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final brightness in Brightness.values) {
    testWidgets('owner plan in ${brightness.name}', (tester) async {
      final backend = _Backend();
      await _mount(
        tester,
        backend,
        theme: AppTheme.forPalette(AppPalette.olive, brightness),
      );
      await _openPlan(tester);
      expect(find.text('Free plan'), findsOneWidget);
      expect(find.text('5 of 5 seats'), findsOneWidget);
      expect(find.text('5.00 MiB'), findsOneWidget);
      expect(backend.reads, 1);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/office_plan_${brightness.name}.png'),
      );

      tester.view.physicalSize = const Size(320, 600);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('5 of 5 seats'));
      await tester.tap(find.text('5 of 5 seats'));
      await tester.pumpAndSettle();
      expect(find.text('Plan limit reached'), findsOneWidget);
      expect(
        find.text('View upgrade options'),
        BackendConfig.officeUpgradePage == null ? findsNothing : findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('owners can open another office plan without switching offices', (
    tester,
  ) async {
    final backend = _Backend(
      owner: false,
      role: 'employee',
      ownsSecondOffice: true,
    );
    final auth = await _mount(tester, backend);
    await _openPlan(tester);
    expect(find.text('Grandfathered plan'), findsOneWidget);
    expect(find.text('South Studio\nActive'), findsOneWidget);
    expect(backend.requests, ['office-b']);
    expect(auth.currentUser?.organizationId, 'office-a');
  });

  for (final role in ['admin', 'employee']) {
    testWidgets('non-owner $role cannot open a plan', (tester) async {
      final backend = _Backend(owner: false, role: role);
      await _mount(tester, backend);
      expect(find.text('Plan & usage'), findsNothing);
      expect(backend.reads, 0);
    });
  }

  testWidgets('unavailable data is retryable and unlimited is explicit', (
    tester,
  ) async {
    final backend = _Backend();
    await _mount(tester, backend);
    final failed = Completer<OfficePlanUsage>();
    backend.request = failed.future;
    await tester.tap(find.text('Plan & usage'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    failed.completeError(const CompanyException('Test outage'));
    await tester.pumpAndSettle();
    expect(find.text('Plan details are unavailable.'), findsOneWidget);
    expect(find.text('0 B'), findsNothing);
    backend.request = Future.value(_legacy);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('0 active (no limit)'), findsOneWidget);
    expect(find.text('90 days for new evidence'), findsOneWidget);
    expect(find.text('0 B'), findsOneWidget);
    expect(backend.reads, 2);
  });

  testWidgets('a late response cannot show an office plan after sign-out', (
    tester,
  ) async {
    final backend = _Backend();
    final auth = await _mount(tester, backend);
    final pending = Completer<OfficePlanUsage>();
    backend.request = pending.future;
    await tester.tap(find.text('Plan & usage'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(backend.reads, 1);
    await auth.logout();
    await tester.pumpAndSettle();
    pending.complete(_free);
    await tester.pumpAndSettle();
    expect(find.text('Free plan'), findsNothing);
    expect(
      find.text(
        'Only an office owner with active admin access can view this plan.',
      ),
      findsOneWidget,
    );
    expect(backend.reads, 1);
    expect(tester.takeException(), isNull);
  });
}
