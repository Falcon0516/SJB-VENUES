import 'dart:math' as math;

import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

/// Circular match score gauge that sweeps smoothly over 600 ms.
class MatchGauge extends StatefulWidget {
  const MatchGauge({
    required this.percentage,
    this.size = 56,
    this.strokeWidth = 3.5,
    this.labelStyle,
    this.textColor,
    this.trackColor,
    this.activeColor,
    super.key,
  });

  /// Score from 0 to 100.
  final int percentage;
  final double size;
  final double strokeWidth;
  final TextStyle? labelStyle;
  final Color? textColor;
  final Color? trackColor;
  final Color? activeColor;

  @override
  State<MatchGauge> createState() => _MatchGaugeState();
}

class _MatchGaugeState extends State<MatchGauge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
  }

  @override
  void didUpdateWidget(covariant MatchGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.percentage != widget.percentage) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.percentage.clamp(0, 100);
    final reduce = context.motionPrefs.reduceMotion;
    final c = context.colors;
    final inheritedColor = DefaultTextStyle.of(context).style.color;
    final hasLightInheritedText = inheritedColor != null &&
        inheritedColor.computeLuminance() > 0.5;
    final onDark = context.isOnDarkSurface || hasLightInheritedText;
    final resolvedTextColor = widget.textColor ?? (onDark ? c.onNavy : c.ink);
    final resolvedTrackColor =
        widget.trackColor ?? (onDark ? c.lineOnDark : c.line);
    final resolvedActiveColor = widget.activeColor ??
        (target >= 75
            ? c.brass500
            : (onDark ? c.onNavyMuted : c.navy900));
    final style = (widget.labelStyle ?? context.text.caption.semibold).tabular;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = reduce
              ? 1.0
              : context.motion.curveStandard.transform(_controller.value);
          final progress = (target / 100.0) * t;
          final displayPct = (target * t).round();
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _MatchGaugePainter(
                progress: progress,
                activeColor: resolvedActiveColor,
                trackColor: resolvedTrackColor,
                strokeWidth: widget.strokeWidth,
              ),
              child: Center(
                child: Text(
                  '$displayPct%',
                  style: style.withColor(resolvedTextColor),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MatchGaugePainter extends CustomPainter {
  const _MatchGaugePainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color activeColor;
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
    canvas.drawOval(
      rect,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    if (progress <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0, 1),
      false,
      Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_MatchGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
