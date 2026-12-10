import 'package:flutter/material.dart';

/// Canonical motion tokens (blueprint §16.2 & DESIGN_CONCEPT.md §9).
@immutable
class AppMotion extends ThemeExtension<AppMotion> {
  const AppMotion();

  static const AppMotion standard = AppMotion();

  Duration get instant => const Duration(milliseconds: 90);
  Duration get fast => const Duration(milliseconds: 160);
  Duration get base => const Duration(milliseconds: 260);
  Duration get slow => const Duration(milliseconds: 420);
  Duration get hero => const Duration(milliseconds: 600);

  Duration get drawRule => const Duration(milliseconds: 420);
  Duration get drawRing => const Duration(milliseconds: 500);
  Duration get countUp => const Duration(milliseconds: 700);
  Duration get gaugeSweep => const Duration(milliseconds: 600);
  Duration get shimmer => const Duration(milliseconds: 1400);
  Duration get skeletonCrossfade => const Duration(milliseconds: 200);
  Duration get kenBurns => const Duration(seconds: 12);

  Duration get staggerFast => const Duration(milliseconds: 40);
  Duration get staggerBase => const Duration(milliseconds: 60);
  Duration get staggerSlow => const Duration(milliseconds: 80);

  Curve get curveStandard => const Cubic(0.2, 0, 0, 1);
  Curve get curveDecelerate => const Cubic(0, 0, 0, 1);
  Curve get curveAccelerate => const Cubic(0.3, 0, 1, 1);

  SpringDescription get springSoft => const SpringDescription(
        mass: 1,
        stiffness: 220,
        damping: 26,
      );

  @override
  AppMotion copyWith() => this;

  @override
  AppMotion lerp(ThemeExtension<AppMotion>? other, double t) => this;
}

/// Global motion & accessibility preferences (reduce-motion + low-power mode).
@immutable
class MotionPreferences {
  const MotionPreferences({
    this.reduceMotion = false,
    this.lowPowerMode = false,
  });

  final bool reduceMotion;
  final bool lowPowerMode;

  bool get disableParallaxAndTilt => reduceMotion || lowPowerMode;
  bool get disableLoops => reduceMotion || lowPowerMode;

  Duration effectiveDuration(Duration normal, {Duration? reduced}) {
    if (!reduceMotion) return normal;
    return reduced ?? Duration.zero;
  }

  MotionPreferences copyWith({bool? reduceMotion, bool? lowPowerMode}) {
    return MotionPreferences(
      reduceMotion: reduceMotion ?? this.reduceMotion,
      lowPowerMode: lowPowerMode ?? this.lowPowerMode,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MotionPreferences &&
          other.reduceMotion == reduceMotion &&
          other.lowPowerMode == lowPowerMode);

  @override
  int get hashCode => Object.hash(reduceMotion, lowPowerMode);
}

class MotionPreferencesScope extends InheritedWidget {
  const MotionPreferencesScope({
    required this.preferences,
    required super.child,
    super.key,
  });

  final MotionPreferences preferences;

  static MotionPreferences of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<MotionPreferencesScope>();
    final mediaReduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final base = scope?.preferences ?? const MotionPreferences();
    if (mediaReduce && !base.reduceMotion) {
      return base.copyWith(reduceMotion: true);
    }
    return base;
  }

  @override
  bool updateShouldNotify(MotionPreferencesScope oldWidget) =>
      oldWidget.preferences != preferences;
}
