import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/src/blurhash.dart';

enum MediaVariantSize { thumb, card, hero, full }

/// Picks optimal WebP variant (`thumb 320 / card 640 / hero 1280 / full 2400`)
/// from logical width & devicePixelRatio.
MediaVariantSize pickMediaVariant({
  required double logicalWidth,
  required double devicePixelRatio,
}) {
  final physical = logicalWidth * devicePixelRatio;
  if (physical <= 360) return MediaVariantSize.thumb;
  if (physical <= 720) return MediaVariantSize.card;
  if (physical <= 1440) return MediaVariantSize.hero;
  return MediaVariantSize.full;
}

String selectMediaVariantUrl(
  VenueMediaDto media, {
  required double logicalWidth,
  required double devicePixelRatio,
}) {
  final size = pickMediaVariant(
    logicalWidth: logicalWidth,
    devicePixelRatio: devicePixelRatio,
  );
  return switch (size) {
    MediaVariantSize.thumb => media.thumbUrl,
    MediaVariantSize.card => media.cardUrl,
    MediaVariantSize.hero => media.heroUrl,
    MediaVariantSize.full => media.fullUrl,
  };
}

/// Progressive network/asset image with BlurHash placeholder and 200 ms fade-in.
class SjbNetworkImage extends StatelessWidget {
  const SjbNetworkImage({
    required this.url,
    this.blurhash,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.semanticLabel,
    super.key,
  });

  factory SjbNetworkImage.fromMedia(
    VenueMediaDto media, {
    required double logicalWidth,
    required double devicePixelRatio,
    BoxFit fit = BoxFit.cover,
    BorderRadius? borderRadius,
    Key? key,
  }) {
    return SjbNetworkImage(
      key: key,
      url: selectMediaVariantUrl(
        media,
        logicalWidth: logicalWidth,
        devicePixelRatio: devicePixelRatio,
      ),
      blurhash: media.blurhash,
      fit: fit,
      borderRadius: borderRadius,
      semanticLabel: media.caption,
    );
  }

  final String url;
  final String? blurhash;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final placeholder = BlurHashPlaceholder(
      hash: blurhash,
      fit: fit,
      fallbackColor: c.ivory100,
    );

    final trimmedUrl = url.trim();
    Widget img;
    if (trimmedUrl.isEmpty) {
      img = _FallbackTile(color: c.ivory100);
    } else if (trimmedUrl.startsWith('asset://')) {
      final raw = trimmedUrl.substring('asset://'.length);
      if (raw.isEmpty) {
        img = _FallbackTile(color: c.ivory100);
      } else if (raw.startsWith('packages/design_system/')) {
        img = Image.asset(
          raw.substring('packages/design_system/'.length),
          package: 'design_system',
          fit: fit,
          semanticLabel: semanticLabel,
          frameBuilder: (ctx, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) return child;
            return placeholder;
          },
          errorBuilder: (_, __, ___) => _FallbackTile(color: c.ivory100),
        );
      } else {
        img = Image.asset(
          raw,
          fit: fit,
          semanticLabel: semanticLabel,
          errorBuilder: (_, __, ___) => _FallbackTile(color: c.ivory100),
        );
      }
    } else {
      img = Image.network(
        trimmedUrl,
        fit: fit,
        semanticLabel: semanticLabel,
        frameBuilder: (ctx, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: context.motion.skeletonCrossfade,
            child: frame == null ? placeholder : child,
          );
        },
        errorBuilder: (_, __, ___) => _FallbackTile(color: c.ivory100),
      );
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: img);
    }
    return img;
  }
}

class _FallbackTile extends StatelessWidget {
  const _FallbackTile({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color,
      child: Center(
        child: AppIcon(
          AppIcons.image,
          size: 28,
          color: context.colors.inkMuted,
        ),
      ),
    );
  }
}
