import 'package:flutter/material.dart';

/// Visually group actions without shrinking their individual touch targets.
class ToolbarActions extends StatelessWidget {
  const ToolbarActions({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Material(
        color: colors.surfaceContainerHigh,
        shape: const StadiumBorder(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final child in children) _PressFeedback(child: child),
          ],
        ),
      ),
    );
  }
}

class _PressFeedback extends StatefulWidget {
  const _PressFeedback({required this.child});
  final Widget child;

  @override
  State<_PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<_PressFeedback> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _down && !reduce ? 0.82 : 1),
        duration: reduce
            ? Duration.zero
            : Duration(milliseconds: _down ? 75 : 240),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        builder: (_, scale, child) => Transform.scale(
          scale: scale,
          transformHitTests: false,
          child: child,
        ),
        child: SizedBox.square(dimension: 48, child: widget.child),
      ),
    );
  }
}
