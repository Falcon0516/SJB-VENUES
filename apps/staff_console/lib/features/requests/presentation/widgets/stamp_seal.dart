import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

enum StampSealTone { approved, rejected, needsChanges }

/// Quiet, low-opacity architectural office seal shown on a decided folio (M21).
///
/// Includes the monochrome college emblem ④ in its centre and maps ring/ink
/// tones semantically: Approved = `success` green, Rejected = `danger` sacredRed,
/// Needs changes = `warning` gold. Never places portraits inside stamps.
class StampSeal extends StatelessWidget {
  const StampSeal({
    required this.label,
    this.isPositive = true,
    this.tone,
    this.subtitle,
    this.size = 104,
    super.key,
  });

  final String label;
  final bool isPositive;
  final StampSealTone? tone;
  final String? subtitle;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final effectiveTone =
        tone ?? (isPositive ? StampSealTone.approved : StampSealTone.rejected);
    final sealColor = switch (effectiveTone) {
      StampSealTone.approved => c.success,
      StampSealTone.rejected => c.danger,
      StampSealTone.needsChanges => c.warningInk,
    };
    final emblem = HeritageContent.of(context).emblem;

    return IgnorePointer(
      child: Opacity(
        opacity: 0.24,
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
                      ClipOval(
                        child: ColorFiltered(
                          colorFilter:
                              ColorFilter.mode(sealColor, BlendMode.modulate),
                          child: emblem.isSvg
                              ? const BrandMark(
                                  size: 20,
                                  variant: BrandMarkVariant.mono,
                                )
                              : Image(
                                  image: emblem.toImageProvider(),
                                  width: 22,
                                  height: 22,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const BrandMark(
                                    size: 20,
                                    variant: BrandMarkVariant.mono,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 2),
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
