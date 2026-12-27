import 'package:attendance/screens/profile/release_stamp.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('release stamp plays once and skips motion when requested', (
    tester,
  ) async {
    Widget preview(bool still) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: const Center(child: SizedBox(width: 350, child: ReleaseStamp())),
      ),
    );
    await tester.pumpWidget(preview(false));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(preview(true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
