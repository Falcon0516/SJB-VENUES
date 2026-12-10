import 'package:flutter/material.dart';

/// Canonical colour tokens for The Quiet Atrium (blueprint §14.2 & DESIGN_CONCEPT.md §6).
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.brightness,
    required this.ink,
    required this.inkMuted,
    required this.navy900,
    required this.navy700,
    required this.navy950,
    required this.brass500,
    required this.brass100,
    required this.ivory50,
    required this.ivory100,
    required this.surface,
    required this.surfaceRaised,
    required this.line,
    required this.lineOnDark,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.onNavy,
    required this.onNavyMuted,
    required this.scrimTop,
    required this.scrimBottom,
  });

  static const double hoverOpacity = 0.04;
  static const double pressedOpacity = 0.08;
  static const double disabledOpacity = 0.38;

  static const AppColors light = AppColors(
    brightness: Brightness.light,
    ink: Color(0xFF14202E),
    inkMuted: Color(0xFF5B6573),
    navy900: Color(0xFF0F2238),
    navy700: Color(0xFF1B3A5C),
    navy950: Color(0xFF0A1827),
    brass500: Color(0xFFB08D57),
    brass100: Color(0xFFF1E9DA),
    ivory50: Color(0xFFFAF8F4),
    ivory100: Color(0xFFF3EFE6),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFFFFF),
    line: Color(0xFFD9D2C3),
    lineOnDark: Color(0xFF2A4260),
    success: Color(0xFF2F7D5B),
    successSoft: Color(0xFFE7F2EC),
    warning: Color(0xFFB7791F),
    warningSoft: Color(0xFFF7EEDF),
    danger: Color(0xFFB83A3A),
    dangerSoft: Color(0xFFF8E7E7),
    info: Color(0xFF2F5D8A),
    infoSoft: Color(0xFFE8EFF6),
    onNavy: Color(0xFFFAF8F4),
    onNavyMuted: Color(0xFFC8D1DC),
    scrimTop: Color(0x000F2238),
    scrimBottom: Color(0xB80F2238),
  );

  static const AppColors dark = AppColors(
    brightness: Brightness.dark,
    ink: Color(0xFFF2EEE6),
    inkMuted: Color(0xFFA9B1BC),
    navy900: Color(0xFF0B1726),
    navy700: Color(0xFF26486E),
    navy950: Color(0xFF060E18),
    brass500: Color(0xFFC6A56F),
    brass100: Color(0xFF2B2417),
    ivory50: Color(0xFF0D1117),
    ivory100: Color(0xFF151B24),
    surface: Color(0xFF151B24),
    surfaceRaised: Color(0xFF1B2330),
    line: Color(0xFF2A323E),
    lineOnDark: Color(0xFF2A4260),
    success: Color(0xFF4FA57F),
    successSoft: Color(0xFF162A22),
    warning: Color(0xFFD9A248),
    warningSoft: Color(0xFF2B2214),
    danger: Color(0xFFE06A6A),
    dangerSoft: Color(0xFF2D191B),
    info: Color(0xFF6D9BC9),
    infoSoft: Color(0xFF172534),
    onNavy: Color(0xFFF2EEE6),
    onNavyMuted: Color(0xFFA9B1BC),
    scrimTop: Color(0x000B1726),
    scrimBottom: Color(0xC20B1726),
  );

  final Brightness brightness;
  final Color ink;
  final Color inkMuted;
  final Color navy900;
  final Color navy700;
  final Color navy950;
  final Color brass500;
  final Color brass100;
  final Color ivory50;
  final Color ivory100;
  final Color surface;
  final Color surfaceRaised;
  final Color line;
  final Color lineOnDark;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;
  final Color onNavy;
  final Color onNavyMuted;
  final Color scrimTop;
  final Color scrimBottom;

  bool get isDark => brightness == Brightness.dark;

  Color get hoverOverlay => ink.withValues(alpha: hoverOpacity);
  Color get pressedOverlay => ink.withValues(alpha: pressedOpacity);
  Color get primaryButtonFill => isDark ? brass500 : navy900;
  Color get primaryButtonText => isDark ? navy950 : onNavy;
  Color get focusRing => isDark ? brass500 : navy900;

  @override
  AppColors copyWith({
    Brightness? brightness,
    Color? ink,
    Color? inkMuted,
    Color? navy900,
    Color? navy700,
    Color? navy950,
    Color? brass500,
    Color? brass100,
    Color? ivory50,
    Color? ivory100,
    Color? surface,
    Color? surfaceRaised,
    Color? line,
    Color? lineOnDark,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
    Color? info,
    Color? infoSoft,
    Color? onNavy,
    Color? onNavyMuted,
    Color? scrimTop,
    Color? scrimBottom,
  }) {
    return AppColors(
      brightness: brightness ?? this.brightness,
      ink: ink ?? this.ink,
      inkMuted: inkMuted ?? this.inkMuted,
      navy900: navy900 ?? this.navy900,
      navy700: navy700 ?? this.navy700,
      navy950: navy950 ?? this.navy950,
      brass500: brass500 ?? this.brass500,
      brass100: brass100 ?? this.brass100,
      ivory50: ivory50 ?? this.ivory50,
      ivory100: ivory100 ?? this.ivory100,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      line: line ?? this.line,
      lineOnDark: lineOnDark ?? this.lineOnDark,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      onNavy: onNavy ?? this.onNavy,
      onNavyMuted: onNavyMuted ?? this.onNavyMuted,
      scrimTop: scrimTop ?? this.scrimTop,
      scrimBottom: scrimBottom ?? this.scrimBottom,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      ink: Color.lerp(ink, other.ink, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      navy900: Color.lerp(navy900, other.navy900, t)!,
      navy700: Color.lerp(navy700, other.navy700, t)!,
      navy950: Color.lerp(navy950, other.navy950, t)!,
      brass500: Color.lerp(brass500, other.brass500, t)!,
      brass100: Color.lerp(brass100, other.brass100, t)!,
      ivory50: Color.lerp(ivory50, other.ivory50, t)!,
      ivory100: Color.lerp(ivory100, other.ivory100, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineOnDark: Color.lerp(lineOnDark, other.lineOnDark, t)!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      onNavy: Color.lerp(onNavy, other.onNavy, t)!,
      onNavyMuted: Color.lerp(onNavyMuted, other.onNavyMuted, t)!,
      scrimTop: Color.lerp(scrimTop, other.scrimTop, t)!,
      scrimBottom: Color.lerp(scrimBottom, other.scrimBottom, t)!,
    );
  }
}
