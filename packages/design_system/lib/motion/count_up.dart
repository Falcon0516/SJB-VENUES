import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

/// Smoothly counts numeric values (e.g. INR totals or KPI integers) with tabular figures.
class CountUp extends StatelessWidget {
  const CountUp({
    required this.value,
    this.formatter,
    this.style,
    this.duration,
    super.key,
  });

  final int value;
  final String Function(int value)? formatter;
  final TextStyle? style;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? context.text.h2).tabular;
    final reduce = context.motionPrefs.reduceMotion;
    final format = formatter ?? (int v) => '$v';

    if (reduce) {
      return Text(format(value), style: effectiveStyle);
    }

    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: value.toDouble()),
        duration: duration ?? context.motion.countUp,
        curve: context.motion.curveStandard,
        builder: (context, animatedValue, _) {
          return Text(
            format(animatedValue.round()),
            style: effectiveStyle,
          );
        },
      ),
    );
  }
}
