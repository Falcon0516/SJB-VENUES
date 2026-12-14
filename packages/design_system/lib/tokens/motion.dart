import 'package:flutter/material.dart';

/// Canonical motion tokens (UIUX §5.2 & §5.7 Realistic Motion Charter).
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

  // Saffron Atrium motion tokens (§5.2)
  Duration get scrollReveal => const Duration(milliseconds: 520);
  Duration get staggerGrid => const Duration(milliseconds: 60);
  int get staggerGridCap => 8;
  double get parallaxHeroFactor => 0.25;
  double get parallaxPlateFactor => 0.12;
  Duration get headerMorph => const Duration(milliseconds: 260);
  Duration get sheen => const Duration(milliseconds: 900);
  Duration get ringIdle => const Duration(seconds: 14);
  Duration get ringDraw => const Duration(milliseconds: 500);
  Duration get threadFill => const Duration(milliseconds: 420);
  Duration get rippleBurst => const Duration(milliseconds: 700);
  Duration get waveCell => const Duration(milliseconds: 12);
  Duration get splashSunrise => const Duration(milliseconds: 1200);

  Curve get curveStandard => const Cubic(0.2, 0, 0, 1);
  Curve get curveDecelerate => const Cubic(0, 0, 0, 1);
  Curve get curveAccelerate => const Cubic(0.3, 0, 1, 1);

  // Realistic Motion Charter (§5.7-B)
  Curve get curveEmphasizedDecel => const Cubic(0.05, 0.70, 0.10, 1);
  Curve get curveEmphasizedAccel => const Cubic(0.30, 0, 0.80, 0.15);

  SpringDescription get springSoft => const SpringDescription(
        mass: 1,
        stiffness: 220,
        damping: 26,
      );

  /// Critically damped settle spring (zeta ~= 1.01, zero visible oscillation).
  SpringDescription get springSettle => const SpringDescription(
        mass: 1,
        stiffness: 300,
        damping: 35,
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
  bool get disableReveal => reduceMotion;
  bool get disableSheen => reduceMotion;
  bool get disableHeaderScale => disableParallaxAndTilt;
  bool get disableSplashSequence => reduceMotion;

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
