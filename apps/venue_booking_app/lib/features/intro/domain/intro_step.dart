import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';

@immutable
class IntroStep {
  const IntroStep({
    required this.numeral,
    required this.title,
    required this.description,
    required this.assetPath,
    required this.fallbackAsset,
    required this.icon,
  });

  final String numeral;
  final String title;
  final String description;
  final String assetPath;
  final AppDecorAsset fallbackAsset;
  final AppIcons icon;
}
