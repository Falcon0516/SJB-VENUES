import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Thin brass rule that animates drawing left-to-right (420 ms) on mount.
class DrawRule extends StatefulWidget {
  const DrawRule({
    this.width = 96,
    this.thickness = 1.5,
    this.color,
    this.animate = true,
    this.duration,
    super.key,
  });

  final double width;
  final double thickness;
  final Color? color;
  final bool animate;
  final Duration? duration;

  @override
  State<DrawRule> createState() => _DrawRuleState();
}

class _DrawRuleState extends State<DrawRule> with SingleTickerProviderStateMixin {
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
    final effectiveColor = widget.color ?? context.colors.brass500;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: context.motion.curveStandard,
    );

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, _) {
          final progress = reduce ? 1.0 : curve.value;
          return SizedBox(
            width: widget.width,
            height: widget.thickness,
            child: CustomPaint(
              painter: _RulePainter(
                progress: progress,
                color: effectiveColor,
                thickness: widget.thickness,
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
    required this.thickness,
  });

  final double progress;
  final Color color;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width * progress.clamp(0, 1), y),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RulePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.thickness != thickness;
}
