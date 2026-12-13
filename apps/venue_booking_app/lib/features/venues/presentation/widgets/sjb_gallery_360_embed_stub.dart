import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Ultra-smooth, zero-lag 360° frame scrubber:
/// - Supports both touch/mouse drag AND Mac/desktop trackpad 2-finger scroll
/// - Uses ResizeImage + expanded ImageCache so frames stay decoded in RAM (zero eviction lag)
/// - ValueNotifier updates only the Image leaf (zero parent rebuilds)
/// - Eager HorizontalDragGestureRecognizer prevents parent PageView gesture theft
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
  int _decodeWidth = 960;

  @override
  void initState() {
    super.initState();
    // Ensure Flutter's ImageCache doesn't evict decoded 360° frames mid-rotation.
    final cache = PaintingBinding.instance.imageCache;
    if (cache.maximumSize < 1500) cache.maximumSize = 1500;
    if (cache.maximumSizeBytes < 512 * 1024 * 1024) {
      cache.maximumSizeBytes = 512 * 1024 * 1024;
    }
    _inertiaController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..addListener(_onInertiaTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mqWidth = MediaQuery.sizeOf(context).width;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    _decodeWidth = (mqWidth * dpr).round().clamp(720, 1280);
    if (!_precacheStarted) {
      _precacheStarted = true;
      unawaited(_precacheFrames());
    }
  }

  ImageProvider _providerFor(int frameIndex) {
    final padded = frameIndex.toString().padLeft(3, '0');
    return ResizeImage.resizeIfNeeded(
      _decodeWidth,
      null,
      AssetImage('${widget.framePrefix}$padded.webp'),
    );
  }

  Future<void> _precacheFrames() async {
    // Pass 1: every 4th frame (90 frames) in parallel batches for instant smooth start.
    final pass1 = <int>[];
    for (var i = 1; i <= _totalFrames; i += 4) {
      pass1.add(i);
    }
    for (var start = 0; start < pass1.length; start += 8) {
      if (!mounted) return;
      final end = (start + 8).clamp(0, pass1.length);
      await Future.wait([
        for (var j = start; j < end; j++)
          precacheImage(_providerFor(pass1[j]), context),
      ]);
    }
    // Pass 2: every 2nd remaining frame so all 180 even frames are hot in RAM.
    for (var i = 3; i <= _totalFrames; i += 4) {
      if (!mounted) return;
      await precacheImage(_providerFor(i), context);
      if (i % 16 == 3) {
        await Future<void>.delayed(const Duration(milliseconds: 4));
      }
    }
    // Pass 3: remaining odd frames in gentle batches without blocking UI frames.
    for (var i = 2; i <= _totalFrames; i += 2) {
      if (!mounted) return;
      await precacheImage(_providerFor(i), context);
      if (i % 12 == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 8));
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
    final decay = t * t;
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
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (PointerSignalEvent event) {
              if (event is PointerScrollEvent) {
                final dx = event.scrollDelta.dx.abs() >= event.scrollDelta.dy.abs()
                    ? -event.scrollDelta.dx
                    : -event.scrollDelta.dy;
                if (dx.abs() > 0.1) {
                  _inertiaController.stop();
                  _advanceByPixels(dx * 0.75);
                }
              }
            },
            child: RawGestureDetector(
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
                      (pos.round() % _totalFrames + _totalFrames) %
                              _totalFrames +
                          1;
                  return Image(
                    image: _providerFor(frameIndex),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    filterQuality:
                        _dragging ? FilterQuality.low : FilterQuality.medium,
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
