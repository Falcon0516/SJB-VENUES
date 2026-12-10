import 'dart:math' as math;

import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Restrained thin brass pull-to-refresh wrapper (no generic Material spinner).
class AppPullToRefreshIndicator extends StatelessWidget {
  const AppPullToRefreshIndicator({
    required this.onRefresh,
    required this.child,
    super.key,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RefreshIndicator.adaptive(
      onRefresh: onRefresh,
      color: c.brass500,
      backgroundColor: c.surfaceRaised,
      strokeWidth: 2,
      child: child,
    );
  }
}

/// Custom thin brass arc indicator usable inside custom refresh headers.
class BrassArcIndicator extends StatefulWidget {
  const BrassArcIndicator({
    this.size = 24,
    this.progress,
    super.key,
  });

  final double size;
  final double? progress;

  @override
  State<BrassArcIndicator> createState() => _BrassArcIndicatorState();
}

class _BrassArcIndicatorState extends State<BrassArcIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpin();
  }

  @override
  void didUpdateWidget(covariant BrassArcIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSpin();
  }

  void _syncSpin() {
    final shouldSpin =
        widget.progress == null && !context.motionPrefs.disableLoops;
    if (shouldSpin) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final p = widget.progress;
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _BrassArcPainter(
                color: c.brass500,
                startAngle: p == null ? _controller.value * math.pi * 2 : -math.pi / 2,
                sweepAngle: p == null ? math.pi * 1.15 : (p.clamp(0, 1) * math.pi * 1.8),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BrassArcPainter extends CustomPainter {
  const _BrassArcPainter({
    required this.color,
    required this.startAngle,
    required this.sweepAngle,
  });

  final Color color;
  final double startAngle;
  final double sweepAngle;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    canvas.drawArc(
      rect,
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BrassArcPainter oldDelegate) =>
      oldDelegate.startAngle != startAngle ||
      oldDelegate.sweepAngle != sweepAngle ||
      oldDelegate.color != color;
}
