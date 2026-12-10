import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

/// Vertical flip digit counter for add-on quantity steppers.
class FlipCounter extends StatelessWidget {
  const FlipCounter({
    required this.value,
    this.style,
    super.key,
  });

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? context.text.body.semibold).tabular;
    final reduce = context.motionPrefs.reduceMotion;

    if (reduce) {
      return Text('$value', style: effectiveStyle);
    }

    return RepaintBoundary(
      child: AnimatedSwitcher(
        duration: context.motion.fast,
        switchInCurve: context.motion.curveDecelerate,
        switchOutCurve: context.motion.curveAccelerate,
        transitionBuilder: (child, animation) {
          final offset = Tween<Offset>(
            begin: const Offset(0, 0.35),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        child: Text(
          '$value',
          key: ValueKey<int>(value),
          style: effectiveStyle,
        ),
      ),
    );
  }
}
