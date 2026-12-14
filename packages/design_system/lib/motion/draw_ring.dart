import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:flutter/widgets.dart';

/// Draws a thin saffron completion ring (`500 ms`) using [PathMetric].
class DrawRing extends StatefulWidget {
  const DrawRing({
    this.size = 72,
    this.strokeWidth = 2.5,
    this.progress,
    this.color,
    this.gradient,
    this.trackColor,
    this.child,
    super.key,
  });

  final double size;
  final double strokeWidth;

  /// When null, animates from 0 to 1 on mount. When non-null, renders that exact progress (0..1).
  final double? progress;
  final Color? color;
  final Gradient? gradient;
  final Color? trackColor;
  final Widget? child;

  @override
  State<DrawRing> createState() => _DrawRingState();
}

class _DrawRingState extends State<DrawRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    if (widget.progress == null) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.motionPrefs.reduceMotion;
    final ringColor = widget.color ?? context.colors.saffron400;
    final ringGradient =
        widget.color != null ? null : (widget.gradient ?? AppColors.gradKesari);
    final track = widget.trackColor ?? context.colors.line;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final p = widget.progress ??
              (reduce
                  ? 1.0
                  : context.motion.curveEmphasizedDecel
                      .transform(_controller.value));
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _RingPainter(
                progress: p.clamp(0, 1),
                color: ringColor,
                gradient: ringGradient,
                trackColor: track,
                strokeWidth: widget.strokeWidth,
              ),
              child: Center(child: child),
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.gradient,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Gradient? gradient;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final trackPaint = Paint()
      ..color = trackColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawOval(rect, trackPaint);

    if (progress <= 0) return;

    final path = Path()
      ..addArc(rect, -math.pi / 2, math.pi * 2 * progress.clamp(0, 1));
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    if (gradient != null) {
      ringPaint.shader = gradient!.createShader(rect);
    } else {
      ringPaint.color = color;
    }

    for (final metric in path.computeMetrics()) {
      final segment = metric.extractPath(0, metric.length);
      canvas.drawPath(segment, ringPaint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.gradient != gradient ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Payment / approval confirmation check: saffron ring draws (500 ms), then check strokes in.
class AnimatedCheck extends StatefulWidget {
  const AnimatedCheck({
    this.size = 80,
    this.ringColor,
    this.checkColor,
    this.onComplete,
    super.key,
  });

  final double size;
  final Color? ringColor;
  final Color? checkColor;
  final VoidCallback? onComplete;

  @override
  State<AnimatedCheck> createState() => _AnimatedCheckState();
}

class _AnimatedCheckState extends State<AnimatedCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onComplete?.call();
        }
      });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.motionPrefs.reduceMotion;
    final ringColor = widget.ringColor ?? context.colors.saffron400;
    final checkColor = widget.checkColor ?? context.colors.success;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = reduce ? 1.0 : _controller.value;
          final ringProgress =
              const Interval(0, 0.62, curve: Cubic(0.05, 0.70, 0.10, 1))
                  .transform(t);
          final checkProgress =
              const Interval(0.55, 1, curve: Cubic(0.05, 0.70, 0.10, 1))
                  .transform(t);
          return DrawRing(
            size: widget.size,
            progress: ringProgress,
            color: ringColor,
            child: SizedBox(
              width: widget.size * 0.48,
              height: widget.size * 0.48,
              child: CustomPaint(
                painter: _CheckPainter(
                  progress: checkProgress,
                  color: checkColor,
                  strokeWidth: 2.5,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.12, size.height * 0.54)
      ..lineTo(size.width * 0.40, size.height * 0.80)
      ..lineTo(size.width * 0.88, size.height * 0.24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in path.computeMetrics()) {
      final extract = metric.extractPath(0, metric.length * progress);
      canvas.drawPath(extract, paint);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
