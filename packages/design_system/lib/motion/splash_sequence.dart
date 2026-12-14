import 'dart:async';

import 'package:design_system/brand/heritage_banner_artwork.dart';
import 'package:design_system/brand/heritage_sheet.dart';
import 'package:design_system/motion/draw_rule.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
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

/// Procedural Midnight Navy + Saffron sunrise reveal splash sequence (UIUX §4.8.5):
/// `2800 ms` first launch, `900 ms` repeat launch, ending cleanly on the
/// dark [HeritageBannerArtwork] flat `#0F2238` band.
class SplashSequence extends StatefulWidget {
  const SplashSequence({
    required this.onComplete,
    this.controller,
    this.frames,
    this.framePaths,
    this.framePackage,
    this.backdropMotionBuilder,
    this.tagline = 'Spaces for every occasion',
    this.valuesLine = HeritageSheet.institutionalValues,
    this.skipLabel = 'Skip',
    this.enableSkip = true,
    this.showHeritageBanner = true,
    super.key,
  });

  final VoidCallback onComplete;
  final SplashController? controller;

  /// Legacy optional keyframe list retained for API compatibility.
  final List<ImageProvider>? frames;

  /// Legacy optional ordered frame asset paths retained for API compatibility.
  final List<String>? framePaths;

  /// Legacy optional package prefix retained for API compatibility.
  final String? framePackage;

  /// Optional builder for custom backdrop motion synchronized to splash progress (`0.0..1.0`).
  final Widget? Function(BuildContext context, double progress)?
      backdropMotionBuilder;

