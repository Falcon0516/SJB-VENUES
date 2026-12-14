import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:design_system/design_system.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Descriptor for an embedded 360° venue panorama sequence.
@immutable
class Venue360Spec {
  const Venue360Spec({
    required this.id,
    required this.title,
    required this.framePathPrefix,
    this.frameExtension = '.webp',
    this.totalFrames = 360,
    this.framePadWidth = 3,
  });

  final String id;
  final String title;
  final String framePathPrefix;
  final String frameExtension;
  final int totalFrames;
  final int framePadWidth;

  String assetForFrame(int oneBasedIndex) {
    final safe = ((oneBasedIndex - 1) % totalFrames + totalFrames) % totalFrames + 1;
    final padded = safe.toString().padLeft(framePadWidth, '0');
    return '$framePathPrefix$padded$frameExtension';
  }
}

/// Resolves the bundled 360° panorama sequence for supported campus venues.
Venue360Spec? resolveVenue360Spec({
  required String slug,
  required String name,
  String? category,
}) {
  final normSlug = slug.trim().toLowerCase();
  final normName = name.trim().toLowerCase();
  final normCategory = (category ?? '').trim().toLowerCase();

  if (normSlug.contains('auditorium') || normName.contains('auditorium')) {
    return Venue360Spec(
      id: 'auditorium-360',
      title: '$name — 360° View',
      framePathPrefix: 'assets/auditorium_360/frames/frame_',
    );
  }
  if (normSlug.contains('gallery') || normName.contains('gallery')) {
    return Venue360Spec(
      id: 'sjb-gallery-360',
      title: '$name — 360° View',
      framePathPrefix: 'assets/sjb_gallery_360/frames/frame_',
      frameExtension: '.jpg',
    );
  }
  if (normSlug == 'csc-seminar-hall' ||
      normSlug == 'cse-seminar-hall' ||
      normName.contains('csc seminar') ||
      normName.contains('cse seminar')) {
    return Venue360Spec(
      id: 'csc-seminar-360',
      title: '$name — 360° View',
      framePathPrefix:
          'assets/csc_seminar_360/sjbit_seminar_hall_full360/frames/frame_',
    );
  }
  if (normCategory == 'outdoor' ||
      normSlug.contains('outdoor') ||
      normSlug.contains('open-ground') ||
      normName.contains('outdoor') ||
      normName.contains('open ground') ||
      normName.contains('cricket')) {
    return Venue360Spec(
      id: 'outdoor-360',
      title: '$name — 360° View',
      framePathPrefix: 'assets/open_ground_360/frames/frame_',
    );
  }
  if (normSlug == 'dept-seminar-hall' ||
      normSlug == 'ise-seminar-hall' ||
      normName.contains('ise') ||
      normName.contains('department seminar')) {
    return Venue360Spec(
      id: 'ise-seminar-360',
      title: '$name — 360° View',
      framePathPrefix:
          'assets/ise_seminar_360/SJBIT_CSEISE_block10_full360/frames/frame_',
      totalFrames: 350,
    );
  }
  if (normSlug == 'indoor-stadium' ||
      normCategory == 'sports' ||
      normName.contains('indoor') ||
      normName.contains('badminton')) {
    return Venue360Spec(
      id: 'indoor-stadium-360',
      title: '$name — 360° View',
      framePathPrefix:
          'assets/indoor_stadium_360/sjbit_indoor_badminton_complete_360_flutter/frames/frame_',
      totalFrames: 350,
    );
  }
  return null;
}

/// Zero-lag pure-Flutter interactive 360° panorama scrubber.
///
/// Uses a two-tier widget-owned GPU [ui.Image] pool (pinned stride-5 anchors
/// across all 360° plus a sliding 1° LRU ring buffer with stale-decode pruning)
/// and [ValueNotifier]-driven [CustomPaint] so horizontal touch drags track the
/// finger 1:1 with zero `ImageCache` eviction stutter or widget rebuild lag.
class Venue360Viewer extends StatefulWidget {
  const Venue360Viewer({
    required this.spec,
    this.isFullscreen = false,
    this.initialFrame = 0.0,
    this.onOpenFullscreen,
    super.key,
  });

  final Venue360Spec spec;
  final bool isFullscreen;
  final double initialFrame;
  final VoidCallback? onOpenFullscreen;

