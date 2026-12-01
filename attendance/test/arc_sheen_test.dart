import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:attendance/widgets/arc_sheen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shader paints the moving highlight only on the arc', (
    tester,
  ) async {
    final boundary = GlobalKey();
    Future<void> mount(double heading, double opacity) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox.square(
              dimension: 100,
              child: ArcSheen(
                center: const Offset(50, 50),
                radius: 34,
                width: 12,
                heading: heading,
                color: Colors.white,
                opacity: opacity,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<List<int>> alphas() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(() async {
        final image = await render.toImage();
        try {
          final rgba = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          int alpha(int x, int y) =>
              rgba.getUint8((y * image.width + x) * 4 + 3);
          return [alpha(83, 50), alpha(50, 83), alpha(50, 50)];
        } finally {
          image.dispose();
        }
      }))!;
    }

    await mount(0, 1);
    final right = await alphas();
    expect(right, [greaterThan(200), 0, 0]);

    await mount(math.pi / 2, 1);
    final bottom = await alphas();
    expect(bottom, [0, greaterThan(200), 0]);

    await mount(math.pi / 2, 0);
    expect(await alphas(), [0, 0, 0]);
  });
}
