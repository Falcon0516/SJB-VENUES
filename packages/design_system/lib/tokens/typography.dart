import 'package:design_system/tokens/colors.dart';
import 'package:flutter/material.dart';

/// Typography scale using bundled Fraunces (serif display/H1/H2) and Inter (UI/body),
/// with Noto Serif/Sans Kannada fallbacks and institutional brand styles.
/// Numbers use `FontFeature.tabularFigures()` via `.tabular`.
@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  const AppTypography({
    required this.display,
    required this.h1,
    required this.h2,
    required this.h3,
    required this.bodyLarge,
    required this.body,
    required this.caption,
    required this.overline,
    TextStyle? brandTitle,
    TextStyle? brandTrust,
    TextStyle? brandInvocation,
  })  : brandTitle = brandTitle ?? h2,
        brandTrust = brandTrust ?? body,
        brandInvocation = brandInvocation ?? body;

  factory AppTypography.forScale({
    required AppColors colors,
    required bool isDesktop,
  }) {
    final displayStyle = _fraunces(
      size: isDesktop ? 56 : 34,
      lineHeight: isDesktop ? 64 : 40,
      color: colors.ink,
    );
    final h1Style = _fraunces(
      size: isDesktop ? 40 : 28,
      lineHeight: isDesktop ? 48 : 34,
      color: colors.royal,
    );
    final h2Style = _fraunces(
      size: isDesktop ? 28 : 22,
      lineHeight: isDesktop ? 36 : 28,
      color: colors.ink,
    );
    final h3Style = _inter(
      size: isDesktop ? 20 : 18,
      lineHeight: isDesktop ? 28 : 24,
      weight: FontWeight.w600,
      color: colors.ink,
    );
    final bodyLargeStyle = _inter(
      size: isDesktop ? 17 : 16,
      lineHeight: isDesktop ? 26 : 24,
      weight: FontWeight.w400,
      color: colors.ink,
    );
    final bodyStyle = _inter(
      size: isDesktop ? 15 : 14,
      lineHeight: isDesktop ? 22 : 21,
      weight: FontWeight.w400,
      color: colors.ink,
    );
    final captionStyle = _inter(
      size: 12,
      lineHeight: 16,
      weight: FontWeight.w500,
      color: colors.inkMuted,
    );
    final overlineStyle = _inter(
      size: 11,
      lineHeight: 16,
      weight: FontWeight.w600,
      color: colors.inkMuted,
      letterSpacing: 11 * 0.08,
    );

    final brandTitleSize = isDesktop ? 20.0 : 15.0;
    final brandTitleStyle = TextStyle(
      fontFamily: serifFontFamily,
      package: fontPackage,
      fontFamilyFallback: const [
        packagedKannadaSerifFontFamily,
        packagedKannadaSansFontFamily,
      ],
      fontSize: brandTitleSize,
      height: (isDesktop ? 28.0 : 22.0) / brandTitleSize,
      fontWeight: FontWeight.w700,
      fontVariations: frauncesVariations(144, weight: 700),
      color: colors.royal,
      letterSpacing: brandTitleSize * 0.04,
    );

    final brandTrustSize = isDesktop ? 14.0 : 12.0;
    final brandTrustStyle = TextStyle(
      fontFamily: serifFontFamily,
      package: fontPackage,
      fontFamilyFallback: const [
        packagedKannadaSerifFontFamily,
        packagedKannadaSansFontFamily,
      ],
      fontSize: brandTrustSize,
      height: (isDesktop ? 20.0 : 16.0) / brandTrustSize,
      fontWeight: FontWeight.w600,
      fontVariations: frauncesVariations(brandTrustSize, weight: 600),
      color: colors.ink,
    );

    const brandInvocationSize = 14.0;
    final brandInvocationStyle = TextStyle(
      fontFamily: serifFontFamily,
      package: fontPackage,
      fontFamilyFallback: const [
        packagedKannadaSerifFontFamily,
        packagedKannadaSansFontFamily,
      ],
      fontSize: brandInvocationSize,
      height: 20.0 / brandInvocationSize,
      fontWeight: FontWeight.w600,
      fontStyle: FontStyle.italic,
      fontVariations: frauncesVariations(brandInvocationSize, weight: 600),
      color: colors.sacredRed,
    );

    return AppTypography(
      display: displayStyle,
      h1: h1Style,
      h2: h2Style,
      h3: h3Style,
      bodyLarge: bodyLargeStyle,
      body: bodyStyle,
      caption: captionStyle,
      overline: overlineStyle,
      brandTitle: brandTitleStyle,
      brandTrust: brandTrustStyle,
      brandInvocation: brandInvocationStyle,
    );
  }

  static const String serifFontFamily = 'Fraunces';
  static const String sansFontFamily = 'Inter';
  static const String kannadaSansFontFamily = 'NotoSansKannada';
  static const String kannadaSerifFontFamily = 'NotoSerifKannada';
  static const String fontPackage = 'design_system';
  static const String packagedSansFontFamily = 'packages/design_system/Inter';
  static const String packagedSerifFontFamily =
      'packages/design_system/Fraunces';
  static const String packagedKannadaSansFontFamily =
      'packages/design_system/NotoSansKannada';
  static const String packagedKannadaSerifFontFamily =
      'packages/design_system/NotoSerifKannada';

  static List<FontVariation> frauncesVariations(
    double size, {
    double weight = 500,
  }) {
    return [
      FontVariation.weight(weight),
      FontVariation('opsz', size.clamp(9, 144).toDouble()),
      const FontVariation('SOFT', 45),
      const FontVariation('WONK', 0),
    ];
  }

  static TextStyle _fraunces({
    required double size,
    required double lineHeight,
    required Color color,
  }) {
    return TextStyle(
      fontFamily: serifFontFamily,
      package: fontPackage,
      fontFamilyFallback: const [
        packagedKannadaSerifFontFamily,
        packagedKannadaSansFontFamily,
      ],
      fontSize: size,
      height: lineHeight / size,
      fontWeight: FontWeight.w500,
      fontVariations: frauncesVariations(size),
      color: color,
      letterSpacing: size >= 28 ? -size * 0.025 : -size * 0.02,
    );
  }

  static TextStyle _inter({
    required double size,
    required double lineHeight,
    required FontWeight weight,
    required Color color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: sansFontFamily,
      package: fontPackage,
      fontFamilyFallback: const [
        packagedKannadaSansFontFamily,
        packagedKannadaSerifFontFamily,
      ],
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
    );
  }

  final TextStyle display;
  final TextStyle h1;
  final TextStyle h2;
  final TextStyle h3;
  final TextStyle bodyLarge;
  final TextStyle body;
  final TextStyle caption;
  final TextStyle overline;
  final TextStyle brandTitle;
  final TextStyle brandTrust;
  final TextStyle brandInvocation;

  TextTheme toMaterialTextTheme() {
    return TextTheme(
      displayLarge: display,
      displayMedium: h1,
      headlineLarge: h1,
      headlineMedium: h2,
      headlineSmall: h3,
      titleLarge: h3,
      titleMedium: bodyLarge.copyWith(fontWeight: FontWeight.w600),
      titleSmall: body.copyWith(fontWeight: FontWeight.w600),
      bodyLarge: bodyLarge,
      bodyMedium: body,
      bodySmall: caption,
      labelLarge: body.copyWith(fontWeight: FontWeight.w600),
      labelMedium: caption,
      labelSmall: overline,
    );
  }

  @override
  AppTypography copyWith({
    TextStyle? display,
    TextStyle? h1,
    TextStyle? h2,
    TextStyle? h3,
    TextStyle? bodyLarge,
    TextStyle? body,
    TextStyle? caption,
    TextStyle? overline,
    TextStyle? brandTitle,
    TextStyle? brandTrust,
    TextStyle? brandInvocation,
  }) {
    return AppTypography(
      display: display ?? this.display,
      h1: h1 ?? this.h1,
      h2: h2 ?? this.h2,
      h3: h3 ?? this.h3,
      bodyLarge: bodyLarge ?? this.bodyLarge,
      body: body ?? this.body,
      caption: caption ?? this.caption,
      overline: overline ?? this.overline,
      brandTitle: brandTitle ?? this.brandTitle,
      brandTrust: brandTrust ?? this.brandTrust,
      brandInvocation: brandInvocation ?? this.brandInvocation,
    );
  }

  @override
  AppTypography lerp(ThemeExtension<AppTypography>? other, double t) {
    if (other is! AppTypography) return this;
    return AppTypography(
      display: TextStyle.lerp(display, other.display, t)!,
      h1: TextStyle.lerp(h1, other.h1, t)!,
      h2: TextStyle.lerp(h2, other.h2, t)!,
      h3: TextStyle.lerp(h3, other.h3, t)!,
      bodyLarge: TextStyle.lerp(bodyLarge, other.bodyLarge, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
      overline: TextStyle.lerp(overline, other.overline, t)!,
      brandTitle: TextStyle.lerp(brandTitle, other.brandTitle, t),
      brandTrust: TextStyle.lerp(brandTrust, other.brandTrust, t),
      brandInvocation: TextStyle.lerp(
        brandInvocation,
        other.brandInvocation,
        t,
      ),
    );
  }
}

extension AppTextStyleX on TextStyle {
  TextStyle get tabular => copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  TextStyle withColor(Color color) => copyWith(color: color);

  TextStyle get bold => copyWith(fontWeight: FontWeight.w700);

  TextStyle get semibold => copyWith(fontWeight: FontWeight.w600);

  TextStyle get medium => copyWith(fontWeight: FontWeight.w500);

  TextStyle get italic => copyWith(fontStyle: FontStyle.italic);

  /// Kannada rendering helper (§12.5): zeroes letterSpacing so conjuncts shape
  /// cleanly and expands line-height by 1.15x.
  TextStyle get kannada => copyWith(
        letterSpacing: 0,
        height: (height ?? 1.4) * 1.15,
        fontFamilyFallback: const [
          AppTypography.packagedKannadaSansFontFamily,
          AppTypography.packagedKannadaSerifFontFamily,
        ],
      );
}
