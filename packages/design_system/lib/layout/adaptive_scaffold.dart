import 'package:core/core.dart';
import 'package:design_system/brand/brand_mark.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/navigation.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

enum AdaptiveNavigationMode { renter, staff }

@immutable
class AdaptiveNavDestination {
  const AdaptiveNavDestination({
    required this.icon,
    required this.label,
    this.group,
    this.badgeCount = 0,
  });

  final AppIcons icon;
  final String label;
  final String? group;
  final int badgeCount;
}

/// Responsive layout scaffold for both App A (renter) and App B (staff console).
/// Pages never inspect screen width directly — this widget switches cleanly across
/// compact (<600), medium (600..1023), expanded (>=1024), and large (>=1440).
class AdaptiveScaffold extends StatefulWidget {
  const AdaptiveScaffold({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.mode = AdaptiveNavigationMode.renter,
    this.topActions = const [],
    this.floatingActionButton,
    this.showNavOnCompact = true,
    this.staffRoleBadge,
    this.onCommandPaletteTap,
    this.banner,
    super.key,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;
  final AdaptiveNavigationMode mode;
  final List<Widget> topActions;
  final Widget? floatingActionButton;
  final bool showNavOnCompact;
  final String? staffRoleBadge;
  final VoidCallback? onCommandPaletteTap;
  final Widget? banner;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold> {
  bool _sidebarCollapsed = false;
  bool _compactPillVisible = true;

  @override
  Widget build(BuildContext context) {
    final bp = context.breakpoint;
    final c = context.colors;
    final s = context.space;
    final maxWidth = widget.mode == AdaptiveNavigationMode.staff
        ? s.staffContentMaxWidth
        : s.renterContentMaxWidth;

    final bodyWithOptionalBanner = Column(
      children: [
        if (widget.banner != null) widget.banner!,
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: widget.body,
            ),
          ),
        ),
      ],
    );

    if (bp == AppBreakpoint.compact) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (widget.mode == AdaptiveNavigationMode.renter) {
              final dir = notification.direction.toString();
              if (dir.contains('reverse') && _compactPillVisible) {
                setState(() => _compactPillVisible = false);
              } else if (dir.contains('forward') && !_compactPillVisible) {
                setState(() => _compactPillVisible = true);
              }
            }
            return false;
          },
          child: Stack(
            children: [
              Positioned.fill(child: bodyWithOptionalBanner),
              if (widget.showNavOnCompact &&
                  widget.mode == AdaptiveNavigationMode.renter)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FloatingNavPill(
                    visible: _compactPillVisible,
                    currentIndex: widget.selectedIndex,
                    onSelected: widget.onDestinationSelected,
                    items: [
                      for (final d in widget.destinations.take(4))
                        FloatingNavItem(
                          icon: d.icon,
                          label: d.label,
                          badgeCount: d.badgeCount,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: widget.showNavOnCompact &&
                widget.mode == AdaptiveNavigationMode.staff
            ? _StaffCompactBottomBar(
                destinations: widget.destinations,
                selectedIndex: widget.selectedIndex,
                onSelected: widget.onDestinationSelected,
              )
            : null,
        floatingActionButton: widget.floatingActionButton,
      );
    }

    if (bp == AppBreakpoint.medium) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Row(
            children: [
              _RailNav(
                destinations: widget.destinations,
                selectedIndex: widget.selectedIndex,
                onSelected: widget.onDestinationSelected,
              ),
              VerticalDivider(color: c.line, width: 1),
              Expanded(child: bodyWithOptionalBanner),
            ],
          ),
        ),
      );
    }