  static Future<void> openFullscreen(
    BuildContext context, {
    required Venue360Spec spec,
    double initialFrame = 0.0,
  }) {
    final c = context.colors;
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeCtx) => Scaffold(
          backgroundColor: c.navy950,
          body: SafeArea(
            child: Venue360Viewer(
              spec: spec,
              isFullscreen: true,
              initialFrame: initialFrame,
            ),
          ),
        ),
      ),
    );
  }

  @override
  State<Venue360Viewer> createState() => _Venue360ViewerState();
}

class _Venue360ViewerState extends State<Venue360Viewer>
    with SingleTickerProviderStateMixin {
  static const int _anchorStride = 2;
  static const int _coarseWaveStride = 12;
  static const int _maxDetailCacheFrames = 90;
  static const int _maxConcurrentDetailDecodes = 4;

  late final ValueNotifier<double> _framePos;
  late final ValueNotifier<int> _cacheRevision;
  late final Ticker _ticker;

  final Map<int, ui.Image> _anchorImages = <int, ui.Image>{};
  final LinkedHashMap<int, ui.Image> _detailLru =
      LinkedHashMap<int, ui.Image>();
  final Set<int> _pendingDetail = <int>{};
  final List<int> _detailQueue = <int>[];

  int _activeDetailDecodes = 0;
  int _lastDirection = 1;
  double _velocityFramesPerSec = 0;
  double _zoom = 1;
  bool _autoRotate = false;
  bool _isDragging = false;
  bool _anchorsReady = false;
  bool _disposed = false;
  Duration _lastTickerElapsed = Duration.zero;
  int _lastScheduledTarget = -1;

  int get _totalFrames => math.max(1, widget.spec.totalFrames);

  @override
  void initState() {
    super.initState();
    _framePos = ValueNotifier<double>(_wrapFrame(widget.initialFrame));
    _cacheRevision = ValueNotifier<int>(0);
    _ticker = createTicker(_onTick);
    unawaited(_warmAnchors());
  }

  @override
  void didUpdateWidget(covariant Venue360Viewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.framePathPrefix != widget.spec.framePathPrefix ||
        oldWidget.spec.totalFrames != widget.spec.totalFrames) {
      _disposeAllImages();
      _pendingDetail.clear();
      _detailQueue.clear();
      _anchorsReady = false;
      _framePos.value = _wrapFrame(widget.initialFrame);
      unawaited(_warmAnchors());
    }
  }

  double _wrapFrame(double pos) {
    final n = _totalFrames.toDouble();
    final wrapped = pos % n;
    return wrapped < 0 ? wrapped + n : wrapped;
  }

  int _oneBasedFromPos(double pos) {
    final n = _totalFrames;
    return ((pos.round() % n) + n) % n + 1;
  }

  int get _currentOneBased => _oneBasedFromPos(_framePos.value);

  Future<ui.Image?> _decodeAssetFrame(
    int oneBasedIndex, {
    required int targetWidth,
  }) async {
    try {
      final data = await rootBundle.load(widget.spec.assetForFrame(oneBasedIndex));
      if (_disposed) return null;
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: targetWidth,
      );
      try {
        final info = await codec.getNextFrame();
        if (_disposed) {
          info.image.dispose();
          return null;
        }
        return info.image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  Future<void> _warmAnchors() async {
    final anchorWidth = widget.isFullscreen ? 960 : 640;
    final n = _totalFrames;

    // Prioritize initial frame immediately, then 15° stride (24 frames),
    // then fill remaining 3° stride (total 120 pinned frames).
    final ordered = <int>[1];
    for (var i = 1 + _coarseWaveStride; i <= n; i += _coarseWaveStride) {
      ordered.add(i);
    }
    for (var i = 1 + _anchorStride; i <= n; i += _anchorStride) {
      if ((i - 1) % _coarseWaveStride != 0) {
        ordered.add(i);
      }
    }

    var cursor = 0;
    const waveAConcurrency = 4;
    final waveACount = (n / _coarseWaveStride).ceil();

    Future<void> runWorker(int maxExclusive) async {
      while (!_disposed) {
        if (cursor >= maxExclusive) return;
        final frame = ordered[cursor++];
        if (_anchorImages.containsKey(frame)) continue;
        final img = await _decodeAssetFrame(frame, targetWidth: anchorWidth);
        if (_disposed) {
          img?.dispose();
          return;
        }
        if (img != null) {
          _anchorImages[frame] = img;
          _cacheRevision.value++;
        }
        if (cursor > waveACount) {
          // Small yield after coarse wave so background predecoding never drops UI frames.
          await Future<void>.delayed(const Duration(milliseconds: 4));
        }
      }
    }

    await Future.wait(
      List<Future<void>>.generate(
        waveAConcurrency,
        (_) => runWorker(math.min(waveACount, ordered.length)),
      ),
    );
    if (_disposed) return;
    setState(() => _anchorsReady = true);

    const waveBConcurrency = 2;
    await Future.wait(
      List<Future<void>>.generate(
        waveBConcurrency,
        (_) => runWorker(ordered.length),
      ),
    );
  }

  void _scheduleDetailAround(int centerFrame) {
    if (_disposed) return;
    if (centerFrame == _lastScheduledTarget && _detailLru.containsKey(centerFrame)) {
      return;
    }
    _lastScheduledTarget = centerFrame;

    final n = _totalFrames;
    final candidates = <int>[
      centerFrame,
      ((centerFrame - 1 + _lastDirection) % n + n) % n + 1,
      ((centerFrame - 1 + 2 * _lastDirection) % n + n) % n + 1,
      ((centerFrame - 1 + 3 * _lastDirection) % n + n) % n + 1,
      ((centerFrame - 1 + 4 * _lastDirection) % n + n) % n + 1,
      ((centerFrame - 1 - _lastDirection) % n + n) % n + 1,
    ];

    for (final frame in candidates) {
      if (_detailLru.containsKey(frame) || _pendingDetail.contains(frame)) {
        continue;
      }
      _pendingDetail.add(frame);
      _detailQueue.add(frame);
    }

    // Prune stale requests far from current finger angle so fast drags never lag behind.
    if (_detailQueue.length > 10) {
      _detailQueue.removeWhere((f) {
        final dist = _circularDistance(f, centerFrame);
        if (dist > 18) {
          _pendingDetail.remove(f);
          return true;
        }
        return false;
      });
    }

    _pumpDetailDecodes();
  }

  void _pumpDetailDecodes() {
    if (_disposed) return;
    final detailWidth = widget.isFullscreen ? 1920 : 1080;
    while (_activeDetailDecodes < _maxConcurrentDetailDecodes &&
        _detailQueue.isNotEmpty) {
      final center = _currentOneBased;
      // Pick closest requested frame to current pointer position first.
      var bestIdx = 0;
      var bestDist = _circularDistance(_detailQueue[0], center);
      for (var i = 1; i < _detailQueue.length; i++) {
        final d = _circularDistance(_detailQueue[i], center);
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      final frame = _detailQueue.removeAt(bestIdx);
      _activeDetailDecodes++;
      unawaited(
        _decodeAssetFrame(frame, targetWidth: detailWidth).then((img) {
          _activeDetailDecodes--;
          _pendingDetail.remove(frame);
          if (_disposed) {
            img?.dispose();
            return;
          }
          if (img != null) {
            final prev = _detailLru.remove(frame);
            prev?.dispose();
            _detailLru[frame] = img;
            while (_detailLru.length > _maxDetailCacheFrames) {
              final oldestKey = _detailLru.keys.first;
              _detailLru.remove(oldestKey)?.dispose();
            }
            _cacheRevision.value++;
          }
          _pumpDetailDecodes();
        }),
      );
    }
  }

  int _circularDistance(int a, int b) {
    final n = _totalFrames;
    final diff = (a - b).abs() % n;
    return math.min(diff, n - diff);
  }

  ui.Image? _resolveBestImageFor(int targetOneBased) {
    final exactDetail = _detailLru.remove(targetOneBased);
    if (exactDetail != null) {
      _detailLru[targetOneBased] = exactDetail;
      return exactDetail;
    }
    final exactAnchor = _anchorImages[targetOneBased];
    if (exactAnchor != null) return exactAnchor;

    ui.Image? best;
    var bestDist = _totalFrames + 1;
    for (final entry in _detailLru.entries) {
      final d = _circularDistance(entry.key, targetOneBased);
      if (d < bestDist) {
        bestDist = d;
        best = entry.value;
        if (d <= 1) return best;
      }
    }
    for (final entry in _anchorImages.entries) {
      final d = _circularDistance(entry.key, targetOneBased);
      if (d < bestDist) {
        bestDist = d;
        best = entry.value;
      }
    }
    return best;
  }

  void _ensureTickerRunning() {
    if (!_ticker.isActive) {
      _lastTickerElapsed = Duration.zero;
      unawaited(_ticker.start());
    }
  }

  void _stopTicker() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
    _lastTickerElapsed = Duration.zero;
  }

  void _onTick(Duration elapsed) {
    if (_disposed) return;
    final dtSec = _lastTickerElapsed == Duration.zero
        ? (1.0 / 60.0)
        : ((elapsed - _lastTickerElapsed).inMicroseconds / 1000000.0)
            .clamp(0.001, 0.05);
    _lastTickerElapsed = elapsed;

    var moved = false;

    if (!_isDragging && _velocityFramesPerSec.abs() > 0.4) {
      _framePos.value =
          _wrapFrame(_framePos.value + _velocityFramesPerSec * dtSec);
      _velocityFramesPerSec *= math.pow(0.015, dtSec).toDouble();
      moved = true;
    } else if (!_isDragging) {
      _velocityFramesPerSec = 0.0;
    }

    if (_autoRotate && !_isDragging && _velocityFramesPerSec == 0.0) {
      const autoFramesPerSec = 14.0;
      _framePos.value = _wrapFrame(_framePos.value + autoFramesPerSec * dtSec);
      _lastDirection = 1;
      moved = true;
    }

    if (moved) {
      _scheduleDetailAround(_currentOneBased);
    } else if (!_autoRotate && _velocityFramesPerSec == 0.0) {
      _stopTicker();
    }
  }

  double _dragSensitivity(double viewportWidth) {
    final effectiveWidth =
        math.min(math.max(viewportWidth * 0.85, 240), 560);
    return (_totalFrames / effectiveWidth) / math.sqrt(_zoom);
  }

  void _applyDeltaPixels(double dx, double viewportWidth) {
    final deltaFrames = -dx * _dragSensitivity(viewportWidth);
    if (deltaFrames == 0) return;
    _lastDirection = deltaFrames > 0 ? 1 : -1;
    _framePos.value = _wrapFrame(_framePos.value + deltaFrames);
    _scheduleDetailAround(_currentOneBased);
  }

  void _toggleAutoRotate() {
    setState(() => _autoRotate = !_autoRotate);
    if (_autoRotate) {
      _velocityFramesPerSec = 0.0;
      _ensureTickerRunning();
    } else if (_velocityFramesPerSec == 0.0) {
      _stopTicker();
    }
  }

  void _adjustZoom(double delta) {
    setState(() {
      _zoom = (_zoom + delta).clamp(1.0, 2.4);
    });
  }

  void _resetView() {
    setState(() {
      _autoRotate = false;
      _zoom = 1.0;
    });
    _velocityFramesPerSec = 0;
    _stopTicker();
    _framePos.value = 0;
    _scheduleDetailAround(1);
  }

  void _disposeAllImages() {
    for (final img in _anchorImages.values) {
      img.dispose();
    }
    _anchorImages.clear();
    for (final img in _detailLru.values) {
      img.dispose();
    }
    _detailLru.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.dispose();
    _framePos.dispose();
    _cacheRevision.dispose();
    _disposeAllImages();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final r = context.radii;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
                ? constraints.maxWidth
                : 390.0;

        return RepaintBoundary(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent) {
                final dx = signal.scrollDelta.dx;
                final dy = signal.scrollDelta.dy;
                // Only hijack vertical wheel inside fullscreen; inline uses horizontal wheel/trackpad pan.
                final useDelta = widget.isFullscreen
                    ? (dx.abs() >= dy.abs() ? dx : dy)
                    : (dx.abs() > dy.abs() ? dx : 0.0);
                if (useDelta == 0.0) return;
                if (_autoRotate) {
                  setState(() => _autoRotate = false);
                }
                _velocityFramesPerSec = 0.0;
                _stopTicker();
                final step = useDelta * (_totalFrames / 1200.0);
                _lastDirection = step > 0 ? 1 : -1;
                _framePos.value = _wrapFrame(_framePos.value + step);
                _scheduleDetailAround(_currentOneBased);
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Static first-frame backdrop until GPU frames decode cleanly (and headless test fallback).
                Positioned.fill(
                  child: Transform.scale(
                    scale: _zoom,
                    child: Image.asset(
                      widget.spec.assetForFrame(1),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => ColoredBox(color: c.navy950),
                    ),
                  ),
                ),

                // Hardware CustomPainter drawing synchronous nearest-or-exact ui.Image + touch scrubber.
                Positioned.fill(
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      gestureSettings:
                          const DeviceGestureSettings(touchSlop: 2),
                    ),
                    child: GestureDetector(
                      key: Key('venue-360-canvas-${widget.spec.id}'),
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onDoubleTap: widget.isFullscreen
                          ? () => _adjustZoom(_zoom > 1.05 ? -2.0 : 0.6)
                          : widget.onOpenFullscreen,
                      onHorizontalDragDown: (_) {
                        _isDragging = true;
                        _velocityFramesPerSec = 0.0;
                        _stopTicker();
                        if (_autoRotate) {
                          setState(() => _autoRotate = false);
                        }
                      },
                      onHorizontalDragStart: (_) {
                        _isDragging = true;
                        _velocityFramesPerSec = 0.0;
                        _stopTicker();
                      },
                      onHorizontalDragUpdate: (details) {
                        _applyDeltaPixels(details.delta.dx, width);
                      },
                      onHorizontalDragEnd: (details) {
                        _isDragging = false;
                        final vx = details.velocity.pixelsPerSecond.dx;
                        final frameVel =
                            -(vx * _dragSensitivity(width)).clamp(-320.0, 320.0);
                        if (frameVel.abs() > 8) {
                          _velocityFramesPerSec = frameVel;
                          _ensureTickerRunning();
                        }
                      },
                      onHorizontalDragCancel: () {
                        _isDragging = false;
                      },
                      child: CustomPaint(
                        painter: _Frame360Painter(
                          framePos: _framePos,
                          cacheRevision: _cacheRevision,
                          resolveImage: _resolveBestImageFor,
                          zoom: _zoom,
                          totalFrames: _totalFrames,
                        ),
                      ),
                    ),
                  ),
                ),

                // Top-left live angle + 360° badge (or Fullscreen header bar)
                if (!widget.isFullscreen) ...[
                  Positioned(
                    left: 12,
                    top: 12,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _framePos,
                      builder: (context, pos, _) {
                        final deg = ((pos / _totalFrames) * 360.0).round() % 360;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: c.navy900.withValues(alpha: 0.84),
                            borderRadius: r.fullBorder,
                            border: Border.all(
                              color: c.brass500.withValues(alpha: 0.65),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: c.brass500,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '360° · $deg°',
                                style: t.caption.semibold.tabular
                                    .withColor(c.onNavy),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _HudCircleButton(
                          tooltip: _autoRotate
                              ? 'Pause 360° spin'
                              : 'Auto-spin 360°',
                          kind: _autoRotate
                              ? _HudIconKind.pause
                              : _HudIconKind.play,
                          active: _autoRotate,
                          onTap: _toggleAutoRotate,
                        ),
                        if (!_anchorsReady) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: c.navy900.withValues(alpha: 0.78),
                              borderRadius: r.fullBorder,
                            ),
                            child: Text(
                              'Syncing...',
                              style: t.caption.withColor(c.onNavy),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.onOpenFullscreen != null)
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onOpenFullscreen,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: c.navy900.withValues(alpha: 0.86),
                            borderRadius: r.fullBorder,
                            border: Border.all(color: c.lineOnDark),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _HudVectorIcon(
                                kind: _HudIconKind.orbit360,
                                size: 17,
                                color: c.brass500,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Drag for 360° · Expand',
                                style: t.caption.semibold.withColor(c.onNavy),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ] else ...[
                  Positioned(
                    left: 14,
                    right: 14,
                    top: 12,
                    child: Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: c.navy900.withValues(alpha: 0.86),
                              borderRadius: r.fullBorder,
                              border: Border.all(color: c.lineOnDark),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _HudVectorIcon(
                                  kind: _HudIconKind.orbit360,
                                  size: 18,
                                  color: c.brass500,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    widget.spec.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        t.caption.semibold.withColor(c.onNavy),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ValueListenableBuilder<double>(
                          valueListenable: _framePos,
                          builder: (context, pos, _) {
                            final deg =
                                ((pos / _totalFrames) * 360.0).round() % 360;
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: c.navy900.withValues(alpha: 0.86),
                                borderRadius: r.fullBorder,
                                border: Border.all(color: c.lineOnDark),
                              ),
                              child: Text(
                                '$deg° · ${_zoom.toStringAsFixed(1)}×',
                                style: t.caption.semibold.tabular
                                    .withColor(c.onNavy),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          container: true,
                          excludeSemantics: true,
                          label: 'Close 360° viewer',
                          child: Tooltip(
                            message: 'Close 360° viewer',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.of(context).maybePop(),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: c.navy900.withValues(alpha: 0.88),
                                  borderRadius: r.fullBorder,
                                  border: Border.all(color: c.lineOnDark),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _HudVectorIcon(
                                      kind: _HudIconKind.close,
                                      size: 16,
                                      color: c.onNavy,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Close',
                                      style: t.caption.semibold
                                          .withColor(c.onNavy),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: c.navy900.withValues(alpha: 0.88),
                        borderRadius: r.lgBorder,
                        border: Border.all(color: c.lineOnDark),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ValueListenableBuilder<double>(
                            valueListenable: _framePos,
                            builder: (context, pos, _) {
                              return Row(
                                children: [
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        activeTrackColor: c.brass500,
                                        inactiveTrackColor: c.lineOnDark,
                                        thumbColor: c.onNavy,
                                        overlayColor: c.brass500
                                            .withValues(alpha: 0.2),
                                        trackHeight: 4,
                                      ),
                                      child: Slider(
                                        value: pos.clamp(
                                          0,
                                          math.max(0, _totalFrames - 0.001),
                                        ),
                                        max: math.max(
                                          1,
                                          _totalFrames - 0.001,
                                        ),
                                        onChanged: (v) {
                                          if (_autoRotate) {
                                            setState(() => _autoRotate = false);
                                          }
                                          _velocityFramesPerSec = 0.0;
                                          _stopTicker();
                                          _framePos.value = _wrapFrame(v);
                                          _scheduleDetailAround(
                                            _currentOneBased,
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${_oneBasedFromPos(pos)} / $_totalFrames',
                                    style: t.caption.tabular
                                        .withColor(c.onNavy),
                                  ),
                                ],
                              );
                            },
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _HudCircleButton(
                                    tooltip: _autoRotate
                                        ? 'Pause auto-rotate'
                                        : 'Auto-rotate',
                                    kind: _autoRotate
                                        ? _HudIconKind.pause
                                        : _HudIconKind.play,
                                    active: _autoRotate,
                                    onTap: _toggleAutoRotate,
                                  ),
                                  const SizedBox(width: 8),
                                  _HudCircleButton(
                                    tooltip: 'Reset 360° view',
                                    kind: _HudIconKind.refresh,
                                    onTap: _resetView,
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _HudCircleButton(
                                    tooltip: 'Zoom out',
                                    kind: _HudIconKind.zoomOut,
                                    onTap: () => _adjustZoom(-0.35),
                                  ),
                                  const SizedBox(width: 8),
                                  _HudCircleButton(
                                    tooltip: 'Zoom in',
                                    kind: _HudIconKind.zoomIn,
                                    onTap: () => _adjustZoom(0.35),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _HudIconKind {
  close,
  play,
  pause,
  refresh,
  zoomIn,
  zoomOut,
  orbit360,
}

class _HudCircleButton extends StatelessWidget {
  const _HudCircleButton({
    required this.tooltip,
    required this.kind,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final _HudIconKind kind;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: active
                  ? c.brass500.withValues(alpha: 0.92)
                  : c.navy900.withValues(alpha: 0.84),
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? c.brass500 : c.lineOnDark,
              ),
            ),
            child: Center(
              child: _HudVectorIcon(
                kind: kind,
                size: 18,
                color: active ? c.navy950 : c.onNavy,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HudVectorIcon extends StatelessWidget {
  const _HudVectorIcon({
    required this.kind,
    required this.size,
    required this.color,
  });

  final _HudIconKind kind;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    switch (kind) {
      case _HudIconKind.close:
        return AppIcon(AppIcons.close, size: size, color: color);
      case _HudIconKind.refresh:
        return AppIcon(AppIcons.refresh, size: size, color: color);
      case _HudIconKind.play:
      case _HudIconKind.pause:
      case _HudIconKind.zoomIn:
      case _HudIconKind.zoomOut:
      case _HudIconKind.orbit360:
        return CustomPaint(
          size: Size.square(size),
          painter: _HudVectorIconPainter(kind: kind, color: color),
        );
    }
  }
}

class _HudVectorIconPainter extends CustomPainter {
  const _HudVectorIconPainter({
    required this.kind,
    required this.color,
  });

  final _HudIconKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, s * 0.1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (kind) {
      case _HudIconKind.play:
        final path = Path()
          ..moveTo(s * 0.30, s * 0.20)
          ..lineTo(s * 0.80, s * 0.50)
          ..lineTo(s * 0.30, s * 0.80)
          ..close();
        canvas.drawPath(path, fill);
      case _HudIconKind.pause:
        final w = s * 0.18;
        final h = s * 0.58;
        final top = s * 0.21;
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(s * 0.26, top, w, h),
              const Radius.circular(1.5),
            ),
            fill,
          )
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(s * 0.56, top, w, h),
              const Radius.circular(1.5),
            ),
            fill,
          );
      case _HudIconKind.zoomIn:
      case _HudIconKind.zoomOut:
        final center = Offset(s * 0.43, s * 0.43);
        final r = s * 0.28;
        final arm = r * 0.52;
        canvas
          ..drawCircle(center, r, stroke)
          ..drawLine(
            Offset(s * 0.64, s * 0.64),
            Offset(s * 0.86, s * 0.86),
            stroke,
          )
          ..drawLine(
            Offset(center.dx - arm, center.dy),
            Offset(center.dx + arm, center.dy),
            stroke,
          );
        if (kind == _HudIconKind.zoomIn) {
          canvas.drawLine(
            Offset(center.dx, center.dy - arm),
            Offset(center.dx, center.dy + arm),
            stroke,
          );
        }
      case _HudIconKind.orbit360:
        final rect = Rect.fromLTWH(s * 0.08, s * 0.26, s * 0.84, s * 0.48);
        canvas
          ..drawArc(rect, math.pi * 0.18, math.pi * 1.64, false, stroke)
          ..drawLine(
            Offset(s * 0.56, s * 0.66),
            Offset(s * 0.69, s * 0.72),
            stroke,
          )
          ..drawLine(
            Offset(s * 0.61, s * 0.83),
            Offset(s * 0.69, s * 0.72),
            stroke,
          )
          ..drawCircle(Offset(s * 0.50, s * 0.50), s * 0.08, fill);
      case _HudIconKind.close:
      case _HudIconKind.refresh:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _HudVectorIconPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}

class _Frame360Painter extends CustomPainter {
  _Frame360Painter({
    required this.framePos,
    required this.cacheRevision,
    required this.resolveImage,
    required this.zoom,
    required this.totalFrames,
  }) : super(repaint: Listenable.merge([framePos, cacheRevision]));

  final ValueNotifier<double> framePos;
  final ValueNotifier<int> cacheRevision;
  final ui.Image? Function(int oneBasedIndex) resolveImage;
  final double zoom;
  final int totalFrames;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pos = framePos.value;
    final oneBased = ((pos.round() % totalFrames) + totalFrames) % totalFrames + 1;
    final image = resolveImage(oneBased);
    if (image == null) return;

    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    if (iw <= 0 || ih <= 0) return;

    // BoxFit.cover + zoom centered cleanly
    final baseScale = math.max(size.width / iw, size.height / ih);
    final scale = baseScale * zoom;
    final drawW = iw * scale;
    final drawH = ih * scale;
    final dx = (size.width - drawW) * 0.5;
    final dy = (size.height - drawH) * 0.5;

    final src = Rect.fromLTWH(0, 0, iw, ih);
    final dst = Rect.fromLTWH(dx, dy, drawW, drawH);
    final paint = Paint()..filterQuality = FilterQuality.low;
    canvas.drawImageRect(image, src, dst, paint);
  }

  @override
  bool shouldRepaint(covariant _Frame360Painter oldDelegate) =>
      oldDelegate.zoom != zoom ||
      oldDelegate.totalFrames != totalFrames ||
      oldDelegate.framePos != framePos;
}
