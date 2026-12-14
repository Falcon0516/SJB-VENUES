import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Scroll-linked 1:1 hero parallax (M3): translates `scrollY * factor` (default
/// `0.25`) and optionally scales `1.08 -> 1.00` over the first `320 px` of
/// scroll.
///
/// Disabled cleanly when `context.motionPrefs.disableParallaxAndTilt` is true.
class ParallaxHero extends StatelessWidget {
  const ParallaxHero({
    required this.child,
    this.controller,
    this.factor = 0.25,
    this.scaleRange = 320,
    this.enableScale = true,
    super.key,
  });

  final Widget child;
  final ScrollController? controller;
  final double factor;
  final double scaleRange;
  final bool enableScale;

  @override
  Widget build(BuildContext context) {
    if (context.motionPrefs.disableParallaxAndTilt) {
      return child;
    }

    final Listenable? listenable =
        controller ?? Scrollable.maybeOf(context)?.position;
    if (listenable == null) {
      return child;
    }

    return RepaintBoundary(
      child: ClipRect(
        child: ListenableBuilder(
          listenable: listenable,
          child: child,
          builder: (context, innerChild) {
            final y = _resolveOffset(listenable);
            final clampedY = y.clamp(0.0, scaleRange);
            final scale =
                enableScale ? 1.08 - (clampedY / scaleRange) * 0.08 : 1.0;

            return Transform.translate(
              offset: Offset(0, y * factor),
              child: enableScale
                  ? Transform.scale(scale: scale, child: innerChild)
                  : innerChild,
            );
          },
        ),
      ),
    );
  }

  double _resolveOffset(Listenable listenable) {
    if (listenable is ScrollController) {
      return listenable.hasClients ? listenable.offset : 0;
    }
    if (listenable is ScrollPosition) {
      return listenable.hasPixels ? listenable.pixels : 0;
    }
    return 0;
  }
}
