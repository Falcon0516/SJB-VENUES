import 'dart:math' as math;

import 'package:design_system/brand/heritage_models.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:flutter/material.dart';

/// Full-variant SJBIT Heritage Banner using the owner-supplied final artwork
/// (`assets/heritage/banner/`), placed on a flat full-bleed band matching the
/// artwork's exact edge colour (`#FFF8F0` light / `#0F2238` dark).
///
/// Never crops, tints, filters, blurs, mirrors, stretches, or overlays anything
/// onto the artwork rectangle (UIUX §4.8).
class HeritageBannerArtwork extends StatelessWidget {
  const HeritageBannerArtwork({
    this.forceDark,
    this.maxWidth = 1440,
    this.showBottomHairline = true,
    this.padding,
    super.key,
  });

  /// Forces the Midnight Navy dark band (`#0F2238`) regardless of theme brightness.
  final bool? forceDark;

  /// Upper display width cap (also clamped to the raster's native pixel width).
  final double maxWidth;

  /// Draws the 1 px bottom hairline on the band edge.
  final bool showBottomHairline;

  /// Optional outer padding inside the flat band (defaults to 16 mobile / 24 desktop vertical).
  final EdgeInsetsGeometry? padding;

  /// Pre-caches the active variant for the given width & brightness.
  static Future<void> precacheActiveVariant(
    BuildContext context, {
    bool? forceDark,
    double? containerWidth,
  }) {
    final dark = forceDark ?? Theme.of(context).brightness == Brightness.dark;
    final w = containerWidth ?? MediaQuery.sizeOf(context).width;
    final content = HeritageContent.of(context);
    final v = content.bannerVariant(
      desktop: w >= content.desktopMinContainerWidth,
      dark: dark,
    );
    return precacheImage(v.imageProvider, context, onError: (_, __) {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = forceDark ?? Theme.of(context).brightness == Brightness.dark;
    final content = HeritageContent.of(context);
    final bandColor =
        dark ? AppColors.heritageSurfaceDark : AppColors.heritageSurfaceLight;
    final hairlineColor = dark ? c.lineOnDark : c.line;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bandColor,
          border: showBottomHairline
              ? Border(bottom: BorderSide(color: hairlineColor))
              : null,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width =
                constraints.hasBoundedWidth ? constraints.maxWidth : maxWidth;
            final isDesktop = width >= content.desktopMinContainerWidth;
            final v = content.bannerVariant(desktop: isDesktop, dark: dark);
            final effectivePadding = padding ??
                EdgeInsets.symmetric(
                  horizontal: isDesktop ? 24 : 16,
                  vertical: isDesktop ? 20 : 12,
                );

            return Padding(
              padding: effectivePadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: math.min(maxWidth, v.width.toDouble()),
                  ),
                  child: Semantics(
                    image: true,
                    label: content.bannerSemanticLabel,
                    child: ExcludeSemantics(
                      child: AspectRatio(
                        aspectRatio: v.aspectRatio,
                        child: Image(
                          image: v.imageProvider,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
