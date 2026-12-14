import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:flutter/widgets.dart';

/// Hairline rule that animates drawing left-to-right (`420 ms`) on mount,
/// defaulting to [AppColors.gradGoldHairline] with optional ◆ diamond ornaments.
class DrawRule extends StatefulWidget {
  const DrawRule({
    this.width = 96,
    this.thickness = 1.5,
    this.color,
    this.gradient,
    this.showOrnaments = false,
    this.animate = true,
    this.duration,
    super.key,
  });

  final double width;
  final double thickness;
  final Color? color;
  final Gradient? gradient;
  final bool showOrnaments;
  final bool animate;
  final Duration? duration;

  @override
  State<DrawRule> createState() => _DrawRuleState();
}

class _DrawRuleState extends State<DrawRule>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration ?? const Duration(milliseconds: 420),
    );
    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant DrawRule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _controller.forward(from: 0);
      } else {
        _controller.value = 1;
      }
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
    final effectiveGradient = widget.color != null
        ? null
        : (widget.gradient ?? AppColors.gradGoldHairline);
    final effectiveColor = widget.color ?? context.colors.saffron400;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: context.motion.curveEmphasizedDecel,
    );
    final height = widget.showOrnaments
        ? (widget.thickness < 8 ? 8.0 : widget.thickness)
        : widget.thickness;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, _) {
          final progress = reduce ? 1.0 : curve.value;
          return SizedBox(
            width: widget.width,
            height: height,
            child: CustomPaint(
              painter: _RulePainter(
                progress: progress,
                color: effectiveColor,
                gradient: effectiveGradient,
                thickness: widget.thickness,
                showOrnaments: widget.showOrnaments,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RulePainter extends CustomPainter {
  const _RulePainter({
    required this.progress,
    required this.color,
    required this.gradient,
    required this.thickness,
    required this.showOrnaments,
  });

  final double progress;
  final Color color;
  final Gradient? gradient;
  final double thickness;
  final bool showOrnaments;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;

    final y = size.height / 2;
    final endX = size.width * p;
    final lineRect = Rect.fromLTWH(0, y - thickness / 2, size.width, thickness);

    final paint = Paint()
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    if (gradient != null) {
      paint.shader = gradient!.createShader(lineRect);
    } else {
      paint.color = color;
    }

    canvas.drawLine(Offset(0, y), Offset(endX, y), paint);

    if (showOrnaments) {
      final fillPaint = Paint()..style = PaintingStyle.fill;
      if (gradient != null) {
        fillPaint.shader = gradient!.createShader(lineRect);
      } else {
        fillPaint.color = color;
      }
      const stops = <double>[0.25, 0.5, 0.75];
      for (final stop in stops) {
        if (p < stop) continue;
        final cx = size.width * stop;
        final r = stop == 0.5 ? 3.5 : 2.5;
        final diamond = Path()
          ..moveTo(cx, y - r)
          ..lineTo(cx + r, y)
          ..lineTo(cx, y + r)
          ..lineTo(cx - r, y)
          ..close();
        canvas.drawPath(diamond, fillPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_RulePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.gradient != gradient ||
      oldDelegate.thickness != thickness ||
      oldDelegate.showOrnaments != showOrnaments;
}
