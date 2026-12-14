import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/draw_ring.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Restrained payment-success blessing moment (M13):
/// three expanding saffron ripple rings (`rippleBurst` 700 ms, 120 ms offsets),
/// [AnimatedCheck], optional subtle [AppIcons.lotus] accent, and rising [passCard].
///
/// Plays once (never loops, zero confetti) and snaps to the final frame under
/// Reduce Motion (§5.4).
class PaymentBlessing extends StatefulWidget {
  const PaymentBlessing({
    this.passCard,
    this.showLotus = true,
    this.ringSize = 96,
    this.onComplete,
    super.key,
  });

  final Widget? passCard;
  final bool showLotus;
  final double ringSize;
  final VoidCallback? onComplete;

  @override
  State<PaymentBlessing> createState() => _PaymentBlessingState();
}

class _PaymentBlessingState extends State<PaymentBlessing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete?.call();
      }
    });

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final reduce =
        context.motionPrefs.reduceMotion || context.motionPrefs.disableLoops;
    final totalSize = widget.ringSize * 1.9;

    if (reduce) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: totalSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                DrawRing(
                  size: widget.ringSize,
                  progress: 1,
                  color: c.saffron400,
                  child: AppIcon(
                    AppIcons.check,
                    size: widget.ringSize * 0.42,
                    color: c.saffron400,
                  ),
                ),
                if (widget.showLotus)
                  Positioned(
                    bottom: 6,
                    child: AppIcon(
                      AppIcons.lotus,
                      size: 20,
                      color: c.saffron300,
                    ),
                  ),
              ],
            ),
          ),
          if (widget.passCard != null) ...[
            SizedBox(height: s.md),
            widget.passCard!,
          ],
        ],
      );
    }

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: totalSize,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final v = _controller.value;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      _BlessingRippleRing(
                        progress: _ringProgress(v, i),
                        baseSize: widget.ringSize,
                        color: c.saffron400,
                      ),
                    AnimatedCheck(
                      size: widget.ringSize,
                      ringColor: c.saffron400,
                      checkColor: c.saffron400,
                    ),
                    if (widget.showLotus)
                      Positioned(
                        bottom: 6,
                        child: Opacity(
                          opacity:
                              const Interval(0.50, 0.85, curve: Curves.easeOut)
                                  .transform(v),
                          child: AppIcon(
                            AppIcons.lotus,
                            size: 20,
                            color: c.saffron300,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          if (widget.passCard != null) ...[
            SizedBox(height: s.md),
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final cardT = Interval(
                  0.40,
                  0.90,
                  curve: context.motion.curveEmphasizedDecel,
                ).transform(_controller.value);
                return Opacity(
                  opacity: cardT,
                  child: Transform.translate(
                    offset: Offset(0, 24 * (1 - cardT)),
                    child: child,
                  ),
                );
              },
              child: widget.passCard,
            ),
          ],
        ],
      ),
    );
  }

  double _ringProgress(double totalT, int index) {
    // 120 ms offsets across 1100 ms total (~0.11 per step), 700 ms duration (~0.64).
    final start = index * 0.11;
    final end = (start + 0.64).clamp(0.0, 1.0);
    return Interval(start, end, curve: const Cubic(0.05, 0.70, 0.10, 1))
        .transform(totalT);
  }
}

class _BlessingRippleRing extends StatelessWidget {
  const _BlessingRippleRing({
    required this.progress,
    required this.baseSize,
    required this.color,
  });

  final double progress;
  final double baseSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0 || progress >= 1) return const SizedBox.shrink();
    final scale = 1.0 + (0.85 * progress);
    final alpha = (0.55 * (1 - progress)).clamp(0.0, 1.0);
    return Transform.scale(
      scale: scale,
      child: SizedBox.square(
        dimension: baseSize,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: alpha),
              width: 1.75,
            ),
          ),
        ),
      ),
    );
  }
}
