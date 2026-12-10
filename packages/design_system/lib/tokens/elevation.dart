import 'package:flutter/material.dart';

/// Warm navy-tinted elevation shadows (blueprint §14.4).
@immutable
class AppElevation extends ThemeExtension<AppElevation> {
  const AppElevation({
    required this.e1,
    required this.e2,
    required this.e3,
  });

  static const AppElevation light = AppElevation(
    e1: [
      BoxShadow(
        offset: Offset(0, 1),
        blurRadius: 2,
        color: Color(0x0F14202E),
      ),
    ],
    e2: [
      BoxShadow(
        offset: Offset(0, 8),
        blurRadius: 24,
        color: Color(0x1A14202E),
      ),
    ],
    e3: [
      BoxShadow(
        offset: Offset(0, 20),
        blurRadius: 48,
        color: Color(0x2914202E),
      ),
    ],
  );

  static const AppElevation dark = AppElevation(
    e1: [
      BoxShadow(
        offset: Offset(0, 1),
        blurRadius: 2,
        color: Color(0x3D000000),
      ),
    ],
    e2: [
      BoxShadow(
        offset: Offset(0, 8),
        blurRadius: 24,
        color: Color(0x52000000),
      ),
    ],
    e3: [
      BoxShadow(
        offset: Offset(0, 20),
        blurRadius: 48,
        color: Color(0x66000000),
      ),
    ],
  );

  final List<BoxShadow> e1;
  final List<BoxShadow> e2;
  final List<BoxShadow> e3;

  @override
  AppElevation copyWith({
    List<BoxShadow>? e1,
    List<BoxShadow>? e2,
    List<BoxShadow>? e3,
  }) {
    return AppElevation(
      e1: e1 ?? this.e1,
      e2: e2 ?? this.e2,
      e3: e3 ?? this.e3,
    );
  }

  @override
  AppElevation lerp(ThemeExtension<AppElevation>? other, double t) {
    if (other is! AppElevation) return this;
    return t < 0.5 ? this : other;
  }
}
