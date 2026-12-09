import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rive/rive.dart' as rive;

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
    final canMove =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false &&
        keyboardInset == 0;
    final mobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: const Color(0xff181d11),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ExcludeSemantics(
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
                    if (canMove && mobile)
                      // Blank GPU frames reveal the fallback. Afterglow's
                      // darkest authored colors remain fully opaque.
                      const ColorFiltered(
                        colorFilter: ColorFilter.matrix([
                          1,
                          0,
                          0,
                          0,
                          0,
                          0,
                          1,
                          0,
                          0,
                          0,
                          0,
                          0,
                          1,
                          0,
                          0,
                          6,
                          6,
                          6,
                          0,
                          0,
                        ]),
                        child: _LiveAfterglow(),
                      ),
                  ],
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
            fit: rive.Fit.fill,
            alignment: Alignment.topCenter,
          );
  }
}
