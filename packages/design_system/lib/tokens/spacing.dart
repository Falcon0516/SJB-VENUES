import 'package:flutter/material.dart';

/// Canonical 4 pt spacing scale: 4, 8, 12, 16, 24, 32, 48, 64, 96 only.
@immutable
class AppSpacing extends ThemeExtension<AppSpacing> {
  const AppSpacing();

  static const AppSpacing standard = AppSpacing();

  double get s4 => 4;
  double get s8 => 8;
  double get s12 => 12;
  double get s16 => 16;
  double get s24 => 24;
  double get s32 => 32;
  double get s48 => 48;
  double get s64 => 64;
  double get s96 => 96;

  // Semantic aliases
  double get xxs => s4;
  double get xs => s8;
  double get sm => s12;
  double get md => s16;
  double get lg => s24;
  double get xl => s32;
  double get xxl => s48;
  double get xxxl => s64;
  double get huge => s96;

  // Layout bounds & touch sizes from blueprint §12.5, §14.4, §14.7
  double get minTouchTarget => 48;
  double get buttonHeight => 48;
  double get inputHeight => 52;
  double get chipHeight => 36;
  double get categoryChipHeight => 40;
  double get floatingNavHeight => 64;
  double get staffTableRowHeight => 56;
  double get renterContentMaxWidth => 1200;
  double get staffContentMaxWidth => 1440;
  double get sidebarExpandedWidth => 240;
  double get sidebarCollapsedWidth => 72;

  static const double compactMaxWidth = 599;
  static const double mediumMinWidth = 600;
  static const double expandedMinWidth = 1024;
  static const double largeMinWidth = 1440;

  @override
  AppSpacing copyWith() => this;

  @override
  AppSpacing lerp(ThemeExtension<AppSpacing>? other, double t) => this;
}

/// Canonical z-index elevation layers from file 02 §3.
enum AppZLayer { base, sticky, nav, sheet, dialog, toast }
