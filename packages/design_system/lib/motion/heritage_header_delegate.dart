import 'dart:ui' show ImageFilter;

import 'package:design_system/brand/heritage_banner.dart';
import 'package:design_system/brand/heritage_models.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:flutter/widgets.dart';

/// Sticky collapsing Compact Heritage Header (M4): transitions cleanly from
/// transparent to Midnight Navy (`#0F2238`) with a `12 px` backdrop blur as
/// the page scrolls beneath it.
class HeritageHeaderDelegate extends SliverPersistentHeaderDelegate {
  HeritageHeaderDelegate({
    this.marks,
    this.title,
    this.trailing,
    this.maxHeaderExtent = 80,
    this.minHeaderExtent = 64,
    this.onBannerTap,
  });

  final List<HeritageMark>? marks;
  final Widget? title;
  final Widget? trailing;
  final double maxHeaderExtent;
  final double minHeaderExtent;
  final VoidCallback? onBannerTap;

  @override
  double get maxExtent => maxHeaderExtent;

  @override
  double get minExtent => minHeaderExtent;

  @override
  bool shouldRebuild(covariant HeritageHeaderDelegate oldDelegate) =>
      oldDelegate.marks != marks ||
      oldDelegate.title != title ||
      oldDelegate.trailing != trailing ||
      oldDelegate.maxHeaderExtent != maxHeaderExtent ||
      oldDelegate.minHeaderExtent != minHeaderExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final range = (maxExtent - minExtent).clamp(1.0, double.infinity);
    final rawT = (shrinkOffset / range).clamp(0.0, 1.0);
    final disableScale = context.motionPrefs.disableHeaderScale;
    final t = disableScale ? (overlapsContent || rawT > 0.1 ? 1.0 : 0.0) : rawT;
    final c = context.colors;

    final effectiveMarks =
        marks ?? HeritageMark.fromContent(HeritageContent.of(context));

    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: Color.lerp(
          AppColors.heritageSurfaceDark.withValues(alpha: 0),
          AppColors.heritageSurfaceDark.withValues(alpha: 0.94),
          t,
        ),
        border: Border(
          bottom: BorderSide(color: c.lineOnDark.withValues(alpha: t)),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: context.space.md),
        child: Row(
          children: [
            HeritageBanner(
              marks: effectiveMarks,
              variant: HeritageVariant.compact,
              onTap: onBannerTap,
            ),
            if (title != null) ...[
              SizedBox(width: context.space.sm),
              Expanded(child: title!),
            ] else
              const Spacer(),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );

    if (t <= 0.01 || disableScale) {
      return bar;
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12 * t, sigmaY: 12 * t),
        child: bar,
      ),
    );
  }
}
