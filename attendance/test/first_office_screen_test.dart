import 'package:attendance/config/app_theme.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/screens/login/first_office_screen.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/test_fonts.dart';

Future<AuthProvider> mount(WidgetTester tester, Brightness brightness) async {
  tester.view.physicalSize = const Size(390, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final auth = AuthProvider(
    backend: PreviewCompanyBackend(firstOfficePreview: true),
  );
  addTearDown(auth.dispose);
  await auth.refreshSession();
  expect(auth.status, AuthStatus.onboarding);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: auth,
      child: MaterialApp(
        theme: AppTheme.forPalette(AppPalette.olive, brightness),
        home: const FirstOfficeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  setUpAll(loadTestFonts);

  for (final brightness in Brightness.values) {
    testWidgets('first-office screen goldens at ${brightness.name}', (
      tester,
    ) async {
      await mount(tester, brightness);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/first_office_${brightness.name}.png'),
      );
    });
  }

  testWidgets('create validates first, then enters the preview as admin', (
    tester,
  ) async {
    final auth = await mount(tester, Brightness.light);
    await tester.tap(find.text('Create office'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your office name.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'Pop-up Office');
    await tester.enterText(find.byType(TextFormField).at(1), 'Alex Morgan');
    await tester.tap(find.text('Create office'));
    await tester.pumpAndSettle();
    expect(auth.status, AuthStatus.authenticated);
    expect(auth.currentUser?.officeName, 'Pop-up Office');
    expect(auth.currentUser?.isAdmin, true);
  });

  testWidgets('join uses the same code screen without asking for credentials', (
    tester,
  ) async {
    final auth = await mount(tester, Brightness.dark);
    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'DEMA 2345 DEMA 2345');
    await tester.tap(find.text('Join office'));
    await tester.pumpAndSettle();
    expect(auth.status, AuthStatus.authenticated);
    expect(auth.currentUser?.officeName, 'Design Studio');
  });
}
