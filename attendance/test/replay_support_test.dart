import 'package:attendance/config/app_info.dart';
import 'package:attendance/config/app_theme.dart';
import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/models/attendance_record_model.dart';
import 'package:attendance/screens/profile/support_section.dart';
import 'package:attendance/widgets/history/check_in_replay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_email_sender_method_channel/flutter_email_sender_method_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal_labs/portal_labs.dart' as portal;

import 'support/test_fonts.dart';

void main() {
  setUpAll(loadTestFonts);
  setUp(MethodChannelFlutterEmailSender.registerWith);

  for (final reduced in [false, true]) {
    testWidgets(
      'Replay handles gaps and date boundaries, reduced motion $reduced',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = reduced
            ? const Size(320, 600)
            : const Size(390, 844);
        addTearDown(tester.view.reset);
        if (reduced) {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        }
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  child: const Text('Open replay'),
                  onPressed: () => showCheckInReplay(context, [
                    AttendanceRecord(
                      id: 'old',
                      userId: 'sample',
                      isPresent: false,
                      timestamp: DateTime(2026, 11, 23, 8),
                      device: 'sample',
                    ),
                    AttendanceRecord(
                      id: 'new',
                      userId: 'sample',
                      isPresent: true,
                      timestamp: DateTime(2026, 11, 25, 8),
                      device: 'sample',
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open replay'));
        await tester.pumpAndSettle();
        expect(find.text('Checked in'), findsOneWidget);
        expect(
          find.byType(portal.PremiumFlipCounter),
          reduced ? findsNothing : findsOneWidget,
        );
        if (!reduced) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/check_in_replay_dark.png'),
          );
        }
        expect(
          tester.widget<IconButton>(_iconButton('Next day')).onPressed,
          isNull,
        );
        await tester.fling(
          find.text('November 2026'),
          const Offset(130, 0),
          450,
        );
        await tester.pumpAndSettle();
        expect(find.text('No check-in recorded'), findsOneWidget);
        expect(find.text('Absent'), findsNothing);
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();
        expect(find.text('Absent'), findsOneWidget);
        expect(
          tester.widget<IconButton>(_iconButton('Previous day')).onPressed,
          isNull,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('support feedback morphs and opens only a user-reviewed draft', (
    tester,
  ) async {
    final drafts = _captureDrafts(tester, result: 'cancelled');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await _support(tester);
    final tile = find.widgetWithText(ListTile, 'App feedback');
    final label = tester.widget<Text>(
      find.descendant(of: tile, matching: find.text('App feedback')),
    );
    expect(label.style?.fontFamily, AppTypography.fontFamily);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(portal.FeedbackInteraction), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/support_feedback_light.png'),
    );
    await tester.tap(find.byIcon(Icons.thumb_up_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Selected'), findsOneWidget);
    expect(drafts, isEmpty);
    await tester.tap(find.text('Open email draft'));
    await tester.pumpAndSettle();
    expect(drafts.single['recipients'], [AppInfo.supportEmail]);
    expect(drafts.single['body'], 'App feedback: Positive');
    expect(find.textContaining('Could not open email'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Open email draft'),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'feature and issue drafts have their own subjects; support opens the project',
    (tester) async {
      final launches = _captureLaunches(tester);
      final drafts = _captureDrafts(tester);
      await _support(tester);
      for (final topic in ['Suggest a feature', 'Report an issue']) {
        await tester.tap(find.widgetWithText(ListTile, topic));
        await tester.pumpAndSettle();
        final send = find.widgetWithText(FilledButton, 'Open email draft');
        expect(tester.widget<FilledButton>(send).onPressed, isNull);
        await tester.enterText(
          find.byType(TextField),
          'Sample text with spaces & punctuation.',
        );
        await tester.ensureVisible(send);
        await tester.pumpAndSettle();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(drafts.last['subject'], 'Attendance: $topic');
        expect(drafts.last['body'], 'Sample text with spaces & punctuation.');
        Navigator.of(tester.element(send)).pop();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.widgetWithText(ListTile, 'Support the developer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View on GitHub'));
      await tester.pumpAndSettle();
      expect(launches.last.toString(), AppInfo.sourceRepository);
    },
  );

  testWidgets('when email is unavailable the draft is retained and copyable', (
    tester,
  ) async {
    final drafts = _captureDrafts(tester, available: false);
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _support(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Report an issue'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My draft stays here.');
    final open = find.widgetWithText(FilledButton, 'Open email draft');
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(open).onPressed, isNotNull);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(drafts, isEmpty);
    expect(find.textContaining(AppInfo.supportEmail), findsOneWidget);
    expect(find.text('My draft stays here.'), findsOneWidget);
    final copy = find.text('Copy draft');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(
      copied,
      'To: ${AppInfo.supportEmail}\nSubject: Attendance: Report an issue\n\nMy draft stays here.',
    );
  });
}

Future<void> _support(WidgetTester tester) => tester.pumpWidget(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.theme,
    home: const Scaffold(body: SingleChildScrollView(child: SupportSection())),
  ),
);

Finder _iconButton(String tooltip) => find.byWidgetPredicate(
  (widget) => widget is IconButton && widget.tooltip == tooltip,
);

List<Uri> _captureLaunches(WidgetTester tester) {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final messenger = tester.binding.defaultBinaryMessenger;
  final launches = <Uri>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, 'launch');
    launches.add(Uri.parse(call.arguments['url'] as String));
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return launches;
}

List<Map<Object?, Object?>> _captureDrafts(
  WidgetTester tester, {
  bool available = true,
  String result = 'unknown',
}) {
  const channel = MethodChannel('flutter_email_sender');
  final messenger = tester.binding.defaultBinaryMessenger;
  final drafts = <Map<Object?, Object?>>[];
  messenger.setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'getCapabilities') return {'canSend': available};
    expect(call.method, 'send');
    drafts.add(call.arguments as Map<Object?, Object?>);
    return result;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return drafts;
}
