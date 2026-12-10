import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/splash/data/splash_repository.dart';

/// Renders an app-level bundled asset when listed in `pubspec.yaml`, and falls
/// back gracefully to a bundled `design_system` architectural plate otherwise.
class AppBundledImage extends ConsumerWidget {
  const AppBundledImage({
    required this.assetPath,
    required this.fallbackAsset,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.useCardFallback = false,
    this.semanticLabel,
    super.key,
  });

  final String assetPath;
  final AppDecorAsset fallbackAsset;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final bool useCardFallback;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manifestAsync = ref.watch(bundledAssetManifestProvider);
    final hasAsset = manifestAsync.maybeWhen(
      data: (assets) => assets.contains(assetPath),
      orElse: () => false,
    );

    if (hasAsset) {
      return Image.asset(
        assetPath,
        fit: fit,
        alignment: alignment,
        semanticLabel: semanticLabel,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    }
    return _buildFallback();
  }

  Widget _buildFallback() {
    return Image(
      image: useCardFallback
          ? fallbackAsset.cardImage()
          : fallbackAsset.fullImage(),
      fit: fit,
      alignment: alignment,
      semanticLabel: semanticLabel,
    );
  }
}
