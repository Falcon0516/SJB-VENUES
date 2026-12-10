import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Diagonal architectural hatch pattern used for booked slots and pending holds.
class HatchPainter extends CustomPainter {
  const HatchPainter({
    required this.color,
    this.spacing = 8,
    this.strokeWidth = 1,
    this.backgroundColor,
  });

  final Color color;
  final double spacing;
  final double strokeWidth;
  final Color? backgroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (backgroundColor != null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor!);
    }

    canvas
      ..save()
      ..clipRect(Offset.zero & size);

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth;

    final maxExtent = size.width + size.height;
    for (var x = -size.height; x < maxExtent; x += spacing) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(HatchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.spacing != spacing ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.backgroundColor != backgroundColor;
}

class HatchedPattern extends StatelessWidget {
  const HatchedPattern({
    this.color,
    this.backgroundColor,
    this.spacing = 8,
    this.child,
    super.key,
  });

  final Color? color;
  final Color? backgroundColor;
  final double spacing;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return CustomPaint(
      painter: HatchPainter(
        color: color ?? c.line,
        backgroundColor: backgroundColor ?? c.ivory100,
        spacing: spacing,
      ),
      child: child,
    );
  }
}
