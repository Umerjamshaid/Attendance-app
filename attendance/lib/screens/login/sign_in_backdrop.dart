import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rive/rive.dart' as rive;

const _poster = Image(
  key: ValueKey('sign-in-afterglow'),
  image: AssetImage('assets/rive/afterglow-still.webp'),
  fit: BoxFit.fill,
);

class AfterglowArt extends StatelessWidget {
  const AfterglowArt({super.key, this.play = true});
  final bool play;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        !(Platform.isAndroid || Platform.isIOS) ||
        MediaQuery.disableAnimationsOf(context)) {
      return _poster;
    }
    return _AfterglowLoop(
      visible:
          play &&
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.isCurrentOf(context) != false,
    );
  }
}

class SignInBackdrop extends StatelessWidget {
  const SignInBackdrop({
    super.key,
    required this.child,
    this.keyboardInset = 0,
  });

  final Widget child;
  final double keyboardInset;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ExcludeSemantics(
              // Map the signed file's warm stops to Buzz silver, blue and ink.
              // Use the same transform for the reduced-motion still.
              child: const RepaintBoundary(
                child: ColorFiltered(
                  colorFilter: ColorFilter.matrix([
                    -.63,
                    .03,
                    1.98,
                    0,
                    -19,
                    .33,
                    -.48,
                    1.44,
                    0,
                    -18,
                    1.53,
                    -1.28,
                    .95,
                    0,
                    -14,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ]),
                  child: AfterglowArt(),
                ),
              ),
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0x88000000),
                    Color(0xff000000),
                  ],
                  stops: [0.24, 0.4, 0.68],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: keyboardInset),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

// The script drives its GPU canvas even when the timeline has settled.
final class _AfterglowController extends rive.RiveWidgetController {
  _AfterglowController(super.file)
    : super(artboardSelector: const rive.ArtboardNamed('Afterglow'));

  @override
  bool advance(double elapsedSeconds) {
    if (!active) return false;
    super.advance(elapsedSeconds.clamp(0.0, 0.05) * 1.75);
    return true;
  }
}

class _AfterglowLoop extends StatefulWidget {
  const _AfterglowLoop({required this.visible});
  final bool visible;

  @override
  State<_AfterglowLoop> createState() => _AfterglowLoopState();
}

class _AfterglowLoopState extends State<_AfterglowLoop> {
  _AfterglowController? _controller;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _syncPlayback());
    unawaited(_open());
  }

  Future<void> _open() async {
    rive.File? file;
    try {
      final result = await rive.RiveNative.init();
      if (!mounted || result is! rive.RiveNativeReady) return;
      file = await rive.File.asset(
        'assets/rive/afterglow.riv',
        riveFactory: rive.Factory.rive,
      );
      if (!mounted || file == null) return;
      final controller = _AfterglowController(file);
      setState(() => _controller = controller);
      _syncPlayback();
    } catch (error) {
      if (kDebugMode) debugPrint('Afterglow unavailable: $error');
    } finally {
      if (_controller == null) file?.dispose();
    }
  }

  void _syncPlayback() {
    final controller = _controller;
    if (controller == null) return;
    final active =
        widget.visible &&
        _lifecycle.binding.lifecycleState == AppLifecycleState.resumed;
    if (active != controller.active) controller.active = active;
  }

  @override
  void didUpdateWidget(_AfterglowLoop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) _syncPlayback();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller?.dispose();
    _controller?.file.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return _poster;
    return Stack(
      fit: StackFit.expand,
      children: [
        _poster,
        rive.RiveWidget(
          controller: controller,
          fit: rive.Fit.fill,
          keyboardFocus: false,
          renderResolution: const rive.RenderResolution.display(),
          drawOptimization: rive.DrawOptimization.alwaysDraw,
        ),
      ],
    );
  }
}