  final String tagline;
  final String valuesLine;
  final String skipLabel;
  final bool enableSkip;
  final bool showHeritageBanner;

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
    if (widget.showHeritageBanner) {
      HeritageBannerArtwork.precacheActiveVariant(context, forceDark: true);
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
        valuesLine: widget.valuesLine,
        skipLabel: widget.skipLabel,
        showHeritageBanner: widget.showHeritageBanner,
        onSkip: widget.enableSkip ? _handleSkip : null,
      );
    }

    return RepaintBoundary(
      child: ColoredBox(
        color: AppColors.heritageSurfaceDark,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) {
            final v = _anim.value;
            final isRepeat = _controller.isRepeatLaunch;
            final customBackdrop =
                widget.backdropMotionBuilder?.call(context, v);

            // Repeat launch: 200ms fade of static banner + lockup over 900ms total.
            final sunriseT = isRepeat
                ? 1.0
                : Interval(
                    0,
                    0.43,
                    curve: context.motion.curveEmphasizedDecel,
                  ).transform(v);
            final bannerOpacity = isRepeat
                ? const Interval(0, 0.25, curve: Curves.easeOut).transform(v)
                : Interval(0.11, 0.29, curve: context.motion.curveStandard)
                    .transform(v);
            final bannerSlideY = isRepeat ? 0.0 : 12.0 * (1 - bannerOpacity);
            final titleOpacity = isRepeat
                ? bannerOpacity
                : Interval(0.28, 0.45, curve: context.motion.curveStandard)
                    .transform(v);
            final taglineOpacity = isRepeat
                ? bannerOpacity
                : Interval(0.39, 0.55, curve: context.motion.curveStandard)
                    .transform(v);
            final taglineSlideY = isRepeat ? 0.0 : 12.0 * (1 - taglineOpacity);
            final actionsOpacity = isRepeat
                ? 1.0
                : Interval(0.50, 0.62, curve: context.motion.curveStandard)
                    .transform(v);
            final frameProgress = isRepeat
                ? 1.0
                : const Interval(0.05, 0.55, curve: Curves.easeOutCubic)
                    .transform(v);

            return Stack(
              fit: StackFit.expand,
              children: [
                const DecoratedBox(
                  decoration:
                      BoxDecoration(gradient: AppColors.gradIndigoNight),
                ),
                if (customBackdrop != null) customBackdrop,
                // gradSunrise rises from bottom but stays strictly below the banner band (§4.8.3).
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: 0.52,
                    widthFactor: 1,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: sunriseT.clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(0, 36.0 * (1 - sunriseT)),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: AppColors.gradSunrise,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _ArchitecturalHairlineFrame(progress: frameProgress),
                SafeArea(
                  child: Column(
                    children: [
                      if (widget.showHeritageBanner)
                        Opacity(
                          opacity: bannerOpacity.clamp(0.0, 1.0),
                          child: Transform.translate(
                            offset: Offset(0, bannerSlideY),
                            child: const HeritageBannerArtwork(forceDark: true),
                          ),
                        ),
                      const Spacer(),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: s.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Opacity(
                              opacity: titleOpacity.clamp(0.0, 1.0),
                              child: Text(
                                'SJB Venue Hub',
                                textAlign: TextAlign.center,
                                style: t.display.withColor(c.onNavy),
                              ),
                            ),
                            SizedBox(height: s.xs),
                            DrawRule(
                              width: 144,
                              animate: !isRepeat,
                              showOrnaments: true,
                            ),
                            SizedBox(height: s.sm),
                            Opacity(
                              opacity: taglineOpacity.clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(0, taglineSlideY),
                                child: Text(
                                  widget.tagline,
                                  textAlign: TextAlign.center,
                                  style: t.bodyLarge.withColor(c.onNavyMuted),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Padding(
                        padding: EdgeInsets.fromLTRB(s.lg, s.sm, s.lg, s.lg),
                        child: Opacity(
                          opacity: taglineOpacity.clamp(0.0, 1.0),
                          child: Text(
                            widget.valuesLine,
                            textAlign: TextAlign.center,
                            style: t.overline.withColor(c.onNavyMuted).copyWith(
                                  fontSize: 11,
                                  letterSpacing: 0.9,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.enableSkip && _canSkip)
                  Positioned(
                    top: s.xl,
                    right: s.lg,
                    child: SafeArea(
                      child: Opacity(
                        opacity: actionsOpacity.clamp(0.0, 1.0),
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
                  ),
              ],
            );
          },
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
                lineColor: c.saffron400.withValues(alpha: 0.34),
                accentColor: c.saffron400.withValues(alpha: 0.72),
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

class _ReducedMotionSplash extends StatelessWidget {
  const _ReducedMotionSplash({
    required this.tagline,
    required this.valuesLine,
    required this.skipLabel,
    required this.showHeritageBanner,
    this.onSkip,
  });

  final String tagline;
  final String valuesLine;
  final String skipLabel;
  final bool showHeritageBanner;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    return ColoredBox(
      color: AppColors.heritageSurfaceDark,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.gradIndigoNight),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: 0.52,
              widthFactor: 1,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.gradSunrise),
                ),
              ),
            ),
          ),
          const _ArchitecturalHairlineFrame(progress: 1),
          SafeArea(
            child: Column(
              children: [
                if (showHeritageBanner)
                  const HeritageBannerArtwork(forceDark: true),
                const Spacer(),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: s.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'SJB Venue Hub',
                        textAlign: TextAlign.center,
                        style: t.display.withColor(c.onNavy),
                      ),
                      SizedBox(height: s.xs),
                      const DrawRule(
                        width: 144,
                        animate: false,
                        showOrnaments: true,
                      ),
                      SizedBox(height: s.sm),
                      Text(
                        tagline,
                        textAlign: TextAlign.center,
                        style: t.bodyLarge.withColor(c.onNavyMuted),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.sm, s.lg, s.lg),
                  child: Text(
                    valuesLine,
                    textAlign: TextAlign.center,
                    style: t.overline.withColor(c.onNavyMuted).copyWith(
                          fontSize: 11,
                          letterSpacing: 0.9,
                        ),
                  ),
                ),
              ],
            ),
          ),
          if (onSkip != null)
            Positioned(
              top: s.xl,
              right: s.lg,
              child: SafeArea(
                child: TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(foregroundColor: c.onNavy),
                  child: Text(skipLabel),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
