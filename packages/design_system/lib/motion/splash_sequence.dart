import 'dart:async';

import 'package:design_system/brand/brand_mark.dart';
import 'package:design_system/motion/draw_rule.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Controller for coordinating splash playback, skip availability, and repeat-launch speed.
class SplashController extends ChangeNotifier {
  SplashController({
    this.isRepeatLaunch = false,
  });

  final bool isRepeatLaunch;
  bool _skipped = false;
  bool _completed = false;

  bool get skipped => _skipped;
  bool get completed => _completed;

  Duration get totalDuration => isRepeatLaunch
      ? const Duration(milliseconds: 900)
      : const Duration(milliseconds: 2800);

  void skip() {
    if (_skipped || _completed) return;
    _skipped = true;
    _completed = true;
    notifyListeners();
  }

  void markCompleted() {
    if (_completed) return;
    _completed = true;
    notifyListeners();
  }
}

/// Code-driven architectural splash sequence (`2800 ms` first launch, `900 ms` repeat launch)
/// with optional `backdropMotionBuilder` or bundled `framePaths`, hairline framing,
/// kinetic `Fraunces` lockup, and animated brass rule draw over deep `#0F2238` atrium tones.
class SplashSequence extends StatefulWidget {
  const SplashSequence({
    required this.onComplete,
    this.controller,
    this.frames,
    this.framePaths,
    this.framePackage,
    this.backdropMotionBuilder,
    this.tagline = 'Spaces for every occasion',
    this.skipLabel = 'Skip',
    this.enableSkip = true,
    super.key,
  });

  final VoidCallback onComplete;
  final SplashController? controller;

  /// Legacy optional keyframe list retained for API compatibility.
  final List<ImageProvider>? frames;

  /// Optional ordered frame asset paths rendered cleanly at animation progress.
  final List<String>? framePaths;

  /// Optional package prefix when [framePaths] omit `packages/<pkg>/`.
  final String? framePackage;

  /// Optional builder for custom backdrop motion synchronized to splash progress (`0.0..1.0`).
  final Widget? Function(BuildContext context, double progress)?
      backdropMotionBuilder;

  final String tagline;
  final String skipLabel;
  final bool enableSkip;

  @override
  State<SplashSequence> createState() => _SplashSequenceState();
}

