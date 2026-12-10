import 'dart:async';

import 'package:design_system/brand/brand_mark.dart';
import 'package:design_system/motion/draw_rule.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/assets.dart';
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
      ? const Duration(milliseconds: 1500)
      : const Duration(milliseconds: 6200);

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

/// Code-driven 60 fps keyframe splash timeline (file 04 §3.2):
/// 0.00-0.60 s: Static first frame k1 with subtle dolly (1.00 -> 1.06)
/// 0.60-1.60 s: Cross-dissolve k1 -> k2
/// 1.60-2.80 s: Cut-dissolve to k3 with warm rising light reveal
/// 2.80-3.80 s: Horizontal pan across k4 (+4%)
/// 3.80-4.60 s: k5 gentle push-out
/// 4.60-5.20 s: Fade to k6 navy end plate
/// 5.20-5.80 s: Fraunces wordmark fades in, brass rule draws, welcome line fades in
/// 5.80-6.20 s: Hold & notify completion
class SplashSequence extends StatefulWidget {
  const SplashSequence({
    required this.onComplete,
    this.controller,
    this.frames,
    this.tagline = 'Spaces for every occasion',
    this.skipLabel = 'Skip',
    this.enableSkip = true,
    super.key,
  });

  final VoidCallback onComplete;
  final SplashController? controller;

  /// Optional 6 keyframe [ImageProvider]s (`k1..k6`); defaults to bundled navy architectural plates.
  final List<ImageProvider>? frames;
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
  bool _precacheStarted = false;

  List<ImageProvider> get _plates {
    final provided = widget.frames;
    if (provided != null && provided.length >= 6) return provided;
    return [
      for (final asset in AppDecorAssets.defaultSplashPlates) asset.fullImage(),
    ];
  }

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
      _skipTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _canSkip = true);
      });
    }
    _anim.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precacheStarted) {
      _precacheStarted = true;
      for (final img in _plates) {
        precacheImage(img, context);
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
    final plates = _plates;

    if (reduce) {
      return _ReducedMotionSplash(
        plate: plates.last,
        tagline: widget.tagline,
        skipLabel: widget.skipLabel,
        onSkip: widget.enableSkip ? _handleSkip : null,
      );
    }

    if (_controller.isRepeatLaunch) {
      return RepaintBoundary(
        child: ColoredBox(
          color: c.navy900,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: 0.32,
                child: Image(image: plates.last, fit: BoxFit.cover),
              ),
              Center(
                child: Padding(
                  padding: EdgeInsets.all(s.lg),
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (context, _) {
                      final fade = const Interval(0, 0.35).transform(_anim.value);
                      return Opacity(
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
                              style: t.display.withColor(c.onNavy),
                            ),
                            SizedBox(height: s.xs),
                            DrawRule(
                              width: 132,
                              color: c.brass500,
                            ),
                            SizedBox(height: s.sm),
                            Text(
                              widget.tagline,
                              style: t.bodyLarge.withColor(c.onNavyMuted),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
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
            // Normalized timelines matching 0.0..6.2s
            final k1Scale =
                1.0 + 0.06 * const Interval(0, 0.258).transform(v);
            final k2Opacity = const Interval(0.097, 0.14).transform(v);
            final k3Opacity = const Interval(0.258, 0.30).transform(v);
            final k3LightSweep = const Interval(0.258, 0.452).transform(v);
            final k4Opacity = const Interval(0.452, 0.49).transform(v);
            final k4Pan = const Interval(0.452, 0.613).transform(v);
            final k5Opacity = const Interval(0.613, 0.65).transform(v);
            final k5Scale =
                1.05 - 0.05 * const Interval(0.613, 0.742).transform(v);
            final k6Opacity = const Interval(0.742, 0.839).transform(v);
            final wordmarkOpacity = const Interval(0.839, 0.90).transform(v);
            final ruleProgress = const Interval(0.855, 0.923).transform(v);
            final taglineOpacity = const Interval(0.905, 0.945).transform(v);

            return Stack(
              fit: StackFit.expand,
              children: [
                Transform.scale(
                  scale: k1Scale,
                  child: Image(image: plates[0], fit: BoxFit.cover),
                ),
                if (k2Opacity > 0)
                  Opacity(
                    opacity: k2Opacity,
                    child: Transform.scale(
                      scale: k1Scale,
                      child: Image(image: plates[1], fit: BoxFit.cover),
                    ),
                  ),
                if (k3Opacity > 0)
                  Opacity(
                    opacity: k3Opacity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image(image: plates[2], fit: BoxFit.cover),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                c.brass500.withValues(
                                  alpha: 0.24 * (1 - k3LightSweep),
                                ),
                                c.navy900.withValues(alpha: 0.15),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (k4Opacity > 0)
                  Opacity(
                    opacity: k4Opacity,
                    child: Transform.translate(
                      offset: Offset(-18 * k4Pan, 0),
                      child: Transform.scale(
                        scale: 1.05,
                        child: Image(image: plates[3], fit: BoxFit.cover),
                      ),
                    ),
                  ),
                if (k5Opacity > 0)
                  Opacity(
                    opacity: k5Opacity,
                    child: Transform.scale(
                      scale: k5Scale,
                      child: Image(image: plates[4], fit: BoxFit.cover),
                    ),
                  ),
                if (k6Opacity > 0)
                  Opacity(
                    opacity: k6Opacity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: c.navy900),
                        Opacity(
                          opacity: 0.34,
                          child: Image(image: plates[5], fit: BoxFit.cover),
                        ),
                      ],
                    ),
                  ),
                // Architectural scrim so wordmark is always crisp
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        c.navy950.withValues(alpha: 0.25),
                        c.navy950.withValues(alpha: 0.52),
                      ],
                    ),
                  ),
                ),
                // End-frame wordmark + brass rule + welcome line
                Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: s.lg),
                    child: Opacity(
                      opacity: wordmarkOpacity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BrandMark(
                            size: 60,
                            variant: BrandMarkVariant.ivory,
                          ),
                          SizedBox(height: s.md),
                          Text(
                            'SJB Venue Hub',
                            textAlign: TextAlign.center,
                            style: t.display.withColor(c.onNavy),
                          ),
                          SizedBox(height: s.xs),
                          Container(
                            width: 140 * ruleProgress.clamp(0.0, 1.0),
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

class _ReducedMotionSplash extends StatefulWidget {
  const _ReducedMotionSplash({
    required this.plate,
    required this.tagline,
    required this.skipLabel,
    this.onSkip,
  });

  final ImageProvider plate;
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
            Opacity(
              opacity: 0.25,
              child: Image(image: widget.plate, fit: BoxFit.cover),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 56, variant: BrandMarkVariant.ivory),
                  SizedBox(height: s.md),
                  Text('SJB Venue Hub', style: t.display.withColor(c.onNavy)),
                  SizedBox(height: s.xs),
                  Container(width: 140, height: 1.5, color: c.brass500),
                  SizedBox(height: s.sm),
                  Text(widget.tagline, style: t.bodyLarge.withColor(c.onNavyMuted)),
                ],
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
