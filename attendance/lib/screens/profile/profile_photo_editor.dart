import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/app_icons.dart';
import '../../models/employees_model.dart';
import '../../providers/profile_provider.dart';
import '../../services/company_backend.dart';
import '../../services/profile_media.dart';
import '../../widgets/profile_image.dart';

class ProfilePhotoEditor extends StatefulWidget {
  const ProfilePhotoEditor({
    super.key,
    required this.profile,
    required this.user,
    required this.active,
  });
  final ProfileProvider profile;
  final Employee user;
  final bool Function() active;

  @override
  State<ProfilePhotoEditor> createState() => _ProfilePhotoEditorState();
}

class _ProfilePhotoEditorState extends State<ProfilePhotoEditor> {
  static const _side = 192.0;
  final _transform = TransformationController();
  XFile? _file;
  ui.Image? _image;
  Uint8List? _animated;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _image?.dispose();
    _transform.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!widget.active()) {
        throw const CompanyException('Reopen your profile to edit this photo.');
      }
      await work();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is CompanyException
              ? e.message
              : 'Could not update the photo. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(ImageSource source) => _run(() async {
    final file = await widget.profile.chooseAvatar(source);
    if (file == null || !mounted) return;
    if (await file.length() > ProfileImageFormat.maxBytes) {
      throw const CompanyException('Choose an image no larger than 5 MB.');
    }
    final bytes = await file.readAsBytes();
    ProfileImageFormat.fromBytes(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (w, h) => w >= h
          ? ui.TargetImageSize(width: math.min(w, 1600))
          : ui.TargetImageSize(height: math.min(h, 1600)),
    );
    try {
      // Keep animated images intact instead of uploading a single frame.
      final frame = codec.frameCount > 1
          ? null
          : (await codec.getNextFrame()).image;
      if (!mounted || !widget.active()) {
        frame?.dispose();
        return;
      }
      _image?.dispose();
      _image = frame;
      _animated = frame == null ? bytes : null;
      _file = file;
      _center();
    } finally {
      codec.dispose();
    }
  });

  double get _scale => _side / math.min(_image!.width, _image!.height);

  void _center() {
    final image = _image;
    if (image == null) return;
    _transform.value = Matrix4.translationValues(
      (_side - image.width * _scale) / 2,
      (_side - image.height * _scale) / 2,
      0,
    );
  }

  Future<Uint8List> _crop(ui.Image image) async {
    final start = _transform.toScene(Offset.zero) / _scale;
    final end = _transform.toScene(const Offset(_side, _side)) / _scale;
    final source = Rect.fromPoints(start, end);
    final pixels = source.shortestSide.round().clamp(1, 640);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, pixels.toDouble(), pixels.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    try {
      final output = await picture.toImage(pixels, pixels);
      try {
        final data = await output.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      } finally {
        output.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  Future<void> _save() => _run(() async {
    final crop = _image == null ? null : await _crop(_image!);
    if (!mounted || !widget.active()) return;
    await widget.profile.saveAvatar(widget.user.id, _file!, crop: crop);
    if (mounted) Navigator.pop(context, true);
  });

  Widget _preview(BuildContext context) {
    final image = _image;
    if (image != null) {
      return InteractiveViewer(
        transformationController: _transform,
        constrained: false,
        maxScale: 4,
        child: RawImage(
          image: image,
          width: image.width * _scale,
          height: image.height * _scale,
          fit: BoxFit.fill,
        ),
      );
    }
    final width = profileDecodeWidth(context, _side);
    if (_animated != null) {
      return Image.memory(_animated!, cacheWidth: width, fit: BoxFit.cover);
    }
    final path = widget.profile.pfpPath ?? widget.user.avatarUrl;
    const fallback = Center(child: Icon(AppIcons.camera, size: 44));
    if (path == null || path.isEmpty) return fallback;
    return Image(
      image: profileImageProvider(
        path,
        width: width,
        viewer: widget.profile.imageViewer,
        refresh: widget.profile.backend?.refreshProfileImage,
      ),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Profile photo',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: ClipOval(
                  child: ColoredBox(
                    color: colors.surfaceContainerHigh,
                    child: SizedBox.square(
                      dimension: _side,
                      child: IgnorePointer(
                        ignoring: _busy,
                        child: TweenAnimationBuilder<double>(
                          key: ObjectKey(_file),
                          tween: Tween(begin: still ? 1.0 : .88, end: 1.0),
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutBack,
                          builder: (_, scale, child) =>
                              Transform.scale(scale: scale, child: child),
                          child: _preview(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_image != null)
                TextButton.icon(
                  onPressed: _busy ? null : _center,
                  icon: const Icon(AppIcons.refresh),
                  label: const Text('Reset crop'),
                ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(AppIcons.camera),
                    label: const Text('Camera'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(AppIcons.photoPlus),
                    label: const Text('Gallery'),
                  ),
                ],
              ),
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: TextStyle(color: colors.error)),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy || _file == null ? null : _save,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save photo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
