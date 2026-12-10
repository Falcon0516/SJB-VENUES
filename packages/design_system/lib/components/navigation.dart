import 'package:core/core.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

@immutable
class FloatingNavItem {
  const FloatingNavItem({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
  });

  final AppIcons icon;
  final String label;
  final int badgeCount;
}

/// Compact floating navy bottom navigation pill (64 px high, radius full, inset 16 px).
/// Shows label ONLY for the active item + brass dot beneath active icon; hides on downward scroll.
class FloatingNavPill extends StatelessWidget {
  const FloatingNavPill({
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    this.visible = true,
    super.key,
  });

  final List<FloatingNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final reduce = context.motionPrefs.reduceMotion;

    return SafeArea(
      top: false,
      child: AnimatedSlide(
        duration: reduce ? Duration.zero : context.motion.base,
        curve: context.motion.curveStandard,
        offset: visible ? Offset.zero : const Offset(0, 1.6),
        child: AnimatedOpacity(
          duration: reduce ? Duration.zero : context.motion.fast,
          opacity: visible ? 1 : 0,
          child: Padding(
            padding: EdgeInsets.fromLTRB(s.md, 0, s.md, s.md),
            child: Container(
              height: s.floatingNavHeight,
              padding: EdgeInsets.symmetric(horizontal: s.sm),
              decoration: BoxDecoration(
                color: c.navy900,
                borderRadius: r.fullBorder,
                border: Border.all(color: c.lineOnDark),
                boxShadow: context.elevation.e3,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < items.length; i++)
                    _FloatingNavTab(
                      item: items[i],
                      selected: i == currentIndex,
                      onTap: () => onSelected(i),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingNavTab extends StatelessWidget {
  const _FloatingNavTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final FloatingNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final color = selected ? c.onNavy : c.onNavyMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: context.radii.fullBorder,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: s.minTouchTarget,
            minHeight: s.minTouchTarget,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AppIcon(item.icon, size: 20, color: color),
                        if (item.badgeCount > 0)
                          Positioned(
                            right: -4,
                            top: -2,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: c.brass500,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: s.xxs),
                    AnimatedContainer(
                      duration: context.motion.fast,
                      width: selected ? 4 : 0,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.brass500,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: context.motionPrefs.reduceMotion
                      ? Duration.zero
                      : context.motion.fast,
                  curve: context.motion.curveStandard,
                  child: selected
                      ? Padding(
                          padding: EdgeInsets.only(left: s.xs),
                          child: Text(
                            item.label,
                            style: t.caption.semibold.withColor(c.onNavy),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sticky navy price bar for compact Venue Detail: date/slot + tabular INR left, ivory CTA right.
class StickyPriceBar extends StatelessWidget {
  const StickyPriceBar({
    required this.dateLabel,
    required this.totalPaise,
    required this.ctaLabel,
    required this.onCtaPressed,
    this.caption = 'Estimated total',
    this.isLoading = false,
    super.key,
  });

  final String dateLabel;
  final int totalPaise;
  final String ctaLabel;
  final VoidCallback? onCtaPressed;
  final String caption;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compactScale = textScale > 1.25;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(s.md, s.xs, s.md, s.md),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
          decoration: BoxDecoration(
            color: c.navy900,
            borderRadius: compactScale ? r.lgBorder : r.fullBorder,
            border: Border.all(color: c.lineOnDark),
            boxShadow: context.elevation.e3,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useWrap = compactScale || constraints.maxWidth < 260;
              return Row(
                children: [
                  SizedBox(width: s.xs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          dateLabel,
                          style: t.caption.withColor(c.onNavyMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (useWrap)
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: s.xs,
                            runSpacing: 2,
                            children: [
                              Text(
                                formatInrFromPaise(totalPaise),
                                style: t.h3.tabular.withColor(c.brass500),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                caption,
                                style: t.caption.withColor(c.onNavyMuted),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          )
                        else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                flex: 0,
                                child: Text(
                                  formatInrFromPaise(totalPaise),
                                  style: t.h3.tabular.withColor(c.brass500),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(width: s.xs),
                              Flexible(
                                child: Text(
                                  caption,
                                  style: t.caption.withColor(c.onNavyMuted),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  SizedBox(width: s.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * (useWrap ? 0.46 : 0.62),
                    ),
                    child: AppPrimaryButton(
                      label: ctaLabel,
                      onPressed: onCtaPressed,
                      isLoading: isLoading,
                      inverted: true,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Editorial underline tabs with thin brass indicator.
class AppTabs extends StatelessWidget {
  const AppTabs({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              InkWell(
                onTap: () => onSelected(i),
                child: Container(
                  constraints: BoxConstraints(minHeight: s.minTouchTarget),
                  padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color:
                            i == selectedIndex ? c.brass500 : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      tabs[i],
                      style: (i == selectedIndex ? t.body.semibold : t.body)
                          .withColor(i == selectedIndex ? c.ink : c.inkMuted),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Segmented control (e.g. Guided | Describe, List | Calendar, Hourly | Daily).
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    required this.segments,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.xxs),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in segments.entries)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(entry.key),
                child: AnimatedContainer(
                  duration: context.motionPrefs.reduceMotion
                      ? Duration.zero
                      : context.motion.fast,
                  curve: context.motion.curveStandard,
                  constraints: BoxConstraints(minHeight: s.minTouchTarget - 8),
                  padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.xs),
                  decoration: BoxDecoration(
                    color: entry.key == selected ? c.navy900 : Colors.transparent,
                    borderRadius: BorderRadius.circular(r.md - 3),
                  ),
                  child: Center(
                    child: Text(
                      entry.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.body.semibold.withColor(
                        entry.key == selected ? c.onNavy : c.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
