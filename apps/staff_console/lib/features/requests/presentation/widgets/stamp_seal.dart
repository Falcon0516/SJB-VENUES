import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

/// Quiet, low-opacity architectural seal shown on a decided folio (`DESIGN_CONCEPT.md` §5).
class StampSeal extends StatelessWidget {
  const StampSeal({
    required this.label,
    this.isPositive = true,
    this.subtitle,
    this.size = 96,
    super.key,
  });

  final String label;
  final bool isPositive;
  final String? subtitle;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final sealColor = isPositive ? c.brass500 : c.danger;

    return IgnorePointer(
      child: Opacity(
        opacity: 0.22,
        child: Transform.rotate(
          angle: -math.pi / 18,
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _StampSealPainter(color: sealColor),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(context.space.xs),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'SJBIT',
                        style: t.overline.withColor(sealColor),
                        textAlign: TextAlign.center,
                      ),
                      Text(
                        label.toUpperCase(),
                        style: t.caption.semibold.withColor(sealColor),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: t.overline.withColor(sealColor),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StampSealPainter extends CustomPainter {
  const _StampSealPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2 - 2;
    final innerRadius = outerRadius - 6;

    final outerPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75;
    final innerPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas
      ..drawCircle(center, outerRadius, outerPaint)
      ..drawCircle(center, innerRadius, innerPaint);

    // Subtle horizontal rule lines for institutional stamp clarity
    final halfLine = innerRadius * 0.72;
    canvas
      ..drawLine(
        Offset(center.dx - halfLine, center.dy - 14),
        Offset(center.dx + halfLine, center.dy - 14),
        innerPaint,
      )
      ..drawLine(
        Offset(center.dx - halfLine, center.dy + 14),
        Offset(center.dx + halfLine, center.dy + 14),
        innerPaint,
      );
  }

  @override
  bool shouldRepaint(_StampSealPainter oldDelegate) =>
      oldDelegate.color != color;
}
