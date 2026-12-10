import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Minimalist sparkline that draws left-to-right on mount for KPI tiles.
class Sparkline extends StatefulWidget {
  const Sparkline({
    required this.values,
    this.width = 72,
    this.height = 28,
    this.color,
    this.strokeWidth = 1.75,
    super.key,
  });

  final List<double> values;
  final double width;
  final double height;
  final Color? color;
  final double strokeWidth;

  @override
  State<Sparkline> createState() => _SparklineState();
}

class _SparklineState extends State<Sparkline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.motionPrefs.reduceMotion;
    final color = widget.color ?? context.colors.brass500;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final p = reduce
              ? 1.0
              : context.motion.curveStandard.transform(_controller.value);
          return SizedBox(
            width: widget.width,
            height: widget.height,
            child: CustomPaint(
              painter: _SparklinePainter(
                values: widget.values,
                progress: p,
                color: color,
                strokeWidth: widget.strokeWidth,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({
    required this.values,
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final List<double> values;
  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || progress <= 0) return;

    var minVal = values.first;
    var maxVal = values.first;
    for (final v in values) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }
    final range = (maxVal - minVal).abs() < 0.0001 ? 1.0 : maxVal - minVal;
    final padY = strokeWidth;
    final usableH = (size.height - padY * 2).clamp(1.0, size.height);

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final normalized = (values[i] - minVal) / range;
      final y = size.height - padY - normalized * usableH;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in path.computeMetrics()) {
      final segment = metric.extractPath(0, metric.length * progress);
      canvas.drawPath(segment, paint);
    }
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.values != values ||
      oldDelegate.color != color;
}
