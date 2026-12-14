import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/assets.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Photo-bleed card: photograph fills edge to edge inside radius 22, Fraunces title on bottom scrim.
class PhotoBleedCard extends StatelessWidget {
  const PhotoBleedCard({
    required this.image,
    required this.title,
    this.subtitle,
    this.aspectRatio = 3 / 2,
    this.onTap,
    this.topTrailing,
    this.bottomAccessory,
    this.availableOnSelectedDate = false,
    super.key,
  });

  final Widget image;
  final String title;
  final String? subtitle;
  final double aspectRatio;
  final VoidCallback? onTap;
  final Widget? topTrailing;
  final Widget? bottomAccessory;
  final bool availableOnSelectedDate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r.lgBorder,
        boxShadow: context.elevation.e1,
      ),
      child: Material(
        color: c.navy900,
        borderRadius: r.lgBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                image,
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [c.scrimTop, c.scrimBottom],
                      stops: const [0.35, 1.0],
                    ),
                  ),
                ),
                if (topTrailing != null)
                  Positioned(
                    top: s.md,
                    right: s.md,
                    child: topTrailing!,
                  ),
                Positioned(
                  left: s.lg,
                  right: s.lg,
                  bottom: s.lg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: t.h2.withColor(c.onNavy),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null) ...[
                        SizedBox(height: s.xxs),
                        Text(
                          subtitle!,
                          style: t.body.withColor(c.onNavyMuted),
                        ),
                      ],
                      if (bottomAccessory != null) ...[
                        SizedBox(height: s.sm),
                        bottomAccessory!,
                      ],
                      if (availableOnSelectedDate) ...[
                        SizedBox(height: s.sm),
                        Container(
                          width: 48,
                          height: 2,
                          color: c.brass500,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dark architectural card (`gradIndigoNight` Midnight Navy radial + subtle `navyPlasterTile`
/// texture <= 8% + optional `sunriseWash` top-right glow).
class PlasterCard extends StatelessWidget {
  const PlasterCard({
    required this.child,
    this.padding,
    this.showWindowLight = false,
    this.sunriseWash = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool showWindowLight;
  final bool sunriseWash;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.navy900,
        gradient: AppColors.gradIndigoNight,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.lineOnDark),
        boxShadow: context.elevation.e1,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.08,
                child: Image(
                  image: AppDecorAssets.navyPlasterTile.cardImage(),
                  fit: BoxFit.cover,
                  repeat: ImageRepeat.repeat,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          if (sunriseWash)
            const Positioned(
              top: -48,
              right: -48,
              width: 260,
              height: 220,
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: AppColors.gradSunrise),
                  ),
                ),
              ),
            ),
          if (showWindowLight)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.14,
                  child: Image(
                    image: AppDecorAssets.windowArchLight.cardImage(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          AppSurfaceScope(
            onDark: true,
            child: IconTheme.merge(
              data: IconThemeData(color: c.onNavy),
              child: DefaultTextStyle.merge(
                style: context.text.body.withColor(c.onNavy),
                child: Padding(
                  padding: padding ?? EdgeInsets.all(s.lg),
                  child: child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean architectural paper card (`c.surface` crisp white/midnight with 1 px hairline border,
/// optional `heroTopEdge` 3 px `gradKesari` illuminated top bar, and optional `subtleJali` ~4% light-mode tile).
class LinenCard extends StatelessWidget {
  const LinenCard({
    required this.child,
    this.padding,
    this.borderRadius,
    this.showSubtleGrain = false,
    this.heroTopEdge = false,
    this.subtleJali = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final bool showSubtleGrain;
  final bool heroTopEdge;
  final bool subtleJali;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final radius = borderRadius ?? r.mdBorder;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: radius,
        border: Border.all(color: c.line),
        boxShadow: context.elevation.e1,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (showSubtleGrain && !c.isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.14,
                  child: Image(
                    image: AppDecorAssets.warmLimestoneMatte.cardImage(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          if (subtleJali && !c.isDark)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.04,
                  child: Image(
                    image: AppDecorAssets.jaliLightTile.cardImage(),
                    fit: BoxFit.cover,
                    repeat: ImageRepeat.repeat,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          if (heroTopEdge)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 3,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.gradKesari),
                ),
              ),
            ),
          AppSurfaceScope(
            onDark: c.isDark,
            child: DefaultTextStyle.merge(
              style: context.text.body.withColor(c.ink),
              child: Padding(
                padding: padding ?? EdgeInsets.all(s.lg),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Open section (no card box): 1 px hairline rule above, Fraunces title, content directly on canvas.
class OpenSection extends StatelessWidget {
  const OpenSection({
    required this.title,
    required this.child,
    this.trailing,
    this.subtitle,
    this.showTopRule = true,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final String? subtitle;
  final bool showTopRule;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTopRule) ...[
          Divider(color: c.line, height: 1, thickness: 1),
          SizedBox(height: s.lg),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(title, style: t.h2),
            ),
            if (trailing != null) trailing!,
          ],
        ),
        if (subtitle != null) ...[
          SizedBox(height: s.xxs),
          Text(subtitle!, style: t.body.withColor(c.inkMuted)),
        ],
        SizedBox(height: s.md),
        child,
      ],
    );
  }
}

/// Subtle daylight overlay blended gently over a surface (use at most once per screen).
class WindowLightOverlay extends StatelessWidget {
  const WindowLightOverlay({
    required this.child,
    this.gridLight = false,
    this.opacity = 0.16,
    super.key,
  });

  final Widget child;
  final bool gridLight;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final asset = gridLight
        ? AppDecorAssets.windowGridLight
        : AppDecorAssets.windowArchLight;
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: opacity.clamp(0.14, 0.22),
              child: Image(
                image: asset.fullImage(),
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Custom clipper revealing hero photography inside an architectural arch-topped doorway mask.
///
/// Set [openness] from `0.0` (classic semi-circular arch doorway) to `1.0` (full-bleed rectangle)
/// to animate the venue detail hero reveal on scroll.
class ArchClipper extends CustomClipper<Path> {
  const ArchClipper({
    this.openness = 0.0,
    this.bottomRadius = 14.0,
  });

  final double openness;
  final double bottomRadius;

  @override
  Path getClip(Size size) {
    final t = openness.clamp(0.0, 1.0);
    final topRadius = ((size.width / 2) * (1 - t)).clamp(0.0, size.width / 2);
    final bRadius = (bottomRadius * (1 - t)).clamp(0.0, 22.0);
    return Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Offset.zero & size,
          topLeft: Radius.circular(topRadius),
          topRight: Radius.circular(topRadius),
          bottomLeft: Radius.circular(bRadius),
          bottomRight: Radius.circular(bRadius),
        ),
      );
  }

  @override
  bool shouldReclip(ArchClipper oldClipper) =>
      oldClipper.openness != openness ||
      oldClipper.bottomRadius != bottomRadius;
}

/// Signature arch-topped frame for venue hero photography, onboarding plates, and empty states.
class ArchFrame extends StatelessWidget {
  const ArchFrame({
    required this.child,
    this.openness = 0.0,
    this.aspectRatio,
    this.showBrassBorder = false,
    super.key,
  });

  final Widget child;
  final double openness;
  final double? aspectRatio;
  final bool showBrassBorder;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = openness.clamp(0.0, 1.0);

    final clipped = ClipPath(
      clipper: ArchClipper(
        openness: t,
        bottomRadius: context.radii.md,
      ),
      child: child,
    );

    final Widget frame = showBrassBorder
        ? LayoutBuilder(
            builder: (context, constraints) {
              final w =
                  constraints.maxWidth.isFinite ? constraints.maxWidth : 240.0;
              final topRadius = (w / 2) * (1 - t);
              final bottomRadius = context.radii.md * (1 - t);
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(topRadius),
                    topRight: Radius.circular(topRadius),
                    bottomLeft: Radius.circular(bottomRadius),
                    bottomRight: Radius.circular(bottomRadius),
                  ),
                  border: Border.all(
                    color: c.brass500.withValues(alpha: 0.72 * (1 - t * 0.5)),
                    width: 1.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: clipped,
              );
            },
          )
        : clipped;

    if (aspectRatio != null) {
      return AspectRatio(aspectRatio: aspectRatio!, child: frame);
    }
    return frame;
  }
}
