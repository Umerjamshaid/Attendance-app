import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:rive/rive.dart' as rive;

class SignInBackdrop extends StatelessWidget {
  const SignInBackdrop({
    super.key,
    required this.child,
    this.keyboardVisible = false,
  });

  final Widget child;
  final bool keyboardVisible;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.scaffoldBackgroundColor;
    final canMove =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false &&
        !keyboardVisible;
    final mobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: ExcludeSemantics(
            child: Align(
              alignment: Alignment.topCenter,
              child: FractionallySizedBox(
                widthFactor: 1,
                heightFactor: .53,
                alignment: Alignment.topCenter,
                child: RepaintBoundary(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        canMove
                            ? 'assets/rive/afterglow-motion.webp'
                            : 'assets/rive/afterglow-still.webp',
                        key: const ValueKey('sign-in-afterglow'),
                        fit: BoxFit.fill,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      // The baked pass remains visible even if GPU Canvas
                      // initializes but draws only a flat frame on this device.
                      if (canMove && mobile)
                        const Opacity(opacity: .35, child: _LiveAfterglow()),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0, .25, .71, .94],
                            colors: [
                              surface.withValues(
                                alpha: theme.brightness == Brightness.dark
                                    ? .52
                                    : .05,
                              ),
                              surface.withValues(
                                alpha: theme.brightness == Brightness.dark
                                    ? .59
                                    : .32,
                              ),
                              surface.withValues(alpha: .96),
                              surface,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(child: child),
      ],
    );
  }
}

class _LiveAfterglow extends StatefulWidget {
  const _LiveAfterglow();

  @override
  State<_LiveAfterglow> createState() => _LiveAfterglowState();
}

class _LiveAfterglowState extends State<_LiveAfterglow> {
  rive.File? _file;
  rive.RiveWidgetController? _controller;
  rive.ViewModelInstance? _binding;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    rive.File? file;
    rive.RiveWidgetController? controller;
    rive.ViewModelInstance? binding;
    try {
      if (!await rive.RiveNative.init() || !mounted) return;
      file = await rive.File.asset(
        'assets/rive/afterglow.riv',
        riveFactory: rive.Factory.rive,
      );
      if (!mounted || file == null) return;
      controller = rive.RiveWidgetController(
        file,
        artboardSelector: const rive.ArtboardNamed('Afterglow'),
        stateMachineSelector: const rive.StateMachineNamed('Playback'),
      );
      binding = controller.dataBind(rive.DataBind.auto());
      setState(() {
        _file = file;
        _controller = controller;
        _binding = binding;
      });
    } catch (_) {
      // Login and the local artwork must remain usable without the renderer.
    } finally {
      if (_file == null) {
        controller?.dispose();
        binding?.dispose();
        file?.dispose();
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _binding?.dispose();
    _file?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return controller == null
        ? const SizedBox.shrink()
        : rive.RiveWidget(
            controller: controller,
            fit: rive.Fit.cover,
            alignment: Alignment.topCenter,
          );
  }
}
