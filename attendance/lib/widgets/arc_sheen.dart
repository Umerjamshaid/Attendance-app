import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// A paint-only accent. The ring underneath stays visible without the shader.
class ArcSheen extends StatefulWidget {
  const ArcSheen({
    super.key,
    required this.center,
    required this.radius,
    required this.width,
    required this.heading,
    required this.color,
    required this.opacity,
    this.start = 0,
    this.sweep = 2 * math.pi,
  });

  final Offset center;
  final double radius;
  final double width;
  final double heading;
  final Color color;
  final double opacity;
  final double start;
  final double sweep;

  @override
  State<ArcSheen> createState() => _ArcSheenState();
}

class _ArcSheenState extends State<ArcSheen> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/arc_sheen.frag',
      );
      if (mounted) setState(() => _shader = program.fragmentShader());
    } catch (_) {
      // An optional visual effect must not block rendering the control.
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null || widget.opacity <= 0 || widget.radius <= 0) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _ArcPaint(shader, widget)),
      ),
    );
  }
}

class _ArcPaint extends CustomPainter {
  const _ArcPaint(this.shader, this.arc);

  final ui.FragmentShader shader;
  final ArcSheen arc;

  @override
  void paint(Canvas canvas, Size size) {
    final color = arc.color;
    final alpha = color.a * arc.opacity;
    shader
      ..setFloat(0, arc.center.dx)
      ..setFloat(1, arc.center.dy)
      ..setFloat(2, arc.radius)
      ..setFloat(3, arc.width / 2)
      ..setFloat(4, math.cos(arc.heading))
      ..setFloat(5, math.sin(arc.heading))
      ..setFloat(6, color.r * alpha)
      ..setFloat(7, color.g * alpha)
      ..setFloat(8, color.b * alpha)
      ..setFloat(9, alpha);
    canvas.drawArc(
      Rect.fromCircle(center: arc.center, radius: arc.radius),
      arc.start,
      arc.sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = arc.width
        ..strokeCap = StrokeCap.round
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_ArcPaint oldDelegate) => oldDelegate.arc != arc;
}
