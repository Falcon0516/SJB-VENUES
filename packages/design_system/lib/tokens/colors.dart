import 'package:flutter/material.dart';

/// Canonical colour tokens for Saffron Atrium (with Midnight Navy alignment).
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
    required this.brassInk,
    required this.brass100,
    required this.ivory50,
    required this.ivory100,
    required this.surface,
    required this.surfaceRaised,
    required this.line,
    required this.lineStrong,
    required this.lineOnDark,
    required this.success,
    required this.successInk,
    required this.successSoft,
    required this.warning,
    required this.warningInk,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.onNavy,
    required this.onNavyMuted,
    required this.scrimTop,
    required this.scrimBottom,
    this.saffron300 = const Color(0xFFFFB36B),
    this.saffron500 = const Color(0xFFE06324),
    this.saffron600 = const Color(0xFFC84E14),
    this.saffron700 = const Color(0xFFA43D0C),
    this.royal = const Color(0xFF1B3A5C),
    this.sacredRed = const Color(0xFF8E2414),
  });

  static const String brandTheme =
      String.fromEnvironment('BRAND_THEME', defaultValue: 'saffron');

  static const double hoverOpacity = 0.04;
  static const double pressedOpacity = 0.08;
  static const double disabledOpacity = 0.54;

  static const Color heritageSurfaceLight = Color(0xFFFFF8EE);
  static const Color heritageSurfaceDark = Color(0xFF0F2238);

  static const LinearGradient gradKesari = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFB36B), Color(0xFFE86A24), Color(0xFFC84E14)],
    stops: [0, 0.55, 1],
  );

  static const LinearGradient gradKesariCTA = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFC84E14), Color(0xFFB3420D)],
  );

  static const LinearGradient gradDawn = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFEBD2), Color(0xFFFFF5E8), Color(0xFFFFFBF6)],
    stops: [0, 0.42, 1],
  );

  static const LinearGradient gradDawnDark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF15253C), Color(0xFF0F1A2B), Color(0xFF0A1320)],
    stops: [0, 0.4, 1],
  );

  static const RadialGradient gradIndigoNight = RadialGradient(
    center: Alignment(-0.6, -1),
    radius: 1.2,
    colors: [Color(0xFF1B3A5C), Color(0xFF0F2238), Color(0xFF0A1827)],
    stops: [0, 0.55, 1],
  );

  static const RadialGradient gradNavyNight = gradIndigoNight;

  static const RadialGradient gradSunrise = RadialGradient(
    center: Alignment.bottomCenter,
    radius: 0.9,
    colors: [Color(0x8CFF9A3D), Color(0x40E8590C), Color(0x00E8590C)],
    stops: [0, 0.5, 1],
  );

  static const LinearGradient gradGoldHairline = LinearGradient(
    colors: [
      Color(0x00FFB067),
      Color(0xFFFFB067),
      Color(0xFFFF9A3D),
      Color(0xFFFFB067),
      Color(0x00FFB067),
    ],
    stops: [0, 0.2, 0.5, 0.8, 1],
  );

  static const SweepGradient gradHeritageRing = SweepGradient(
    colors: [
      Color(0xFFFF9A3D),
      Color(0xFFE8590C),
      Color(0xFFA63A06),
      Color(0xFFFFB067),
      Color(0xFFFF9A3D),
    ],
  );

  static const LinearGradient gradScrimWarm = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x000F2238), Color(0xB80F2238)],
  );

  static const LinearGradient gradScrimWarmDark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x0009111E), Color(0xC209111E)],
  );

  static const AppColors _saffronLight = AppColors(
    brightness: Brightness.light,
    ink: Color(0xFF1E242B),
    inkMuted: Color(0xFF5C524A),
    navy900: Color(0xFF1B2430),
    navy700: Color(0xFF2E3C4E),
    navy950: Color(0xFF101720),
    brass500: Color(0xFFE88730),
    brassInk: Color(0xFFA43D0C),
    brass100: Color(0xFFFFF0DD),
    ivory50: Color(0xFFFFFBF6),
    ivory100: Color(0xFFFFF2E2),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFFFFF),
    line: Color(0xFFF0DCC6),
    lineStrong: Color(0xFFDFBE98),
    lineOnDark: Color(0xFF334155),
    success: Color(0xFF267B53),
    successInk: Color(0xFF1A5E3F),
    successSoft: Color(0xFFE9F5EF),
    warning: Color(0xFFC98A08),
    warningInk: Color(0xFF7A4B04),
    warningSoft: Color(0xFFFFF5D6),
    danger: Color(0xFFC62828),
    dangerSoft: Color(0xFFFDECEC),
    info: Color(0xFF2B5B87),
    infoSoft: Color(0xFFECF2F8),
    onNavy: Color(0xFFFFF8F0),
    onNavyMuted: Color(0xFFD5DCE4),
    scrimTop: Color(0x001B2430),
    scrimBottom: Color(0xB81B2430),
  );

  static const AppColors _saffronDark = AppColors(
    brightness: Brightness.dark,
    ink: Color(0xFFFFF3E6),
    inkMuted: Color(0xFFC9B8AA),
    navy900: Color(0xFF09111E),
    navy700: Color(0xFF26486E),
    navy950: Color(0xFF060E18),
    brass500: Color(0xFFFF9A3D),
    brassInk: Color(0xFFFFB067),
    brass100: Color(0xFF2B2014),
    saffron500: Color(0xFFF26A1B),
    saffron600: Color(0xFFE8590C),
    saffron700: Color(0xFFC84A0A),
    royal: Color(0xFF6D9BC9),
    sacredRed: Color(0xFFFF8A8F),
    ivory50: Color(0xFF0A1320),
    ivory100: Color(0xFF0F1A2B),
    surface: Color(0xFF132136),
    surfaceRaised: Color(0xFF1B2D47),
    line: Color(0xFF273A54),
    lineStrong: Color(0xFF395275),
    lineOnDark: Color(0xFF2A4260),
    success: Color(0xFF4FA57F),
    successInk: Color(0xFF7FD1AC),
    successSoft: Color(0xFF14281F),
    warning: Color(0xFFE3B93A),
    warningInk: Color(0xFFF5D77A),
    warningSoft: Color(0xFF2C2410),
    danger: Color(0xFFE57373),
    dangerSoft: Color(0xFF2D1A1D),
    info: Color(0xFF6D9BC9),
    infoSoft: Color(0xFF172534),
    onNavy: Color(0xFFFFF3E6),
    onNavyMuted: Color(0xFFD5DCE4),
    scrimTop: Color(0x0009111E),
    scrimBottom: Color(0xC209111E),
  );

  static const AppColors _quietLight = AppColors(
    brightness: Brightness.light,
    ink: Color(0xFF111824),
    inkMuted: Color(0xFF434D5B),
    navy900: Color(0xFF0F2238),
    navy700: Color(0xFF1B3A5C),
    navy950: Color(0xFF0A1827),
    brass500: Color(0xFFB08D57),
    brassInk: Color(0xFF7A5C29),
    brass100: Color(0xFFF1E9DA),
    saffron300: Color(0xFFD4B377),
    saffron500: Color(0xFFB08D57),
    saffron600: Color(0xFF916E39),
    saffron700: Color(0xFF7A5C29),
    ivory50: Color(0xFFF6F2EA),
    ivory100: Color(0xFFECE6D8),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFFFFF),
    line: Color(0xFFCFC6B4),
    lineStrong: Color(0xFFB7AC98),
    lineOnDark: Color(0xFF2A4260),
    success: Color(0xFF2F7D5B),
    successInk: Color(0xFF1E6346),
    successSoft: Color(0xFFE7F2EC),
    warning: Color(0xFFB7791F),
    warningInk: Color(0xFF85530E),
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

  static const AppColors _quietDark = AppColors(
    brightness: Brightness.dark,
    ink: Color(0xFFF5F2EB),
    inkMuted: Color(0xFFB0BCCB),
    navy900: Color(0xFF09111E),
    navy700: Color(0xFF26486E),
    navy950: Color(0xFF060E18),
    brass500: Color(0xFFD4B377),
    brassInk: Color(0xFFE4C78F),
    brass100: Color(0xFF2B2417),
    saffron300: Color(0xFFE4C78F),
    saffron500: Color(0xFFD4B377),
    saffron600: Color(0xFFB08D57),
    saffron700: Color(0xFF916E39),
    royal: Color(0xFF6D9BC9),
    sacredRed: Color(0xFFFF8A8F),
    ivory50: Color(0xFF0A1320),
    ivory100: Color(0xFF0F1A2B),
    surface: Color(0xFF132136),
    surfaceRaised: Color(0xFF1B2D47),
    line: Color(0xFF273A54),
    lineStrong: Color(0xFF395275),
    lineOnDark: Color(0xFF2A4260),
    success: Color(0xFF4FA57F),
    successInk: Color(0xFF7FD1AC),
    successSoft: Color(0xFF162A22),
    warning: Color(0xFFD9A248),
    warningInk: Color(0xFFF0C276),
    warningSoft: Color(0xFF2B2214),
    danger: Color(0xFFE06A6A),
    dangerSoft: Color(0xFF2D191B),
    info: Color(0xFF6D9BC9),
    infoSoft: Color(0xFF172534),
    onNavy: Color(0xFFF5F2EB),
    onNavyMuted: Color(0xFFB0BCCB),
    scrimTop: Color(0x0009111E),
    scrimBottom: Color(0xC209111E),
  );

  static const AppColors light =
      brandTheme == 'quiet' ? _quietLight : _saffronLight;

  static const AppColors dark =
      brandTheme == 'quiet' ? _quietDark : _saffronDark;

  final Brightness brightness;
  final Color ink;
  final Color inkMuted;
  final Color navy900;
  final Color navy700;
  final Color navy950;
  final Color brass500;
  final Color brassInk;
  final Color brass100;
  final Color saffron300;
  final Color saffron500;
  final Color saffron600;
  final Color saffron700;
  final Color royal;
  final Color sacredRed;
  final Color ivory50;
  final Color ivory100;
  final Color surface;
  final Color surfaceRaised;
  final Color line;
  final Color lineStrong;
  final Color lineOnDark;
  final Color success;
  final Color successInk;
  final Color successSoft;
  final Color warning;
  final Color warningInk;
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

  // Saffron & semantic aliases
  Color get saffron400 => brass500;
  Color get saffronInk => brassInk;
  Color get saffron100 => brass100;
  Color get canvas => ivory50;
  Color get canvasRecessed => ivory100;
  Color get anchor => navy900;
  Color get anchorHover => navy700;
  Color get anchorDeep => navy950;
  Color get onAnchor => onNavy;
  Color get onAnchorMuted => onNavyMuted;
  Color get selectionBorder => isDark ? saffron400 : saffron600;

  Color get hoverOverlay => ink.withValues(alpha: hoverOpacity);
  Color get pressedOverlay => ink.withValues(alpha: pressedOpacity);
  Color get primaryButtonFill => isDark ? saffron400 : saffron600;
  Color get primaryButtonText => isDark ? anchorDeep : const Color(0xFFFFFFFF);
  Color get focusRing => isDark ? saffron400 : royal;
  Color get dangerInk =>
      isDark ? const Color(0xFFF5A3A3) : const Color(0xFF962525);

  @override
  AppColors copyWith({
    Brightness? brightness,
    Color? ink,
    Color? inkMuted,
    Color? navy900,
    Color? navy700,
    Color? navy950,
    Color? brass500,
    Color? brassInk,
    Color? brass100,
    Color? saffron300,
    Color? saffron500,
    Color? saffron600,
    Color? saffron700,
    Color? royal,
    Color? sacredRed,
    Color? ivory50,
    Color? ivory100,
    Color? surface,
    Color? surfaceRaised,
    Color? line,
    Color? lineStrong,
    Color? lineOnDark,
    Color? success,
    Color? successInk,
    Color? successSoft,
    Color? warning,
    Color? warningInk,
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
      brassInk: brassInk ?? this.brassInk,
      brass100: brass100 ?? this.brass100,
      saffron300: saffron300 ?? this.saffron300,
      saffron500: saffron500 ?? this.saffron500,
      saffron600: saffron600 ?? this.saffron600,
      saffron700: saffron700 ?? this.saffron700,
      royal: royal ?? this.royal,
      sacredRed: sacredRed ?? this.sacredRed,
      ivory50: ivory50 ?? this.ivory50,
      ivory100: ivory100 ?? this.ivory100,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      line: line ?? this.line,
      lineStrong: lineStrong ?? this.lineStrong,
      lineOnDark: lineOnDark ?? this.lineOnDark,
      success: success ?? this.success,
      successInk: successInk ?? this.successInk,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningInk: warningInk ?? this.warningInk,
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
      brassInk: Color.lerp(brassInk, other.brassInk, t)!,
      brass100: Color.lerp(brass100, other.brass100, t)!,
      saffron300: Color.lerp(saffron300, other.saffron300, t)!,
      saffron500: Color.lerp(saffron500, other.saffron500, t)!,
      saffron600: Color.lerp(saffron600, other.saffron600, t)!,
      saffron700: Color.lerp(saffron700, other.saffron700, t)!,
      royal: Color.lerp(royal, other.royal, t)!,
      sacredRed: Color.lerp(sacredRed, other.sacredRed, t)!,
      ivory50: Color.lerp(ivory50, other.ivory50, t)!,
      ivory100: Color.lerp(ivory100, other.ivory100, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineStrong: Color.lerp(lineStrong, other.lineStrong, t)!,
      lineOnDark: Color.lerp(lineOnDark, other.lineOnDark, t)!,
      success: Color.lerp(success, other.success, t)!,
      successInk: Color.lerp(successInk, other.successInk, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningInk: Color.lerp(warningInk, other.warningInk, t)!,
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
