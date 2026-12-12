import 'dart:collection';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

/// High-FPS bundled frame sequence player (`24 fps` default) with bounded precaching,
/// `gaplessPlayback: true`, optional external `progress` / `animation` sync, and full
/// `reduceMotion` / `lowPowerMode` compliance.
class FrameSequencePlayer extends StatefulWidget {
  const FrameSequencePlayer({
    required this.framePaths,
    this.fps = 24,
    this.progress,
    this.animation,
    this.loop = false,
    this.autoPlay = true,
    this.fit = BoxFit.cover,
    this.precacheWindow = 6,
    this.maxCachedFrames = 18,
    this.lowPowerMode = false,
    this.package,
    this.fallback,
    this.onCompleted,
    super.key,
  });

  final List<String> framePaths;
  final int fps;
  final double? progress;
  final Animation<double>? animation;
  final bool loop;
  final bool autoPlay;
  final BoxFit fit;
  final int precacheWindow;
  final int maxCachedFrames;
  final bool lowPowerMode;
  final String? package;
  final Widget? fallback;
  final VoidCallback? onCompleted;

  @override
  State<FrameSequencePlayer> createState() => _FrameSequencePlayerState();
}

class _FrameSequencePlayerState extends State<FrameSequencePlayer>
    with SingleTickerProviderStateMixin {
  AnimationController? _internalController;
  final Queue<ImageProvider> _cachedProviders = Queue<ImageProvider>();
  final Set<int> _precachedIndices = <int>{};
  int _lastRequestedWindowStart = -1;

  bool get _usesExternalDriver =>
      widget.progress != null || widget.animation != null;

  Duration get _sequenceDuration {
    if (widget.framePaths.isEmpty || widget.fps <= 0) {
      return const Duration(seconds: 1);
    }
    final micros = ((widget.framePaths.length * 1000000) / widget.fps).round();
    return Duration(microseconds: micros < 1000 ? 1000 : micros);
  }

  @override
  void initState() {
    super.initState();
    if (!_usesExternalDriver) {
      _internalController = AnimationController(
        vsync: this,
        duration: _sequenceDuration,
      )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            widget.onCompleted?.call();
          }
        });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPlayback();
    _precacheAround(_currentFrameIndex());
  }

  @override
  void didUpdateWidget(covariant FrameSequencePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.framePaths.length != widget.framePaths.length ||
        oldWidget.fps != widget.fps) {
      _precachedIndices.clear();
      _evictAll();
      _lastRequestedWindowStart = -1;
      _internalController?.duration = _sequenceDuration;
    }
    _syncPlayback();
  }

  void _syncPlayback() {
    final controller = _internalController;
    if (controller == null) return;
    final reduced = context.motionPrefs.reduceMotion ||
        context.motionPrefs.lowPowerMode ||
        widget.lowPowerMode;
    if (reduced || widget.framePaths.length <= 1) {
      if (controller.isAnimating) controller.stop();
      controller.value = 1;
      return;
    }
    if (!widget.autoPlay) {
      if (controller.isAnimating) controller.stop();
      return;
    }
    if (widget.loop) {
      if (!controller.isAnimating) controller.repeat();
    } else if (controller.status != AnimationStatus.completed &&
        !controller.isAnimating) {
      controller.forward();
    }
  }

  double _currentProgress() {
    if (widget.animation != null) {
      return widget.animation!.value.clamp(0.0, 1.0);
    }
    if (widget.progress != null) {
      return widget.progress!.clamp(0.0, 1.0);
    }
    return (_internalController?.value ?? 0.0).clamp(0.0, 1.0);
  }

  int _currentFrameIndex() {
    if (widget.framePaths.isEmpty) return 0;
    final reduced = context.motionPrefs.reduceMotion ||
        context.motionPrefs.lowPowerMode ||
        widget.lowPowerMode;
    if (reduced) return widget.framePaths.length - 1;
    final p = _currentProgress();
    return (p * (widget.framePaths.length - 1))
        .round()
        .clamp(0, widget.framePaths.length - 1);
  }

  ImageProvider _resolveProvider(String path) {
    if (path.startsWith('packages/')) {
      final parts = path.split('/');
      if (parts.length >= 3) {
        final pkg = parts[1];
        final assetPath = parts.sublist(2).join('/');
        return AssetImage(assetPath, package: pkg);
      }
      return AssetImage(path);
    }
    return AssetImage(path, package: widget.package);
  }

  void _precacheAround(int index) {
    if (!mounted || widget.framePaths.isEmpty) return;
    if (index == _lastRequestedWindowStart) return;
    _lastRequestedWindowStart = index;

    final reduced = context.motionPrefs.reduceMotion ||
        context.motionPrefs.lowPowerMode ||
        widget.lowPowerMode;
    if (reduced) {
      final lastIndex = widget.framePaths.length - 1;
      _precacheSingle(lastIndex);
      return;
    }

    final windowEnd =
        (index + widget.precacheWindow).clamp(0, widget.framePaths.length - 1);
    for (var i = index; i <= windowEnd; i++) {
      _precacheSingle(i);
    }
  }

  void _precacheSingle(int index) {
    if (_precachedIndices.contains(index)) return;
    _precachedIndices.add(index);
    final provider = _resolveProvider(widget.framePaths[index]);
    _cachedProviders.addLast(provider);

    while (_cachedProviders.length > widget.maxCachedFrames) {
      _cachedProviders.removeFirst().evict();
    }

    precacheImage(
      provider,
      context,
      onError: (_, __) {},
    );
  }

  void _evictAll() {
    while (_cachedProviders.isNotEmpty) {
      _cachedProviders.removeFirst().evict();
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    _evictAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.framePaths.isEmpty) {
      return widget.fallback ?? const SizedBox.shrink();
    }

    final Listenable? listenable = widget.animation ?? _internalController;
    if (listenable == null) {
      return _buildFrameImage(_currentFrameIndex());
    }

    return AnimatedBuilder(
      animation: listenable,
      builder: (context, _) => _buildFrameImage(_currentFrameIndex()),
    );
  }

  Widget _buildFrameImage(int index) {
    _precacheAround(index);
    return Image(
      image: _resolveProvider(widget.framePaths[index]),
      fit: widget.fit,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => widget.fallback ?? const SizedBox.shrink(),
    );
  }
}
