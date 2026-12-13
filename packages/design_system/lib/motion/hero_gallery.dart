import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

@immutable
class HeroGalleryItem {
  const HeroGalleryItem({
    required this.id,
    required this.child,
    this.thumbnail,
    this.caption,
    this.interactiveSwipeLock = false,
    this.disableContainerTap = false,
  });

  final String id;
  final Widget child;
  final Widget? thumbnail;
  final String? caption;

  /// Locks outer [PageView] horizontal paging while this slide is active so
  /// horizontal touch drags go directly to the child (e.g. a 360° panorama).
  final bool interactiveSwipeLock;

  /// Skips wrapping [child] in the gallery container's [GestureDetector] tap handler.
  final bool disableContainerTap;
}

/// Swipeable photo pager with `1 / N` counter pill and synchronized thumbnail rail.
class HeroGallery extends StatefulWidget {
  const HeroGallery({
    required this.items,
    this.aspectRatio = 3 / 2,
    this.showThumbnailRail = true,
    this.onTapItem,
    this.borderRadius,
    super.key,
  });

  final List<HeroGalleryItem> items;
  final double aspectRatio;
  final bool showThumbnailRail;
  final ValueChanged<int>? onTapItem;
  final BorderRadius? borderRadius;

  @override
  State<HeroGallery> createState() => _HeroGalleryState();
}

class _HeroGalleryState extends State<HeroGallery> {
  late final PageController _pageController;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    setState(() => _index = index);
    if (context.motionPrefs.reduceMotion) {
      _pageController.jumpToPage(index);
    } else {
      _pageController.animateToPage(
        index,
        duration: context.motion.base,
        curve: context.motion.curveStandard,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final radius = widget.borderRadius ?? r.lgBorder;

    if (widget.items.isEmpty) {
      return AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Container(
          decoration: BoxDecoration(
            color: c.ivory100,
            borderRadius: radius,
          ),
          child: Center(
            child: AppIcon(AppIcons.image, size: 32, color: c.inkMuted),
          ),
        ),
      );
    }

    final safeIndex = _index.clamp(0, widget.items.length - 1);
    final lockSwipe = widget.items[safeIndex].interactiveSwipeLock;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: radius,
          child: AspectRatio(
            aspectRatio: widget.aspectRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pageController,
                  physics: lockSwipe
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: widget.items.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final item = widget.items[i];
                    if (widget.onTapItem == null || item.disableContainerTap) {
                      return item.child;
                    }
                    return GestureDetector(
                      onTap: () => widget.onTapItem!(i),
                      child: item.child,
                    );
                  },
                ),
                if (lockSwipe && widget.items.length > 1) ...[
                  if (safeIndex > 0)
                    Positioned(
                      left: s.sm,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _GalleryNavArrow(
                          icon: AppIcons.chevronLeft,
                          tooltip: 'Previous photo',
                          onTap: () => _goTo(safeIndex - 1),
                        ),
                      ),
                    ),
                  if (safeIndex < widget.items.length - 1)
                    Positioned(
                      right: s.sm,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _GalleryNavArrow(
                          icon: AppIcons.chevronRight,
                          tooltip: 'Next photo',
                          onTap: () => _goTo(safeIndex + 1),
                        ),
                      ),
                    ),
                ],
                Positioned(
                  right: s.md,
                  bottom: s.md,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: s.sm,
                      vertical: s.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: c.navy900.withValues(alpha: 0.82),
                      borderRadius: r.fullBorder,
                    ),
                    child: Text(
                      '${safeIndex + 1} / ${widget.items.length}',
                      style: context.text.caption.tabular.withColor(c.onNavy),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.showThumbnailRail && widget.items.length > 1) ...[
          SizedBox(height: s.sm),
          SizedBox(
            height: 60,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.items.length,
              separatorBuilder: (_, __) => SizedBox(width: s.xs),
              itemBuilder: (context, i) {
                final selected = i == _index;
                final item = widget.items[i];
                return GestureDetector(
                  onTap: () => _goTo(i),
                  child: AnimatedContainer(
                    duration: context.motion.fast,
                    width: 84,
                    decoration: BoxDecoration(
                      borderRadius: r.smBorder,
                      border: Border.all(
                        color: selected ? c.brass500 : c.line,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: item.thumbnail ?? item.child,
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _GalleryNavArrow extends StatelessWidget {
  const _GalleryNavArrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final AppIcons icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = context.radii;
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: c.navy900.withValues(alpha: 0.78),
            borderRadius: r.fullBorder,
            border: Border.all(color: c.lineOnDark),
          ),
          alignment: Alignment.center,
          child: AppIcon(icon, size: 18, color: c.onNavy),
        ),
      ),
    );
  }
}
