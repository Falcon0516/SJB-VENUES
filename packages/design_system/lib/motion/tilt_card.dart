import 'dart:math' as math;

import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Subtle pointer-tracking tilt card (up to 3 deg on web/desktop) with soft light highlight.
/// Automatically disables tilt under reduced-motion or low-power mode.
class TiltCard extends StatefulWidget {
  const TiltCard({
    required this.child,
    this.maxAngleDegrees = 3.0,
    this.borderRadius,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final double maxAngleDegrees;
  final BorderRadius? borderRadius;
  final bool enabled;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> {
  Offset _pointer = Offset.zero;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disableTilt = !widget.enabled ||
        context.motionPrefs.disableParallaxAndTilt ||
        (!kIsWeb &&
            defaultTargetPlatform != TargetPlatform.macOS &&
            defaultTargetPlatform != TargetPlatform.windows &&
            defaultTargetPlatform != TargetPlatform.linux);

    if (disableTilt) {
      return widget.child;
    }

    final maxRad = widget.maxAngleDegrees * (math.pi / 180.0);
    final rotX = _hovered ? -_pointer.dy * maxRad : 0.0;
    final rotY = _hovered ? _pointer.dx * maxRad : 0.0;

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() {
              _hovered = false;
              _pointer = Offset.zero;
            }),
            onHover: (event) {
              final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 320;
              final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 240;
              final nx = ((event.localPosition.dx / w) * 2 - 1).clamp(-1.0, 1.0);
              final ny = ((event.localPosition.dy / h) * 2 - 1).clamp(-1.0, 1.0);
              setState(() => _pointer = Offset(nx, ny));
            },
            child: TweenAnimationBuilder<Offset>(
              tween: Tween<Offset>(end: Offset(rotX, rotY)),
              duration: context.motion.fast,
              curve: context.motion.curveStandard,
              builder: (context, angles, child) {
                final matrix = Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateX(angles.dx)
                  ..rotateY(angles.dy);
                return Transform(
                  alignment: Alignment.center,
                  transform: matrix,
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      child!,
                      if (_hovered)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ClipRRect(
                              borderRadius:
                                  widget.borderRadius ?? context.radii.mdBorder,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: RadialGradient(
                                    center: Alignment(_pointer.dx, _pointer.dy),
                                    radius: 0.85,
                                    colors: [
                                      context.colors.ivory50.withValues(alpha: 0.08),
                                      context.colors.ivory50.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
              child: widget.child,
            ),
          );
        },
      ),
    );
  }
}
