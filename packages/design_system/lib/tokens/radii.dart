import 'package:flutter/material.dart';

/// Canonical corner radii: 8 (inputs, chips), 14 (cards), 22 (hero cards, sheets), full (pills, avatars).
@immutable
class AppRadii extends ThemeExtension<AppRadii> {
  const AppRadii();

  static const AppRadii standard = AppRadii();

  double get sm => 8;
  double get md => 14;
  double get lg => 22;
  double get full => 9999;

  BorderRadius get smBorder => BorderRadius.circular(sm);
  BorderRadius get mdBorder => BorderRadius.circular(md);
  BorderRadius get lgBorder => BorderRadius.circular(lg);
  BorderRadius get fullBorder => BorderRadius.circular(full);

  @override
  AppRadii copyWith() => this;

  @override
  AppRadii lerp(ThemeExtension<AppRadii>? other, double t) => this;
}
