import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Ultra-smooth, zero-lag 360° frame scrubber with ValueNotifier updates,
/// eager horizontal gesture capture (never stolen by parent PageView),
/// 2-pass background precaching, and smooth momentum inertia.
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

  late final ValueNotifier<double> _framePos = ValueNotifier<double>(0.0);
  late final AnimationController _inertiaController;
  bool _precacheStarted = false;
  bool _dragging = false;
  double _velocityFramesPerSec = 0.0;
  double _lastTickSec = 0.0;
  double _viewportWidth = 600.0;

  @override
  void initState() {
    super.initState();
    _inertiaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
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
    // Pass 1: every 4th frame (90 frames) in small parallel batches for instant 60fps scrubbing.
    final pass1 = <int>[];
    for (var i = 1; i <= _totalFrames; i += 4) {
      pass1.add(i);
    }
    for (var start = 0; start < pass1.length; start += 6) {
      if (!mounted) return;
      final end = (start + 6).clamp(0, pass1.length);
      await Future.wait([
        for (var j = start; j < end; j++)
          precacheImage(
            AssetImage(
              '${widget.framePrefix}${pass1[j].toString().padLeft(3, '0')}.webp',
            ),
            context,
          ),
      ]);
    }
    // Pass 2: remaining frames in gentle batches so low-end devices stay responsive.
    for (var i = 1; i <= _totalFrames; i++) {
      if (!mounted) return;
      if (i % 4 == 1) continue;
      final padded = i.toString().padLeft(3, '0');
      await precacheImage(
        AssetImage('${widget.framePrefix}$padded.webp'),
        context,
      );
      if (i % 8 == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 6));
      }
    }
  }

  void _advanceByPixels(double dx) {
    final width = _viewportWidth > 120 ? _viewportWidth : 600.0;
    final deltaFrames = (dx / width) * _totalFrames * 1.15;
    var next = (_framePos.value + deltaFrames) % _totalFrames;
    if (next < 0) next += _totalFrames;
    _framePos.value = next;
  }

  void _onInertiaTick() {
    final nowSec = _inertiaController.value * 0.95;
    final dt = (nowSec - _lastTickSec).clamp(0.0, 0.05);
    _lastTickSec = nowSec;
    final t = 1.0 - _inertiaController.value;
    final decay = t * t; // smooth quadratic ease-out
    var next =
        (_framePos.value + _velocityFramesPerSec * decay * dt) % _totalFrames;
    if (next < 0) next += _totalFrames;
    _framePos.value = next;
  }

  @override
  void dispose() {
    _inertiaController.dispose();
    _framePos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _viewportWidth = constraints.maxWidth;
          return RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              HorizontalDragGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                      HorizontalDragGestureRecognizer>(
                () => HorizontalDragGestureRecognizer(debugOwner: this),
                (HorizontalDragGestureRecognizer instance) {
                  instance
                    ..onStart = (_) {
                      _dragging = true;
                      _inertiaController.stop();
                    }
                    ..onUpdate = (DragUpdateDetails details) {
                      _advanceByPixels(details.delta.dx);
                    }
                    ..onEnd = (DragEndDetails details) {
                      _dragging = false;
                      final vx = details.velocity.pixelsPerSecond.dx;
                      if (vx.abs() > 30) {
                        final width =
                            _viewportWidth > 120 ? _viewportWidth : 600.0;
                        _velocityFramesPerSec =
                            ((vx / width) * _totalFrames * 0.55)
                                .clamp(-320.0, 320.0);
                        _lastTickSec = 0.0;
                        _inertiaController.forward(from: 0.0);
                      }
                    }
                    ..onCancel = () {
                      _dragging = false;
                    };
                },
              ),
            },
            child: ValueListenableBuilder<double>(
              valueListenable: _framePos,
              builder: (context, pos, _) {
                final frameIndex =
                    (pos.round() % _totalFrames + _totalFrames) % _totalFrames +
                        1;
                final padded = frameIndex.toString().padLeft(3, '0');
                return Image.asset(
                  '${widget.framePrefix}$padded.webp',
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  filterQuality:
                      _dragging ? FilterQuality.low : FilterQuality.medium,
                );
              },
            ),
          );
        },
      ),
    );
  }
}