    // Expanded & Large
    if (widget.mode == AdaptiveNavigationMode.renter) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: Column(
          children: [
            _RenterDesktopTopBar(
              destinations: widget.destinations,
              selectedIndex: widget.selectedIndex,
              onSelected: widget.onDestinationSelected,
              actions: widget.topActions,
            ),
            Expanded(child: bodyWithOptionalBanner),
          ],
        ),
      );
    }

    // Staff expanded collapsible sidebar + top bar
    return Scaffold(
      backgroundColor: c.ivory50,
      body: Row(
        children: [
          _StaffSidebar(
            destinations: widget.destinations,
            selectedIndex: widget.selectedIndex,
            onSelected: widget.onDestinationSelected,
            collapsed: _sidebarCollapsed,
            onToggleCollapse: () =>
                setState(() => _sidebarCollapsed = !_sidebarCollapsed),
          ),
          VerticalDivider(color: c.line, width: 1),
          Expanded(
            child: Column(
              children: [
                _StaffTopBar(
                  roleBadge: widget.staffRoleBadge,
                  onCommandPaletteTap: widget.onCommandPaletteTap,
                  actions: widget.topActions,
                ),
                Expanded(child: bodyWithOptionalBanner),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RailNav extends StatelessWidget {
  const _RailNav({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;

    return Container(
      width: s.sidebarCollapsedWidth,
      color: c.surface,
      child: Column(
        children: [
          SizedBox(height: s.md),
          const BrandMark(size: 32),
          SizedBox(height: s.lg),
          Expanded(
            child: ListView.builder(
              itemCount: destinations.length,
              itemBuilder: (context, i) {
                final d = destinations[i];
                final selected = i == selectedIndex;
                return Tooltip(
                  message: d.label,
                  child: InkWell(
                    onTap: () => onSelected(i),
                    child: Container(
                      height: 52,
                      margin: EdgeInsets.symmetric(
                        horizontal: s.xs,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? c.navy900 : Colors.transparent,
                        borderRadius: context.radii.smBorder,
                      ),
                      child: Center(
                        child: AppIcon(
                          d.icon,
                          size: 20,
                          color: selected ? c.onNavy : c.inkMuted,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RenterDesktopTopBar extends StatelessWidget {
  const _RenterDesktopTopBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.actions,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final scaledText = textScale > 1.25;

    return Container(
      height: scaledText ? null : 72,
      constraints: const BoxConstraints(minHeight: 72),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: s.renterContentMaxWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: s.lg,
              vertical: scaledText ? s.xs : 0,
            ),
            child: Row(
              children: [
                const BrandWordmark(
                  size: BrandWordmarkSize.compact,
                  showMark: true,
                  showRule: false,
                ),
                SizedBox(width: s.xl),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < destinations.length; i++) ...[
                          InkWell(
                            onTap: () => onSelected(i),
                            borderRadius: context.radii.smBorder,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: s.md,
                                vertical: s.xs,
                              ),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: i == selectedIndex
                                        ? c.brass500
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppIcon(
                                    destinations[i].icon,
                                    size: 16,
                                    color: i == selectedIndex
                                        ? (c.isDark ? c.brass500 : c.navy900)
                                        : c.inkMuted,
                                  ),
                                  SizedBox(width: s.xs),
                                  Text(
                                    destinations[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: (i == selectedIndex
                                            ? t.body.semibold
                                            : t.body)
                                        .withColor(
                                      i == selectedIndex ? c.ink : c.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(width: s.sm),
                        ],
                      ],
                    ),
                  ),
                ),
                if (!scaledText)
                  ...actions
                else if (actions.isNotEmpty) ...[
                  SizedBox(width: s.sm),
                  Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StaffSidebar extends StatelessWidget {
  const _StaffSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.collapsed,
    required this.onToggleCollapse,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool collapsed;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final width = collapsed ? s.sidebarCollapsedWidth : s.sidebarExpandedWidth;

    return AnimatedContainer(
      duration: context.motionPrefs.reduceMotion
          ? Duration.zero
          : context.motion.base,
      curve: context.motion.curveStandard,
      width: width,
      color: c.navy900,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(s.md),
              child: Row(
                children: [
                  const BrandMark(
                    size: 28,
                    variant: BrandMarkVariant.ivory,
                  ),
                  if (!collapsed) ...[
                    SizedBox(width: s.sm),
                    Expanded(
                      child: Text(
                        'SJB Console',
                        style: t.bodyLarge.semibold.withColor(c.onNavy),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Divider(color: c.lineOnDark, height: 1),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.symmetric(vertical: s.sm, horizontal: s.xs),
                itemCount: destinations.length,
                itemBuilder: (context, i) {
                  final d = destinations[i];
                  final selected = i == selectedIndex;
                  final prevGroup = i > 0 ? destinations[i - 1].group : null;
                  final showGroupHeader =
                      !collapsed && d.group != null && d.group != prevGroup;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (showGroupHeader)
                        Padding(
                          padding: EdgeInsets.fromLTRB(s.sm, s.md, s.sm, s.xs),
                          child: Text(
                            d.group!.toUpperCase(),
                            style: t.overline.withColor(c.onNavyMuted),
                          ),
                        ),
                      Tooltip(
                        message: collapsed ? d.label : '',
                        child: InkWell(
                          onTap: () => onSelected(i),
                          borderRadius: context.radii.smBorder,
                          child: Container(
                            height: 44,
                            padding: EdgeInsets.symmetric(horizontal: s.sm),
                            decoration: BoxDecoration(
                              color: selected ? c.navy700 : Colors.transparent,
                              borderRadius: context.radii.smBorder,
                              border: Border(
                                left: BorderSide(
                                  color: selected
                                      ? c.brass500
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: collapsed
                                  ? MainAxisAlignment.center
                                  : MainAxisAlignment.start,
                              children: [
                                AppIcon(
                                  d.icon,
                                  size: 18,
                                  color: selected ? c.brass500 : c.onNavyMuted,
                                ),
                                if (!collapsed) ...[
                                  SizedBox(width: s.sm),
                                  Expanded(
                                    child: Text(
                                      d.label,
                                      style: t.body.medium.withColor(
                                        selected ? c.onNavy : c.onNavyMuted,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (d.badgeCount > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.brass500,
                                        borderRadius: context.radii.fullBorder,
                                      ),
                                      child: Text(
                                        '${d.badgeCount}',
                                        style: t.caption.tabular
                                            .withColor(c.navy950),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Divider(color: c.lineOnDark, height: 1),
            Padding(
              padding: EdgeInsets.all(s.xs),
              child: AppIconButton(
                icon: collapsed
                    ? AppIcons.chevronRight
                    : AppIcons.chevronLeft,
                tooltip: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
                color: c.onNavyMuted,
                onPressed: onToggleCollapse,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffTopBar extends StatelessWidget {
  const _StaffTopBar({
    this.roleBadge,
    this.onCommandPaletteTap,
    this.actions = const [],
  });

  final String? roleBadge;
  final VoidCallback? onCommandPaletteTap;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: s.lg),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          if (onCommandPaletteTap != null)
            InkWell(
              onTap: onCommandPaletteTap,
              borderRadius: context.radii.smBorder,
              child: Container(
                height: 36,
                padding: EdgeInsets.symmetric(horizontal: s.sm),
                decoration: BoxDecoration(
                  color: c.ivory100,
                  borderRadius: context.radii.smBorder,
                  border: Border.all(color: c.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(AppIcons.search, size: 15, color: c.inkMuted),
                    SizedBox(width: s.xs),
                    Text(
                      'Quick jump...',
                      style: t.caption.withColor(c.inkMuted),
                    ),
                    SizedBox(width: s.md),
                    Text('⌘K', style: t.caption.semibold),
                  ],
                ),
              ),
            ),
          const Spacer(),
          if (roleBadge != null) ...[
            Container(
              padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
              decoration: BoxDecoration(
                color: c.brass100,
                borderRadius: context.radii.fullBorder,
              ),
              child: Text(
                roleBadge!,
                style: t.caption.semibold.withColor(c.ink),
              ),
            ),
            SizedBox(width: s.sm),
          ],
          ...actions,
        ],
      ),
    );
  }
}

class _StaffCompactBottomBar extends StatelessWidget {
  const _StaffCompactBottomBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final items = destinations.take(4).toList();
    return SafeArea(
      top: false,
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => onSelected(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIcon(
                        items[i].icon,
                        size: 20,
                        color: i == selectedIndex
                            ? (c.isDark ? c.brass500 : c.navy900)
                            : c.inkMuted,
                      ),
                      SizedBox(height: s.xxs),
                      Text(
                        items[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.caption.withColor(
                          i == selectedIndex
                              ? (c.isDark ? c.brass500 : c.navy900)
                              : c.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
