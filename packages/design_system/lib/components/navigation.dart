import 'package:core/core.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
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

/// Compact floating Midnight Navy bottom navigation pill (64 px high, radius full, inset 16 px).
/// Shows label ONLY for the active item + saffron400 dot & subtle sunrise glow beneath active icon; hides calmly on downward scroll.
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
        curve: visible
            ? context.motion.curveEmphasizedDecel
            : context.motion.curveEmphasizedAccel,
        offset: visible ? Offset.zero : const Offset(0, 1.6),
        child: AnimatedOpacity(
          duration: reduce ? Duration.zero : context.motion.fast,
          curve: visible
              ? context.motion.curveEmphasizedDecel
              : context.motion.curveEmphasizedAccel,
          opacity: visible ? 1 : 0,
          child: Padding(
            padding: EdgeInsets.fromLTRB(s.md, 0, s.md, s.md),
            child: ClipRRect(
              borderRadius: r.fullBorder,
              child: Container(
                height: s.floatingNavHeight,
                padding: EdgeInsets.symmetric(horizontal: s.sm),
                decoration: BoxDecoration(
                  color: c.navy900,
                  borderRadius: r.fullBorder,
                  border: Border.all(color: c.lineOnDark),
                  boxShadow: context.elevation.e3,
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: s.lg,
                      right: s.lg,
                      height: 1,
                      child: const IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppColors.gradGoldHairline,
                          ),
                        ),
                      ),
                    ),
                    Center(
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
                  ],
                ),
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
    final reduce = context.motionPrefs.reduceMotion;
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
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (selected)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0.42,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: context.radii.fullBorder,
                          gradient: AppColors.gradSunrise,
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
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
                                    color: c.saffron400,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: s.xxs),
                        AnimatedContainer(
                          duration:
                              reduce ? Duration.zero : context.motion.fast,
                          curve: context.motion.curveEmphasizedDecel,
                          width: selected ? 4 : 0,
                          height: 4,
                          decoration: BoxDecoration(
                            color: c.saffron400,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: reduce ? Duration.zero : context.motion.fast,
                      curve: context.motion.curveEmphasizedDecel,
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
            ],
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

/// Alias for [AppTabs] matching Saffron Atrium naming.
typedef AppTabBar = AppTabs;

/// Editorial underline tabs with sliding `gradGoldHairline` indicator (`curveEmphasizedDecel`).
class AppTabs extends StatefulWidget {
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
  State<AppTabs> createState() => _AppTabsState();
}

class _AppTabsState extends State<AppTabs> {
  final GlobalKey _stackKey = GlobalKey();
  late List<GlobalKey> _tabKeys;
  double? _indicatorLeft;
  double? _indicatorWidth;

  @override
  void initState() {
    super.initState();
    _tabKeys = List<GlobalKey>.generate(widget.tabs.length, (_) => GlobalKey());
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant AppTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabs.length != widget.tabs.length) {
      _tabKeys =
          List<GlobalKey>.generate(widget.tabs.length, (_) => GlobalKey());
      _indicatorLeft = null;
      _indicatorWidth = null;
    }
    _scheduleMeasure();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.tabs.isEmpty) return;
      final idx = widget.selectedIndex.clamp(0, _tabKeys.length - 1);
      final stackObj = _stackKey.currentContext?.findRenderObject();
      final tabObj = _tabKeys[idx].currentContext?.findRenderObject();
      if (stackObj is! RenderBox ||
          tabObj is! RenderBox ||
          !stackObj.hasSize ||
          !tabObj.hasSize) {
        return;
      }
      final offset = tabObj.localToGlobal(Offset.zero, ancestor: stackObj);
      final nextLeft = offset.dx;
      final nextWidth = tabObj.size.width;
      if (_indicatorLeft != nextLeft || _indicatorWidth != nextWidth) {
        setState(() {
          _indicatorLeft = nextLeft;
          _indicatorWidth = nextWidth;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduce = context.motionPrefs.reduceMotion;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Stack(
          key: _stackKey,
          children: [
            Row(
              children: [
                for (var i = 0; i < widget.tabs.length; i++)
                  InkWell(
                    key: _tabKeys[i],
                    onTap: () => widget.onSelected(i),
                    child: Container(
                      constraints: BoxConstraints(minHeight: s.minTouchTarget),
                      padding: EdgeInsets.symmetric(
                        horizontal: s.md,
                        vertical: s.sm,
                      ),
                      decoration:
                          _indicatorWidth == null && i == widget.selectedIndex
                              ? BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: c.saffron400,
                                      width: 2.5,
                                    ),
                                  ),
                                )
                              : null,
                      child: Center(
                        child: Text(
                          widget.tabs[i],
                          style: (i == widget.selectedIndex
                                  ? t.body.semibold
                                  : t.body)
                              .withColor(
                            i == widget.selectedIndex ? c.ink : c.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (_indicatorWidth != null && _indicatorLeft != null)
              AnimatedPositioned(
                duration: reduce ? Duration.zero : context.motion.base,
                curve: context.motion.curveEmphasizedDecel,
                left: _indicatorLeft,
                width: _indicatorWidth,
                bottom: 0,
                height: 2.5,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: AppColors.gradGoldHairline,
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

/// Segmented control (e.g. Guided | Describe, List | Calendar, Hourly | Daily)
/// with Midnight Navy active pill and subtle saffron hairline accent.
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
    final reduce = context.motionPrefs.reduceMotion;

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
                  duration: reduce ? Duration.zero : context.motion.fast,
                  curve: context.motion.curveEmphasizedDecel,
                  constraints: BoxConstraints(minHeight: s.minTouchTarget - 8),
                  padding:
                      EdgeInsets.symmetric(horizontal: s.md, vertical: s.xs),
                  decoration: BoxDecoration(
                    color:
                        entry.key == selected ? c.navy900 : Colors.transparent,
                    borderRadius: BorderRadius.circular(r.md - 3),
                    border: entry.key == selected && c.isDark
                        ? Border.all(color: c.lineOnDark)
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        entry.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.body.semibold.withColor(
                          entry.key == selected ? c.onNavy : c.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      AnimatedContainer(
                        duration: reduce ? Duration.zero : context.motion.fast,
                        curve: context.motion.curveEmphasizedDecel,
                        width: entry.key == selected ? 20 : 0,
                        height: 1.5,
                        decoration: BoxDecoration(
                          color: c.saffron400,
                          borderRadius: r.fullBorder,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
