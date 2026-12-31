import 'dart:async';
import 'dart:io';

import 'package:attendance/bootstrap.dart';
import 'package:attendance/models/employees_model.dart';
import 'package:attendance/screens/profile/settings_sheets.dart';
import 'package:attendance/services/company_backend.dart';
import 'package:attendance/services/network_status.dart';
import 'package:attendance/services/preview_company_backend.dart';
import 'package:attendance/services/supabase_company_backend.dart';
import 'package:attendance/widgets/bottom_nav.dart';
import 'package:attendance/widgets/home/attendance_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/overview_fonts.dart';
import 'support/test_fonts.dart';

void main() {
  testWidgets(
    'a handoff and an unreachable auth service do not block sign-in',
    (tester) async {
      final links = StreamController<bool>();
      final status = NetworkStatus(
        links: links.stream,
        checkLink: () async => true,
        probe: () async => throw TimeoutException('Health endpoint timed out'),
      );
      addTearDown(links.close);
      var changes = 0;
      status.addListener(() => changes++);
      await tester.pump();
      links.add(false);
      await tester.pump(const Duration(milliseconds: 100));
      links.add(true);
      await tester.pump(const Duration(seconds: 1));
      expect(changes, 0);
      expect(status.offline, isFalse);
      status.dispose();
    },
  );

  testWidgets('backend retries back off and reset after recovery', (
    tester,
  ) async {
    var probes = 0;
    final status = NetworkStatus(
      links: const Stream.empty(),
      checkLink: () async => true,
      probe: () async => ++probes == 3,
    );
    await tester.pump();
    expect(status.offline, isFalse);
    // The first two backoff windows are 1.6–2s and 3.2–4s.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(probes, 1);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 2));
    expect(probes, 2);
    await tester.pump(const Duration(seconds: 2));
    expect(status.offline, isFalse);
    expect(status.recoveries, 1);
    await status.refresh();
    await tester.pump(const Duration(seconds: 2));
    expect(probes, 5);
    status.dispose();
  });

  testWidgets('simultaneous failures share a probe; link loss supersedes it', (
    tester,
  ) async {
    final links = StreamController<bool>();
    final probe = Completer<bool>();
    var connected = true;
    var probes = 0;
    final status = NetworkStatus(
      links: links.stream,
      checkLink: () async => connected,
      probe: () {
        probes++;
        return probe.future;
      },
    );
    addTearDown(links.close);
    await tester.pump();
    final pending = status.refresh();
    expect(status.refresh(), same(pending));
    expect(probes, 1);
    connected = false;
    links.add(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(status.offline, isTrue);
    probe.complete(true);
    await pending;
    expect(status.offline, isTrue);
    expect(status.recoveries, 0);
    status.dispose();
    await tester.pump(const Duration(seconds: 3));
    expect(probes, 1);
  });

  testWidgets('link loss preserves a pending backend recovery', (tester) async {
    final links = StreamController<bool>();
    var connected = true;
    var probes = 0;
    final status = NetworkStatus(
      links: links.stream,
      checkLink: () async => connected,
      probe: () async => ++probes >= 2,
    );
    addTearDown(links.close);
    addTearDown(status.dispose);
    await tester.pump();
    expect(status.recoveries, 0);
    connected = false;
    links.add(false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(status.offline, isTrue);
    connected = true;
    links.add(true);
    await tester.pump();
    await tester.pump();
    expect(status.recoveries, 1);
  });

  setUpAll(() async {
    await loadTestFonts();
    await loadOverviewFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Attendance',
      packageName: 'test.attendance',
      version: '1.1.1',
      buildNumber: '4028',
      buildSignature: '',
    );
  });

  testWidgets(
    'cold offline launch releases the splash and keeps About accessible',
    (tester) async {
      final link = StreamController<bool>.broadcast();
      final connection = NetworkStatus(
        links: link.stream,
        checkLink: () async => false,
        probe: () async => throw StateError('No probe with no link'),
      );
      addTearDown(link.close);
      var ready = false;
      final backend = _OfflineBackend(connection)
        ..wait = Completer<Employee?>();
      runAttendanceApp(backend: backend, onReady: () => ready = true);
      await tester.pumpAndSettle();
      expect(ready, isTrue);
      expect(find.text('You\'re offline'), findsOneWidget);
      expect(find.text(NetworkStatus.offlineMessage), findsOneWidget);
      expect(find.byType(BottomNav), findsNothing);

      await tester.tap(find.text('About app'));
      await tester.pumpAndSettle();
      expect(find.text('Download CV'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      connection.dispose();
    },
  );

  testWidgets(
    'About saves the bundled PDF and confirms only successful saves',
    (tester) async {
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _CvBundle(),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showAboutApp(context),
                  child: const Text('About app'),
                ),
              ),
            ),
          ),
        ),
      );

      const channel = MethodChannel('flutter_file_dialog');
      final saved = Completer<MethodCall>();
      var cancel = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (cancel) return null;
        saved.complete(call);
        return '/downloads/UmerJamshaid_CV_v2.pdf';
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.tap(find.text('About app'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Download CV'));
      final confirmation = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.value == 'Saved',
      );
      await tester.tap(find.text('Download CV'));
      await tester.pumpAndSettle();
      expect(confirmation, findsNothing);
      expect(saved.isCompleted, isFalse);

      cancel = false;
      await tester.tap(find.text('Download CV'));
      await tester.pumpAndSettle();
      expect(saved.isCompleted, isTrue);
      final call = await saved.future;
      expect(call.method, 'saveFile');
      expect(call.arguments['fileName'], 'UmerJamshaid_CV_v2.pdf');
      expect(
        String.fromCharCodes((call.arguments['data'] as List<int>).take(5)),
        '%PDF-',
      );
      expect(find.text('CV saved.'), findsOneWidget);
      expect(confirmation, findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(confirmation, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'server recovery refreshes the signed-in office once without an offline notice',
    (tester) async {
      var healthy = false;
      final connection = NetworkStatus(
        links: const Stream.empty(),
        checkLink: () async => true,
        probe: () async => healthy,
      );
      addTearDown(connection.dispose);
      final backend = _OfflineBackend(connection);
      runAttendanceApp(backend: backend, onReady: () {});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(BottomNav), findsOneWidget);
      final initial = backend.restores;
      healthy = true;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(backend.restores, initial + 1);
      expect(find.text(NetworkStatus.offlineMessage), findsNothing);
      await connection.refresh();
      await tester.pump();
      expect(backend.restores, initial + 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('backend recovery retries session restoration without a shell', (
    tester,
  ) async {
    var healthy = false;
    final connection = NetworkStatus(
      links: const Stream.empty(),
      checkLink: () async => true,
      probe: () async => healthy,
    );
    addTearDown(connection.dispose);
    final backend = _OfflineBackend(connection)
      ..wait = Completer<Employee?>();
    runAttendanceApp(backend: backend, onReady: () {});
    await tester.pump();
    await connection.refresh();
    backend.wait!.complete(null);
    await tester.pump();
    await tester.pump();
    expect(find.byType(BottomNav), findsNothing);
    final initial = backend.restores;
    healthy = true;
    await connection.refresh();
    await tester.pump();
    expect(backend.restores, initial + 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'a signed-in shell stays open and unlocks the History tab when online',
    (tester) async {
      final link = StreamController<bool>.broadcast();
      var connected = true;
      final connection = NetworkStatus(
        links: link.stream,
        checkLink: () async => connected,
        probe: () async => true,
      );
      addTearDown(connection.dispose);
      addTearDown(link.close);
      await tester.pumpWidget(const SizedBox.shrink());
      runAttendanceApp(backend: _OfflineBackend(connection), onReady: () {});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(BottomNav), findsOneWidget);
      connected = false;
      link.add(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester
            .widget<AttendanceButton>(find.byType(AttendanceButton))
            .isUploadEnabled,
        isFalse,
      );
      await tester.tap(find.byTooltip('History'));
      await tester.pumpAndSettle();
      expect(find.text('Available when you’re back online.'), findsOneWidget);
      connected = true;
      await tester.tap(find.text('Offline · Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Offline · Retry'), findsNothing);
      expect(find.text('Available when you’re back online.'), findsNothing);
      expect(find.byType(BottomNav), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('offline backend actions stop before sending a request', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final connection = NetworkStatus(
      links: const Stream.empty(),
      checkLink: () async => false,
      probe: () async => true,
    );
    addTearDown(connection.dispose);
    var requests = 0;
    final client = SupabaseClient(
      'https://example.invalid',
      'anon',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((_) async {
        requests++;
        return http.Response('{}', 500);
      }),
    );
    addTearDown(client.dispose);
    await Future<void>.delayed(Duration.zero);
    await expectLater(
      SupabaseCompanyBackend(client, connection: connection).employees(),
      throwsA(
        isA<CompanyException>().having(
          (e) => e.message,
          'message',
          NetworkStatus.offlineMessage,
        ),
      ),
    );
    expect(requests, 0);
  });
}

class _CvBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => key == 'assets/UmerJamshaid_CV_v2.pdf'
      ? SynchronousFuture(ByteData.sublistView(File(key).readAsBytesSync()))
      : rootBundle.load(key);
}

class _OfflineBackend extends PreviewCompanyBackend {
  _OfflineBackend(this.connectionStatus);
  @override
  final NetworkStatus connectionStatus;
  Completer<Employee?>? wait;
  int restores = 0;

  @override
  bool get isPreview => false;

  @override
  CompanyBackend forOffice(Employee employee) => this;

  @override
  Future<Employee?> restoreSession() async {
    restores++;
    return wait?.future ?? super.restoreSession();
  }
}
