import 'dart:math' as math;

import 'package:flutter/material.dart';

class ReleaseStamp extends StatelessWidget {
  const ReleaseStamp({super.key});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'New release delivered',
      image: true,
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: ColoredBox(
            color: colors.inverseSurface,
            child: AspectRatio(
              aspectRatio: 1.75,
              child: TweenAnimationBuilder<double>(
                key: ValueKey(still),
                tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
                duration: still
                    ? Duration.zero
                    : const Duration(milliseconds: 2100),
                builder: (_, t, _) =>
                    CustomPaint(painter: _Envelope(t, colors)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Envelope extends CustomPainter {
  const _Envelope(this.t, this.colors);
  final double t;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    double phase(double start, double end) =>
        ((t - start) / (end - start)).clamp(0.0, 1.0);
    final rise = Curves.easeOutBack.transform(phase(.12, .57));
    final stamp = Curves.easeOutBack.transform(phase(.54, .8));
    final ink = Paint()..isAntiAlias = true;
    final accent = colors.inversePrimary;
    final shade = Color.lerp(accent, Colors.black, .42)!;
    final paper = const Color(0xfffff5de);
    void box(Rect rect, double radius, Color color) => canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      ink..color = color,
    );
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.height / 200);
    canvas.translate(
      0,
      200 * (1 - Curves.easeOutCubic.transform(phase(0, .3))),
    );
    canvas.rotate(-.06);
    const sleeve = Rect.fromLTWH(-78, -5, 156, 88);
    box(sleeve, 14, shade);
    canvas.drawPath(
      Path()
        ..moveTo(-74, 0)
        ..lineTo(0, -56)
        ..lineTo(74, 0)
        ..close(),
      ink,
    );

    // Lift the punched timecard from behind the folded front.
    canvas.save();
    canvas.clipRect(const Rect.fromLTRB(-100, -110, 100, 70));
    canvas.translate(0, 66 * (1 - rise));
    canvas.rotate(.14 * rise);
    final ticket = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-57, -73, 114, 122),
          const Radius.circular(12),
        ),
      );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        ticket,
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, -73), radius: 9)),
      ),
      ink..color = paper,
    );
    for (var i = 0; i < 3; i++) {
      box(
        Rect.fromLTWH(-41, -46 + 15.0 * i, i == 0 ? 40 : 64, 6),
        3,
        i == 0 ? shade : const Color(0xffd9ceb8),
      );
    }
    canvas.restore();
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(sleeve, const Radius.circular(14)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-78, -5)
        ..lineTo(78, 83)
        ..lineTo(-78, 83)
        ..close(),
      ink..color = Color.lerp(shade, accent, .65)!,
    );
    canvas.drawPath(
      Path()
        ..moveTo(78, -5)
        ..lineTo(-78, 83)
        ..lineTo(78, 83)
        ..close(),
      ink..color = accent,
    );
    canvas.restore();
    if (stamp <= 0) return;
    canvas.save();
    canvas.translate(50, 5);
    canvas.scale(stamp);
    canvas.drawCircle(Offset.zero, 32, ink..color = paper);
    canvas.drawCircle(Offset.zero, 28, ink..color = const Color(0xff00695b));
    final tick =
        (Path()
              ..moveTo(-13, 0)
              ..lineTo(-4, 9)
              ..lineTo(14, -10))
            .computeMetrics()
            .first;
    canvas.drawPath(
      tick.extractPath(0, tick.length * phase(.65, .88)),
      Paint()
        ..color = paper
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    for (var i = 0; i < 6; i++) {
      final p = phase(.56 + i * .025, .87 + i * .025);
      canvas.save();
      canvas.translate(
        (i.isEven ? 1 : -1) * (92 + 19 * p + 12 * math.sin(i)),
        -45 + 42 * (i ~/ 2) - 18 * p,
      );
      canvas.rotate(p * math.pi / 2);
      canvas.scale((.6 + .5 * math.sin(math.pi * p)) * stamp);
      canvas.drawPath(
        Path()
          ..moveTo(0, -12)
          ..quadraticBezierTo(1, -1, 10, 0)
          ..quadraticBezierTo(1, 1, 0, 12)
          ..quadraticBezierTo(-1, 1, -10, 0)
          ..quadraticBezierTo(-1, -1, 0, -12),
        ink..color = i.isEven ? accent : colors.onInverseSurface,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Envelope old) => old.t != t || old.colors != colors;
}
