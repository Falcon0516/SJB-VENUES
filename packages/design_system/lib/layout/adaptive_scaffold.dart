import 'package:core/core.dart';
import 'package:design_system/brand/brand_mark.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/feedback_overlays.dart';
import 'package:design_system/components/navigation.dart';
import 'package:design_system/components/rating_avatar_price.dart';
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
    this.onSignOut,
    this.userFooterWidget,
    this.userDisplayName,
    this.userRoleLabel,
    this.onAccountTap,
    this.onMoreDestinationsTap,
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
  final VoidCallback? onSignOut;
  final Widget? userFooterWidget;
  final String? userDisplayName;
  final String? userRoleLabel;
  final VoidCallback? onAccountTap;
  final VoidCallback? onMoreDestinationsTap;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold> {
  bool _sidebarCollapsed = false;
  bool _compactPillVisible = true;

  String get _currentDestinationTitle {
    if (widget.destinations.isEmpty) return 'SJB Console';
    final idx = widget.selectedIndex.clamp(0, widget.destinations.length - 1);
    return widget.destinations[idx].label;
  }

  Future<void> _openMoreDestinationsSheet(BuildContext context) async {
    if (widget.onMoreDestinationsTap != null) {
      widget.onMoreDestinationsTap!();
      return;
    }
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final roleLabel = widget.userRoleLabel ?? widget.staffRoleBadge;

    await AppBottomSheet.show<void>(
      context,
      title: 'Workspace navigation',
      subtitle: roleLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.userDisplayName != null || roleLabel != null) ...[
            InkWell(
              onTap: widget.onAccountTap == null
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onAccountTap!();
                    },
              borderRadius: r.mdBorder,
              child: Container(
                padding: EdgeInsets.all(s.md),
                decoration: BoxDecoration(
                  color: c.ivory100,
                  borderRadius: r.mdBorder,
                  border: Border.all(color: c.line),
                ),
                child: Row(
                  children: [
                    AppAvatar(
                      name: widget.userDisplayName ?? roleLabel ?? 'Staff',
                    ),
                    SizedBox(width: s.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.userDisplayName ?? 'Staff member',
                            style: t.bodyLarge.semibold,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (roleLabel != null)
                            Text(
                              roleLabel,
                              style: t.caption.withColor(c.inkMuted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    if (widget.onAccountTap != null)
                      AppIcon(
                        AppIcons.chevronRight,
                        size: 18,
                        color: c.inkMuted,
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: s.md),
          ],
          for (var i = 0; i < widget.destinations.length; i++) ...[
            _MoreDestinationTile(
              destination: widget.destinations[i],
              selected: i == widget.selectedIndex,
              onTap: () {
                Navigator.of(context).pop();
                widget.onDestinationSelected(i);
              },
            ),
            SizedBox(height: s.xxs),
          ],
          if (widget.onSignOut != null || widget.onAccountTap != null) ...[
            SizedBox(height: s.sm),
            Divider(color: c.line, height: 1),
            SizedBox(height: s.sm),
            if (widget.onSignOut != null)
              InkWell(
                key: const ValueKey('staff-more-sign-out'),
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onSignOut!();
                },
                borderRadius: r.mdBorder,
                child: Container(
                  constraints: BoxConstraints(minHeight: s.minTouchTarget),
                  padding: EdgeInsets.symmetric(
                    horizontal: s.md,
                    vertical: s.sm,
                  ),
                  decoration: BoxDecoration(
                    color: c.dangerSoft,
                    borderRadius: r.mdBorder,
                    border: Border.all(color: c.danger.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.logout, size: 18, color: c.dangerInk),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(
                          'Sign out',
                          style: t.body.semibold.withColor(c.dangerInk),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (widget.onAccountTap != null)
              InkWell(
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onAccountTap!();
                },
                borderRadius: r.mdBorder,
                child: Container(
                  constraints: BoxConstraints(minHeight: s.minTouchTarget),
                  padding: EdgeInsets.symmetric(
                    horizontal: s.md,
                    vertical: s.sm,
                  ),
                  decoration: BoxDecoration(
                    color: c.ivory100,
                    borderRadius: r.mdBorder,
                    border: Border.all(color: c.line),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.profile, size: 18, color: c.ink),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(
                          'Account & sign out',
                          style: t.body.semibold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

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
      if (widget.mode == AdaptiveNavigationMode.staff) {
        return Scaffold(
          backgroundColor: c.ivory50,
          body: Column(
            children: [
              _StaffCompactTopBar(
                sectionTitle: _currentDestinationTitle,
                roleBadge: widget.staffRoleBadge,
                onCommandPaletteTap: widget.onCommandPaletteTap,
                actions: widget.topActions,
                onSignOut: widget.onSignOut,
              ),
              Expanded(child: bodyWithOptionalBanner),
            ],
          ),
          bottomNavigationBar: widget.showNavOnCompact
              ? _StaffCompactBottomBar(
                  destinations: widget.destinations,
                  selectedIndex: widget.selectedIndex,
                  onSelected: widget.onDestinationSelected,
                  onMoreTap: () => _openMoreDestinationsSheet(context),
                )
              : null,
          floatingActionButton: widget.floatingActionButton,
        );
      }

      return Scaffold(
        backgroundColor: c.ivory50,
        body: NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            final dir = notification.direction.toString();
            if (dir.contains('reverse') && _compactPillVisible) {
              setState(() => _compactPillVisible = false);
            } else if (dir.contains('forward') && !_compactPillVisible) {
              setState(() => _compactPillVisible = true);
            }
            return false;
          },
          child: Stack(
            children: [
              Positioned.fill(child: bodyWithOptionalBanner),
              if (widget.showNavOnCompact)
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
                userFooterWidget: widget.userFooterWidget,
                userDisplayName: widget.userDisplayName,
                userRoleLabel: widget.userRoleLabel ?? widget.staffRoleBadge,
                onAccountTap: widget.onAccountTap,
                onSignOut: widget.onSignOut,
              ),
              VerticalDivider(color: c.line, width: 1),
              Expanded(
                child: Column(
                  children: [
                    if (widget.mode == AdaptiveNavigationMode.staff)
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
        ),
        floatingActionButton: widget.floatingActionButton,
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
            userFooterWidget: widget.userFooterWidget,
            userDisplayName: widget.userDisplayName,
            userRoleLabel: widget.userRoleLabel ?? widget.staffRoleBadge,
            onAccountTap: widget.onAccountTap,
            onSignOut: widget.onSignOut,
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

class _MoreDestinationTile extends StatelessWidget {
  const _MoreDestinationTile({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AdaptiveNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return InkWell(
      onTap: onTap,
      borderRadius: r.mdBorder,
      child: Container(
        constraints: BoxConstraints(minHeight: s.minTouchTarget),
        padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
        decoration: BoxDecoration(
          color: selected ? c.navy900 : c.surface,
          borderRadius: r.mdBorder,
          border: Border.all(color: selected ? c.navy900 : c.line),
        ),
        child: Row(
          children: [
            AppIcon(
              destination.icon,
              size: 18,
              color: selected ? c.brass500 : c.inkMuted,
            ),
            SizedBox(width: s.sm),
            Expanded(
              child: Text(
                destination.label,
                style: t.body.semibold.withColor(selected ? c.onNavy : c.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (destination.badgeCount > 0) ...[
              SizedBox(width: s.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: c.brass500,
                  borderRadius: r.fullBorder,
                ),
                child: Text(
                  '${destination.badgeCount}',
                  style: t.caption.semibold.tabular.withColor(c.navy950),
                ),
              ),
            ],
            if (selected) ...[
              SizedBox(width: s.xs),
              AppIcon(AppIcons.check, size: 16, color: c.brass500),
            ],
          ],
        ),
      ),
    );
  }
}

class _StaffCompactTopBar extends StatelessWidget {
  const _StaffCompactTopBar({
    required this.sectionTitle,
    this.roleBadge,
    this.onCommandPaletteTap,
    this.actions = const [],
    this.onSignOut,
  });

  final String sectionTitle;
  final String? roleBadge;
  final VoidCallback? onCommandPaletteTap;
  final List<Widget> actions;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.xs),
              child: Row(
                children: [
                  const BrandMark(size: 26),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sectionTitle,
                          style: t.bodyLarge.semibold,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (roleBadge != null)
                          Text(
                            roleBadge!,
                            style: t.caption.semibold.withColor(c.brassInk),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  SizedBox(width: s.xs),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.62,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onCommandPaletteTap != null)
                            AppIconButton(
                              icon: AppIcons.search,
                              tooltip: 'Quick jump',
                              onPressed: onCommandPaletteTap,
                            ),
                          ...actions,
                          if (onSignOut != null && actions.isEmpty)
                            AppIconButton(
                              icon: AppIcons.logout,
                              tooltip: 'Sign out',
                              color: c.dangerInk,
                              onPressed: onSignOut,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RailNav extends StatelessWidget {
  const _RailNav({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.userFooterWidget,
    this.userDisplayName,
    this.userRoleLabel,
    this.onAccountTap,
    this.onSignOut,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? userFooterWidget;
  final String? userDisplayName;
  final String? userRoleLabel;
  final VoidCallback? onAccountTap;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final hasFooter = userFooterWidget != null ||
        onSignOut != null ||
        onAccountTap != null ||
        userDisplayName != null;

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
                        borderRadius: r.smBorder,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AppIcon(
                            d.icon,
                            size: 20,
                            color: selected ? c.onNavy : c.inkMuted,
                          ),
                          if (d.badgeCount > 0)
                            Positioned(
                              right: 12,
                              top: 10,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: c.brass500,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (hasFooter) ...[
            Divider(color: c.line, height: 1),
            Padding(
              padding: EdgeInsets.symmetric(vertical: s.sm, horizontal: s.xs),
              child: userFooterWidget ??
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (onAccountTap != null || userDisplayName != null)
                        Tooltip(
                          message: userDisplayName ??
                              userRoleLabel ??
                              'Account settings',
                          child: InkWell(
                            onTap: onAccountTap,
                            borderRadius: r.fullBorder,
                            child: Padding(
                              padding: EdgeInsets.all(s.xxs),
                              child: AppAvatar(
                                name: userDisplayName ??
                                    userRoleLabel ??
                                    'Staff',
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                      if (onSignOut != null) ...[
                        SizedBox(height: s.xs),
                        AppIconButton(
                          key: const ValueKey('rail-sign-out'),
                          icon: AppIcons.logout,
                          tooltip: 'Sign out',
                          color: c.dangerInk,
                          backgroundColor: c.dangerSoft,
                          borderColor: c.danger.withValues(alpha: 0.35),
                          onPressed: onSignOut,
                        ),
                      ],
                    ],
                  ),
            ),
          ],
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
    this.userFooterWidget,
    this.userDisplayName,
    this.userRoleLabel,
    this.onAccountTap,
    this.onSignOut,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final Widget? userFooterWidget;
  final String? userDisplayName;
  final String? userRoleLabel;
  final VoidCallback? onAccountTap;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final width = collapsed ? s.sidebarCollapsedWidth : s.sidebarExpandedWidth;
    final showUserBlock = userFooterWidget != null ||
        userDisplayName != null ||
        userRoleLabel != null ||
        onAccountTap != null ||
        onSignOut != null;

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
                          borderRadius: r.smBorder,
                          child: Container(
                            height: 44,
                            padding: EdgeInsets.symmetric(horizontal: s.sm),
                            decoration: BoxDecoration(
                              color: selected ? c.navy700 : Colors.transparent,
                              borderRadius: r.smBorder,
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
                                        borderRadius: r.fullBorder,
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
            if (showUserBlock) ...[
              Divider(color: c.lineOnDark, height: 1),
              Padding(
                padding: EdgeInsets.fromLTRB(s.xs, s.sm, s.xs, s.xs),
                child: userFooterWidget ??
                    (collapsed
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (onAccountTap != null ||
                                  userDisplayName != null)
                                Tooltip(
                                  message: userDisplayName ??
                                      userRoleLabel ??
                                      'Account',
                                  child: InkWell(
                                    onTap: onAccountTap,
                                    borderRadius: r.fullBorder,
                                    child: AppAvatar(
                                      name: userDisplayName ??
                                          userRoleLabel ??
                                          'Staff',
                                      size: 32,
                                    ),
                                  ),
                                ),
                              if (onSignOut != null) ...[
                                SizedBox(height: s.xxs),
                                AppIconButton(
                                  key: const ValueKey('sidebar-sign-out'),
                                  icon: AppIcons.logout,
                                  tooltip: 'Sign out',
                                  color: c.onNavy,
                                  onPressed: onSignOut,
                                ),
                              ],
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (userDisplayName != null ||
                                  userRoleLabel != null ||
                                  onAccountTap != null)
                                InkWell(
                                  onTap: onAccountTap,
                                  borderRadius: r.smBorder,
                                  child: Container(
                                    padding: EdgeInsets.all(s.xs),
                                    decoration: BoxDecoration(
                                      color: c.navy950.withValues(alpha: 0.45),
                                      borderRadius: r.smBorder,
                                      border: Border.all(color: c.lineOnDark),
                                    ),
                                    child: Row(
                                      children: [
                                        AppAvatar(
                                          name: userDisplayName ??
                                              userRoleLabel ??
                                              'Staff',
                                          size: 32,
                                        ),
                                        SizedBox(width: s.xs),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                userDisplayName ??
                                                    'Staff member',
                                                style: t.caption.semibold
                                                    .withColor(c.onNavy),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              if (userRoleLabel != null)
                                                Text(
                                                  userRoleLabel!,
                                                  style: t.caption.withColor(
                                                    c.onNavyMuted,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (onSignOut != null) ...[
                                SizedBox(height: s.xs),
                                InkWell(
                                  key: const ValueKey('sidebar-sign-out'),
                                  onTap: onSignOut,
                                  borderRadius: r.smBorder,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 40,
                                    ),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: s.sm,
                                      vertical: s.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.navy950.withValues(alpha: 0.55),
                                      borderRadius: r.smBorder,
                                      border: Border.all(color: c.lineOnDark),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        AppIcon(
                                          AppIcons.logout,
                                          size: 16,
                                          color: c.brass500,
                                        ),
                                        SizedBox(width: s.xs),
                                        Text(
                                          'Sign out',
                                          style: t.caption.semibold
                                              .withColor(c.onNavy),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          )),
              ),
            ],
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
      constraints: const BoxConstraints(minHeight: 60),
      padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.xs),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 680;
          return Row(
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
                        if (!narrow) ...[
                          SizedBox(width: s.xs),
                          Text(
                            'Quick jump...',
                            style: t.caption.withColor(c.inkMuted),
                          ),
                          SizedBox(width: s.md),
                          Text('⌘K', style: t.caption.semibold),
                        ],
                      ],
                    ),
                  ),
                ),
              const Spacer(),
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (roleBadge != null) ...[
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: s.sm,
                            vertical: s.xxs,
                          ),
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
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StaffCompactBottomBar extends StatelessWidget {
  const _StaffCompactBottomBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onMoreTap,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = destinations.take(4).toList();
    final hasMore = destinations.length > 4;
    final moreSelected = hasMore && selectedIndex >= 4;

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
                child: _CompactBottomNavItem(
                  icon: items[i].icon,
                  label: items[i].label,
                  selected: i == selectedIndex,
                  badgeCount: items[i].badgeCount,
                  onTap: () => onSelected(i),
                ),
              ),
            if (hasMore)
              Expanded(
                child: _CompactBottomNavItem(
                  key: const ValueKey('staff-compact-more'),
                  icon: AppIcons.moreHorizontal,
                  label: 'More',
                  selected: moreSelected,
                  badgeCount: destinations
                      .skip(4)
                      .fold<int>(0, (sum, d) => sum + d.badgeCount),
                  onTap: onMoreTap,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CompactBottomNavItem extends StatelessWidget {
  const _CompactBottomNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    super.key,
  });

  final AppIcons icon;
  final String label;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final fg = selected ? (c.isDark ? c.brass500 : c.navy900) : c.inkMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AppIcon(icon, size: 20, color: fg),
                if (badgeCount > 0)
                  Positioned(
                    right: -6,
                    top: -3,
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
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (selected ? context.text.caption.semibold : context.text.caption)
                  .withColor(fg),
            ),
          ],
        ),
      ),
    );
  }
}
