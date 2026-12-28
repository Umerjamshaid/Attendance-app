import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Keep the hit area stationary while the contents respond to the press.
class ProfilePress extends StatefulWidget {
  const ProfilePress({super.key, required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  State<ProfilePress> createState() => _ProfilePressState();
}

class _ProfilePressState extends State<ProfilePress> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final action = widget.onTap;
    final still = MediaQuery.disableAnimationsOf(context);
    return InkWell(
      onTap: action == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              action();
            },
      onHighlightChanged: (pressed) {
        if (mounted && pressed != _pressed) setState(() => _pressed = pressed);
      },
      child: still
          ? widget.child
          : AnimatedScale(
              duration: Duration(milliseconds: _pressed ? 85 : 320),
              curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
              scale: _pressed ? .97 : 1,
              child: widget.child,
            ),
    );
  }
}
