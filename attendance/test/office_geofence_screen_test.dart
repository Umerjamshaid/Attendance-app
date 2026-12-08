import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/screens/office/office_geofence_screen.dart';
import 'package:attendance/services/company_backend.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend extends PreviewCompanyBackend {
  OfficeGeofence? fence;
  final saves = <OfficeGeofence?>[];
  @override
  Future<OfficeGeofence?> officeGeofence() async => fence;
  @override
  Future<void> saveOfficeGeofence(OfficeGeofence? value) async =>
      saves.add(value);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> open(WidgetTester tester, _Backend backend) async {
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
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => OfficeGeofenceScreen(
                      backend: backend,
                      scope: auth.officeScopeKey,
                      officeName: 'North Office',
                    ),
                  ),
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
  }

  testWidgets('an office starts off and invalid coordinates never save', (
    tester,
  ) async {
    final backend = _Backend();
    await open(tester, backend);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    final save = find.text('Save check-in area');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a number from -90 to 90'), findsOneWidget);
    expect(backend.saves, isEmpty);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '24.5');
    await tester.enterText(fields.at(1), '-67.1');
    await tester.enterText(fields.at(2), '175');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(backend.saves.single, (
      latitude: 24.5,
      longitude: -67.1,
      radius: 175,
    ));
  });

  testWidgets('disabling a configured area is saved explicitly', (
    tester,
  ) async {
    final backend = _Backend()
      ..fence = (latitude: 0, longitude: 0, radius: 150);
    await open(tester, backend);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save check-in area'));
    await tester.pumpAndSettle();
    expect(backend.saves, [null]);
  });
}