class _SplashSequenceState extends State<SplashSequence>
    with SingleTickerProviderStateMixin {
  late final SplashController _controller;
  late final AnimationController _anim;
  Timer? _skipTimer;
  bool _ownsController = false;
  bool _canSkip = false;
  final Set<int> _precachedFrames = <int>{};

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? SplashController();
    _anim = AnimationController(
      vsync: this,
      duration: _controller.totalDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _controller.markCompleted();
          if (mounted) widget.onComplete();
        }
      });

    if (_controller.isRepeatLaunch) {
      _canSkip = true;
    } else {
      _skipTimer = Timer(const Duration(milliseconds: 450), () {
        if (mounted) setState(() => _canSkip = true);
      });
    }
    _anim.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheFrameWindow(0);
  }

  ImageProvider _resolveFrameProvider(String path) {
    if (path.startsWith('packages/')) {
      final parts = path.split('/');
      if (parts.length >= 3) {
        final pkg = parts[1];
        final rest = parts.sublist(2).join('/');
        return AssetImage(rest, package: pkg);
      }
      return AssetImage(path);
    }
    return AssetImage(path, package: widget.framePackage ?? 'design_system');
  }

  void _precacheFrameWindow(int startIndex) {
    final paths = widget.framePaths;
    if (paths == null || paths.isEmpty || !mounted) return;
    final end = (startIndex + 6).clamp(0, paths.length);
    for (var i = startIndex; i < end; i++) {
      if (_precachedFrames.add(i)) {
        if (_precachedFrames.length > 24) {
          final oldest = _precachedFrames.first;
          _precachedFrames.remove(oldest);
        }
        precacheImage(
          _resolveFrameProvider(paths[i]),
          context,
          onError: (_, __) {},
        );
      }
    }
  }

  @override
  void dispose() {
    _skipTimer?.cancel();
    _anim.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _handleSkip() {
    _controller.skip();
    _anim.stop();
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduce = context.motionPrefs.reduceMotion;

    if (reduce) {
      return _ReducedMotionSplash(
        tagline: widget.tagline,
        skipLabel: widget.skipLabel,
        onSkip: widget.enableSkip ? _handleSkip : null,
      );
    }

    if (_controller.isRepeatLaunch) {
      return RepaintBoundary(
        child: ColoredBox(
          color: c.navy900,
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, _) {
              final v = _anim.value;
              final fade = const Interval(0, 0.45, curve: Curves.easeOut)
                  .transform(v);
              final frameProgress =
                  const Interval(0, 0.7, curve: Curves.easeOutCubic)
                      .transform(v);
              final customBackdrop = widget.backdropMotionBuilder?.call(context, v);
              return Stack(
                fit: StackFit.expand,
                children: [
                  const _AtriumBackdrop(),
                  if (customBackdrop != null) customBackdrop,
                  const _AtriumScrim(),
                  _ArchitecturalHairlineFrame(progress: frameProgress),
                  Center(
                    child: Padding(
                      padding: EdgeInsets.all(s.lg),
                      child: Opacity(
                        opacity: fade,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const BrandMark(
                              size: 56,
                              variant: BrandMarkVariant.ivory,
                            ),
                            SizedBox(height: s.md),
                            Text(
                              'SJB Venue Hub',
                              textAlign: TextAlign.center,
                              style: t.display.withColor(c.onNavy),
                            ),
                            SizedBox(height: s.xs),
                            DrawRule(
                              width: 136,
                              color: c.brass500,
                              duration: const Duration(milliseconds: 360),
                            ),
                            SizedBox(height: s.sm),
                            Text(
                              widget.tagline,
                              textAlign: TextAlign.center,
                              style: t.bodyLarge.withColor(c.onNavyMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: ColoredBox(
        color: c.navy900,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) {
            final v = _anim.value;
            final frameProgress =
                const Interval(0.05, 0.55, curve: Curves.easeOutCubic)
                    .transform(v);
            final markOpacity =
                const Interval(0.14, 0.42, curve: Curves.easeOut).transform(v);
            final markScale = 0.94 +
                0.06 *
                    const Interval(0.14, 0.48, curve: Curves.easeOutCubic)
                        .transform(v);
            final titleOpacity =
                const Interval(0.28, 0.58, curve: Curves.easeOut).transform(v);
            final titleSlideY = 14.0 *
                (1 -
                    const Interval(0.28, 0.62, curve: Curves.easeOutCubic)
                        .transform(v));
            final ruleProgress =
                const Interval(0.46, 0.76, curve: Curves.easeInOutCubic)
                    .transform(v);
            final taglineOpacity =
                const Interval(0.60, 0.84, curve: Curves.easeOut).transform(v);

            final paths = widget.framePaths;
            final customBackdrop = widget.backdropMotionBuilder?.call(context, v);
            Widget? frameLayer;
            if (customBackdrop != null) {
              frameLayer = customBackdrop;
            } else if (paths != null && paths.isNotEmpty) {
              final idx = (v * (paths.length - 1)).round().clamp(0, paths.length - 1);
              _precacheFrameWindow(idx + 1);
              frameLayer = Image(
                image: _resolveFrameProvider(paths[idx]),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                const _AtriumBackdrop(),
                if (frameLayer != null) frameLayer,
                const _AtriumScrim(),
                _ArchitecturalHairlineFrame(progress: frameProgress),
                Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: s.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: markOpacity,
                          child: Transform.scale(
                            scale: markScale,
                            child: const BrandMark(
                              size: 60,
                              variant: BrandMarkVariant.ivory,
                            ),
                          ),
                        ),
                        SizedBox(height: s.md),
                        Opacity(
                          opacity: titleOpacity,
                          child: Transform.translate(
                            offset: Offset(0, titleSlideY),
                            child: Text(
                              'SJB Venue Hub',
                              textAlign: TextAlign.center,
                              style: t.display.withColor(c.onNavy),
                            ),
                          ),
                        ),
                        SizedBox(height: s.xs),
                        Container(
                          width: 144 * ruleProgress.clamp(0.0, 1.0),
                          height: 1.5,
                          color: c.brass500,
                        ),
                        SizedBox(height: s.sm),
                        Opacity(
                          opacity: taglineOpacity,
                          child: Text(
                            widget.tagline,
                            textAlign: TextAlign.center,
                            style: t.bodyLarge.withColor(c.onNavyMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.enableSkip && _canSkip)
                  Positioned(
                    top: s.xl,
                    right: s.lg,
                    child: SafeArea(
                      child: Semantics(
                        button: true,
                        label: widget.skipLabel,
                        child: TextButton(
                          onPressed: _handleSkip,
                          style: TextButton.styleFrom(
                            foregroundColor: c.onNavy,
                          ),
                          child: Text(widget.skipLabel),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AtriumBackdrop extends StatelessWidget {
  const _AtriumBackdrop();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.25),
          radius: 1.15,
          colors: [
            c.navy700.withValues(alpha: 0.42),
            c.navy900,
            c.navy950,
          ],
          stops: const [0.0, 0.58, 1.0],
        ),
      ),
    );
  }
}

class _AtriumScrim extends StatelessWidget {
  const _AtriumScrim();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            c.navy950.withValues(alpha: 0.18),
            c.navy950.withValues(alpha: 0.48),
          ],
        ),
      ),
    );
  }
}

class _ArchitecturalHairlineFrame extends StatelessWidget {
  const _ArchitecturalHairlineFrame({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IgnorePointer(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(context.space.lg),
          child: Opacity(
            opacity: progress.clamp(0.0, 1.0),
            child: CustomPaint(
              painter: _HairlineFramePainter(
                lineColor: c.brass500.withValues(alpha: 0.34),
                accentColor: c.brass500.withValues(alpha: 0.72),
                progress: progress.clamp(0.0, 1.0),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HairlineFramePainter extends CustomPainter {
  const _HairlineFramePainter({
    required this.lineColor,
    required this.accentColor,
    required this.progress,
  });

  final Color lineColor;
  final Color accentColor;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: Radius.circular((size.width * 0.25).clamp(24, 96)),
      topRight: Radius.circular((size.width * 0.25).clamp(24, 96)),
      bottomLeft: const Radius.circular(14),
      bottomRight: const Radius.circular(14),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final cornerLen = 18.0 * progress;
    final accent = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    // Subtle bottom architectural datum corners
    canvas
      ..drawLine(
        Offset(0, size.height - cornerLen),
        Offset(0, size.height),
        accent,
      )
      ..drawLine(
        Offset(0, size.height),
        Offset(cornerLen, size.height),
        accent,
      )
      ..drawLine(
        Offset(size.width, size.height - cornerLen),
        Offset(size.width, size.height),
        accent,
      )
      ..drawLine(
        Offset(size.width, size.height),
        Offset(size.width - cornerLen, size.height),
        accent,
      );
  }

  @override
  bool shouldRepaint(_HairlineFramePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.accentColor != accentColor;
}

class _ReducedMotionSplash extends StatefulWidget {
  const _ReducedMotionSplash({
    required this.tagline,
    required this.skipLabel,
    this.onSkip,
  });

  final String tagline;
  final String skipLabel;
  final VoidCallback? onSkip;

  @override
  State<_ReducedMotionSplash> createState() => _ReducedMotionSplashState();
}

class _ReducedMotionSplashState extends State<_ReducedMotionSplash> {
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _opacity = 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    return ColoredBox(
      color: c.navy900,
      child: AnimatedOpacity(
        opacity: _opacity,
        duration: const Duration(milliseconds: 300),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const _AtriumBackdrop(),
            const _ArchitecturalHairlineFrame(progress: 1),
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: s.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: 56, variant: BrandMarkVariant.ivory),
                    SizedBox(height: s.md),
                    Text(
                      'SJB Venue Hub',
                      textAlign: TextAlign.center,
                      style: t.display.withColor(c.onNavy),
                    ),
                    SizedBox(height: s.xs),
                    Container(width: 144, height: 1.5, color: c.brass500),
                    SizedBox(height: s.sm),
                    Text(
                      widget.tagline,
                      textAlign: TextAlign.center,
                      style: t.bodyLarge.withColor(c.onNavyMuted),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.onSkip != null)
              Positioned(
                top: s.xl,
                right: s.lg,
                child: SafeArea(
                  child: TextButton(
                    onPressed: widget.onSkip,
                    style: TextButton.styleFrom(foregroundColor: c.onNavy),
                    child: Text(widget.skipLabel),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
