import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

const _poster = Image(
  key: ValueKey('sign-in-afterglow'),
  image: AssetImage('assets/rive/afterglow-still.webp'),
  fit: BoxFit.fill,
);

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
    final mobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final showMotion = mobile && !MediaQuery.disableAnimationsOf(context);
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
                child: showMotion
                    ? _AfterglowLoop(
                        visible:
                            TickerMode.valuesOf(context).enabled &&
                            ModalRoute.isCurrentOf(context) != false,
                      )
                    : _poster,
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

// Afterglow uses GPU Canvas, which the stable Rive Flutter runtime cannot
// render. Play the local export on mobile without two animated layers.
class _AfterglowLoop extends StatefulWidget {
  const _AfterglowLoop({required this.visible});

  final bool visible;

  @override
  State<_AfterglowLoop> createState() => _AfterglowLoopState();
}

class _AfterglowLoopState extends State<_AfterglowLoop> {
  VideoPlayerController? _player;
  late final AppLifecycleListener _lifecycle;
  bool _ready = false;
  bool _showFrame = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (_) {
        unawaited(_syncPlayback());
      },
    );
    unawaited(_open());
  }

  Future<void> _open() async {
    final player = _player = VideoPlayerController.asset(
      'assets/rive/afterglow-loop.mp4',
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true,
        // This widget already controls both lifecycle and route visibility.
        allowBackgroundPlayback: true,
      ),
    )..addListener(_onVideoChanged);
    try {
      await player.initialize();
      if (!mounted || _player != player) return;
      await player.setLooping(true);
      if (!mounted || _player != player) return;
      _ready = true;
      await _syncPlayback();
    } catch (_) {
      if (mounted && _player == player) _failed();
    }
  }

  Future<void> _syncPlayback() async {
    final player = _player;
    if (!_ready || player == null) return;
    final shouldPlay =
        widget.visible &&
        _lifecycle.binding.lifecycleState == AppLifecycleState.resumed;
    try {
      if (shouldPlay == player.value.isPlaying) return;
      if (shouldPlay) {
        await player.play();
      } else {
        await player.pause();
      }
    } catch (_) {
      if (mounted && _player == player) _failed();
    }
  }

  void _onVideoChanged() {
    final value = _player!.value;
    if (value.hasError) {
      _failed();
    } else if (!_showFrame && value.position > Duration.zero) {
      setState(() => _showFrame = true);
    }
  }

  void _failed() {
    final player = _player!;
    player.removeListener(_onVideoChanged);
    setState(() => _player = null);
    unawaited(player.dispose());
  }

  @override
  void didUpdateWidget(covariant _AfterglowLoop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) unawaited(_syncPlayback());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    final player = _player;
    if (player != null) {
      player.removeListener(_onVideoChanged);
      unawaited(player.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    if (!_showFrame || player == null) return _poster;
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(
        size: player.value.size,
        child: VideoPlayer(player),
      ),
    );
  }
}
