import 'package:flutter/material.dart';

/// Utility pages rise like Buzz's settings. Keep the native route in the
/// tree so predictive Back and the iOS edge gesture can drive it directly.
class ProfileRoute<T> extends MaterialPageRoute<T> {
  ProfileRoute({required super.builder}) : super(allowSnapshotting: false);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final gesture = popGestureInProgress;
    final still = MediaQuery.disableAnimationsOf(context);
    final position = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(gesture || still ? kAlwaysCompleteAnimation : animation);
    return super.buildTransitions(
      context,
      gesture ? animation : kAlwaysCompleteAnimation,
      secondaryAnimation,
      SlideTransition(position: position, child: child),
    );
  }
}
