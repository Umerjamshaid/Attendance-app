import 'package:attendance/screens/login/sign_in_backdrop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Afterglow stays behind the controls and honors motion settings',
    (tester) async {
      var taps = 0;
      Future<void> show({bool reduced = false, double keyboard = 0}) async {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: reduced,
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: SignInBackdrop(
                  keyboardInset: keyboard,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: TextButton(
                      onPressed: () => taps++,
                      child: const Text('Sign in'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      const artKey = ValueKey('sign-in-afterglow');
      final backdrop = find.byKey(artKey);
      String asset() =>
          (tester.widget<Image>(find.byKey(artKey)).image as AssetImage)
              .assetName;
      await show();
      expect(asset(), 'assets/rive/afterglow-motion.webp');
      final fullScreen = tester.getRect(find.byType(Scaffold));
      expect(tester.getRect(backdrop), fullScreen);
      expect(
        tester
            .getRect(find.byKey(artKey))
            .contains(tester.getCenter(find.text('Sign in'))),
        isTrue,
      );
      await tester.tap(find.text('Sign in'));
      expect(taps, 1);
      await show(reduced: true);
      expect(asset(), 'assets/rive/afterglow-still.webp');
      await show(keyboard: 260);
      expect(asset(), 'assets/rive/afterglow-still.webp');
      expect(tester.getRect(backdrop), fullScreen);
    },
  );
}
