import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

/// Canonical relative paths for A08 curated decor assets copied into `apps/venue_booking_app/assets/`.
abstract final class A08Assets {
  static String eventCard(String eventKind) =>
      'assets/decor/events/$eventKind@card.webp';

  static String eventFull(String eventKind) =>
      'assets/decor/events/$eventKind.webp';

  static String objectCard(String name) =>
      'assets/decor/objects/$name@card.webp';

  static String objectFull(String name) =>
      'assets/decor/objects/$name.webp';

  static String bannerCard(String name) =>
      'assets/decor/banners/$name@card.webp';

  static String bannerFull(String name) =>
      'assets/decor/banners/$name.webp';

  static const String confirmationBackdropVideo =
      'assets/videos/confirmation_backdrop_portrait.mp4';
}

/// Renders an A08 app decor WebP asset with a graceful Quiet Atrium fallback
/// when running before `pubspec.yaml` declares app-local asset paths.
class A08DecorAssetImage extends StatelessWidget {
  const A08DecorAssetImage({
    required this.assetPath,
    required this.fallbackIcon,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.semanticLabel,
    this.darkSurface = false,
    super.key,
  });

  final String assetPath;
  final AppIcons fallbackIcon;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final String? semanticLabel;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final widget = Image.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
      errorBuilder: (_, __, ___) => Container(
        width: width,
        height: height,
        color: darkSurface ? c.navy900 : c.ivory100,
        child: Center(
          child: AppIcon(
            fallbackIcon,
            size: 26,
            color: darkSurface ? c.brass500 : c.navy900,
          ),
        ),
      ),
    );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: widget);
    }
    return widget;
  }
}
