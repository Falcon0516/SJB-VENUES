import 'dart:async';

import 'package:flutter/material.dart';

/// Buttery-smooth 360° frame scrubber with background precaching and inertia glide.
class SjbGallery360Embed extends StatefulWidget {
  const SjbGallery360Embed({
    this.framePrefix =
        'assets/sjb_gallery_360/sjb_gallery_360_hq/frames/frame_',
    this.totalFrames = 360,
    super.key,
  });

  final String framePrefix;
  final int totalFrames;

  @override
  State<SjbGallery360Embed> createState() => _SjbGallery360EmbedState();
}

class _SjbGallery360EmbedState extends State<SjbGallery360Embed>
    with SingleTickerProviderStateMixin {
  int get _totalFrames => widget.totalFrames;

  double _framePos = 0.0; // 0.0 .. 359.999
  bool _precacheStarted = false;
  late final AnimationController _inertiaController;
  double _velocityFramesPerSec = 0.0;
  double _lastTickSec = 0.0;

  @override
  void initState() {
    super.initState();
    _inertiaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..addListener(_onInertiaTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precacheStarted) {
      _precacheStarted = true;
      unawaited(_precacheFrames());
    }
  }

  Future<void> _precacheFrames() async {
    // Pass 1: every 6th frame (60 frames) so scrubbing is immediately smooth.
    for (var i = 1; i <= _totalFrames; i += 6) {
      if (!mounted) return;
      final padded = i.toString().padLeft(3, '0');
      await precacheImage(
        AssetImage(
          '${widget.framePrefix}$padded.webp',
        ),
        context,
      );
    }
    // Pass 2: remaining frames in small batches so low-end devices stay responsive.
    for (var i = 1; i <= _totalFrames; i++) {
      if (!mounted) return;
      if (i % 6 == 1) continue;
      final padded = i.toString().padLeft(3, '0');
      await precacheImage(
        AssetImage(
          '${widget.framePrefix}$padded.webp',
        ),
        context,
      );
      if (i % 12 == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }
    }
  }

  void _onInertiaTick() {
    final nowSec = _inertiaController.value * 0.9;
    final dt = (nowSec - _lastTickSec).clamp(0.0, 0.05);
    _lastTickSec = nowSec;
    final decay = 1.0 - _inertiaController.value;
    setState(() {
      _framePos =
          (_framePos + _velocityFramesPerSec * decay * dt) % _totalFrames;
      if (_framePos < 0) _framePos += _totalFrames;
    });
  }

  @override
  void dispose() {
    _inertiaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frameIndex = (_framePos.round() % _totalFrames + _totalFrames) % _totalFrames + 1;
    final padded = frameIndex.toString().padLeft(3, '0');

    return RepaintBoundary(
      child: GestureDetector(
        onHorizontalDragStart: (_) => _inertiaController.stop(),
        onHorizontalDragUpdate: (details) {
          setState(() {
            _framePos = (_framePos + details.delta.dx * 0.45) % _totalFrames;
            if (_framePos < 0) _framePos += _totalFrames;
          });
        },
        onHorizontalDragEnd: (details) {
          final vx = details.velocity.pixelsPerSecond.dx;
          if (vx.abs() > 40) {
            _velocityFramesPerSec = (vx * 0.12).clamp(-240.0, 240.0);
            _lastTickSec = 0.0;
            _inertiaController.forward(from: 0.0);
          }
        },
        child: Image.asset(
          '${widget.framePrefix}$padded.webp',
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}
