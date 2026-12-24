import 'dart:ui' show ImageFilter;

import 'package:core/core.dart';
import 'package:design_system/brand/brand_mark.dart';
import 'package:design_system/brand/heritage_banner.dart';
import 'package:design_system/brand/heritage_sheet.dart';
import 'package:design_system/brand/saffron_header_theme.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/feedback_overlays.dart';
import 'package:design_system/components/navigation.dart';
import 'package:design_system/components/rating_avatar_price.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/motion.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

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
    this.headerBanner,
    this.onHeritageTap,
    this.topProgressIndicator,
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
  final Widget? headerBanner;
  final VoidCallback? onHeritageTap;
  final Widget? topProgressIndicator;
  final VoidCallback? onSignOut;
  final Widget? userFooterWidget;
  final String? userDisplayName;
  final String? userRoleLabel;
  final VoidCallback? onAccountTap;
  final VoidCallback? onMoreDestinationsTap;

  @override
  State<AdaptiveScaffold> createState() => _AdaptiveScaffoldState();
}

class _AdaptiveScaffoldState extends State<AdaptiveScaffold>
    with TickerProviderStateMixin {
  bool _sidebarCollapsed = false;
  bool _compactPillVisible = true;
  final GlobalKey _staffHeaderKey = GlobalKey();
  late final AnimationController _staffHeaderCollapseController =
      AnimationController(vsync: this, value: 0);
  double _lastStaffHeaderExtent = 80;

  @override
  void didUpdateWidget(covariant AdaptiveScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex &&
        _staffHeaderCollapseController.value != 0.0) {
      _animateStaffHeaderTo(0);
    }
  }

  @override
  void dispose() {
    _staffHeaderCollapseController.dispose();
    super.dispose();
  }

  void _measureStaffHeaderExtent() {
    final ro = _staffHeaderKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.hasSize && ro.size.height >= 48) {
      _lastStaffHeaderExtent = ro.size.height;
    }
  }

  void _animateStaffHeaderTo(double target) {
    final reduce = mounted && context.motionPrefs.reduceMotion;
    if (reduce) {
      _staffHeaderCollapseController.value = target;
      return;
    }
    _staffHeaderCollapseController.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }

  bool _handleStaffBodyScroll(ScrollNotification notification) {
    if (widget.mode != AdaptiveNavigationMode.staff) return false;
    if (notification.metrics.axis != Axis.vertical) return false;
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      return false;
    }

    if (_staffHeaderCollapseController.value <= 0.001) {
      _measureStaffHeaderExtent();
    }
    final hideExtent = _lastStaffHeaderExtent.clamp(60.0, 220.0);
    final currentValue = _staffHeaderCollapseController.value;
    final expandedSurplus =
        notification.metrics.maxScrollExtent + currentValue * hideExtent;

    // Guard short views where hiding the header would eliminate scrollable
    // overflow and cause layout-clamp oscillation.
    if (expandedSurplus <= hideExtent + 48) {
      if (currentValue > 0.0) {
        _animateStaffHeaderTo(0);
      }
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta;
      if (delta == null || delta == 0) return false;
      if (notification.metrics.pixels <= 0) {
        if (currentValue != 0.0) {
          _staffHeaderCollapseController.value = 0.0;
        }
        return false;
      }
      if (notification.metrics.pixels > notification.metrics.maxScrollExtent) {
        return false;
      }
      _staffHeaderCollapseController.stop();
      final next = (currentValue + delta / hideExtent).clamp(0.0, 1.0);
      if (next != currentValue) {
        _staffHeaderCollapseController.value = next;
      }
    } else if (notification is ScrollEndNotification) {
      if (currentValue > 0.0 && currentValue < 1.0) {
        final target =
            (notification.metrics.pixels > hideExtent * 0.5 &&
                    currentValue >= 0.5)
                ? 1.0
                : 0.0;
        _animateStaffHeaderTo(target);
      }
    }
    return false;
  }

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

    final bodyWithOptionalBanner = NotificationListener<ScrollNotification>(
      onNotification: _handleStaffBodyScroll,
      child: Column(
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
      ),
    );

    if (bp == AppBreakpoint.compact) {
      if (widget.mode == AdaptiveNavigationMode.staff) {
        return Scaffold(
          backgroundColor: c.ivory50,
          body: Column(
            children: [
              _CollapsibleStaffHeader(
                collapseListenable: _staffHeaderCollapseController,
                child: KeyedSubtree(
                  key: _staffHeaderKey,
                  child: _StaffCompactTopBar(
                    sectionTitle: _currentDestinationTitle,
                    roleBadge: widget.staffRoleBadge,
                    onCommandPaletteTap: widget.onCommandPaletteTap,
                    actions: widget.topActions,
                    onSignOut: widget.onSignOut,
                    onHeritageTap: widget.onHeritageTap,
                  ),
                ),
              ),
              if (widget.topProgressIndicator != null)
                widget.topProgressIndicator!,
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
              Positioned.fill(
                child: Column(
                  children: [
                    if (widget.topProgressIndicator != null)
                      widget.topProgressIndicator!,
                    Expanded(child: bodyWithOptionalBanner),
                  ],
                ),
              ),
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
                onHeritageTap: widget.onHeritageTap,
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
                      _CollapsibleStaffHeader(
                        collapseListenable: _staffHeaderCollapseController,
                        child: KeyedSubtree(
                          key: _staffHeaderKey,
                          child: _StaffTopBar(
                            roleBadge: widget.staffRoleBadge,
                            onCommandPaletteTap: widget.onCommandPaletteTap,
                            actions: widget.topActions,
                          ),
                        ),
                      ),
                    if (widget.topProgressIndicator != null)
                      widget.topProgressIndicator!,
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
              headerBanner: widget.headerBanner,
              onHeritageTap: widget.onHeritageTap,
            ),
            if (widget.topProgressIndicator != null)
              widget.topProgressIndicator!,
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
            headerBanner: widget.headerBanner,
            onHeritageTap: widget.onHeritageTap,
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
                _CollapsibleStaffHeader(
                  collapseListenable: _staffHeaderCollapseController,
                  child: KeyedSubtree(
                    key: _staffHeaderKey,
                    child: _StaffTopBar(
                      roleBadge: widget.staffRoleBadge,
                      onCommandPaletteTap: widget.onCommandPaletteTap,
                      actions: widget.topActions,
                    ),
                  ),
                ),
                if (widget.topProgressIndicator != null)
                  widget.topProgressIndicator!,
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
    this.onHeritageTap,
  });

  final String sectionTitle;
  final String? roleBadge;
  final VoidCallback? onCommandPaletteTap;
  final List<Widget> actions;
  final VoidCallback? onSignOut;
  final VoidCallback? onHeritageTap;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return SjbSaffronHeaderBand(
      expand: false,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Padding(
              padding: EdgeInsets.fromLTRB(s.md, s.xxs, s.md, s.xs + 4),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    const Flexible(
                      flex: 5,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: SjbHeritageLogosRow(logoSize: 40),
                        ),
                      ),
                    ),
                    SizedBox(width: s.xs),
                    Flexible(
                      flex: 6,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (roleBadge != null) ...[
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: s.xs,
                                    vertical: s.xxs,
                                  ),
                                  decoration: SjbSaffronHeaderTokens
                                      .navyChipDecoration(r.fullBorder),
                                  child: Text(
                                    roleBadge!,
                                    style: t.caption.semibold.withColor(
                                      SjbSaffronHeaderTokens.brandSaffron,
                                    ),
                                  ),
                                ),
                                SizedBox(width: s.xs),
                              ],
                              if (onCommandPaletteTap != null) ...[
                                DecoratedBox(
                                  decoration: SjbSaffronHeaderTokens
                                      .navyChipDecoration(r.fullBorder),
                                  child: AppIconButton(
                                    icon: AppIcons.search,
                                    tooltip: 'Quick jump',
                                    color: SjbSaffronHeaderTokens.chipIconAccent,
                                    onPressed: onCommandPaletteTap,
                                  ),
                                ),
                                SizedBox(width: s.xs),
                              ],
                              ...actions,
                              if (onSignOut != null && actions.isEmpty)
                                DecoratedBox(
                                  decoration: SjbSaffronHeaderTokens
                                      .navyChipDecoration(r.fullBorder),
                                  child: AppIconButton(
                                    icon: AppIcons.logout,
                                    tooltip: 'Sign out',
                                    color: SjbSaffronHeaderTokens.chipIconAccent,
                                    onPressed: onSignOut,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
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
    this.onHeritageTap,
    this.userFooterWidget,
    this.userDisplayName,
    this.userRoleLabel,
    this.onAccountTap,
    this.onSignOut,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback? onHeritageTap;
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
          HeritageBanner(
            variant: HeritageVariant.mini,
            onTap: onHeritageTap,
          ),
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
                          if (selected)
                            Positioned(
                              left: 6,
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: c.saffron400,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          if (d.badgeCount > 0)
                            Positioned(
                              right: 12,
                              top: 10,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: c.saffron400,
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
                                name:
                                    userDisplayName ?? userRoleLabel ?? 'Staff',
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

class _RenterDesktopTopBar extends StatefulWidget {
  const _RenterDesktopTopBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.actions,
    this.headerBanner,
    this.onHeritageTap,
  });

  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<Widget> actions;
  final Widget? headerBanner;
  final VoidCallback? onHeritageTap;

  @override
  State<_RenterDesktopTopBar> createState() => _RenterDesktopTopBarState();
}

class _RenterDesktopTopBarState extends State<_RenterDesktopTopBar> {
  final GlobalKey _stackKey = GlobalKey();
  late List<GlobalKey> _tabKeys;
  double? _indicatorLeft;
  double? _indicatorWidth;

  @override
  void initState() {
    super.initState();
    _tabKeys = List<GlobalKey>.generate(
      widget.destinations.length,
      (_) => GlobalKey(),
    );
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant _RenterDesktopTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destinations.length != widget.destinations.length) {
      _tabKeys = List<GlobalKey>.generate(
        widget.destinations.length,
        (_) => GlobalKey(),
      );
      _indicatorLeft = null;
      _indicatorWidth = null;
    }
    _scheduleMeasure();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.destinations.isEmpty) return;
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
    final s = context.space;
    final t = context.text;
    final reduce = context.motionPrefs.reduceMotion;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final scaledText = textScale > 1.25;

    final leftIdentity = widget.headerBanner ??
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MotionPreferencesScope(
              preferences: context.motionPrefs.copyWith(lowPowerMode: true),
              child: HeritageBanner(
                variant: HeritageVariant.mini,
                onTap: widget.onHeritageTap,
              ),
            ),
            SizedBox(width: s.xs),
            Flexible(
              child: InkWell(
                onTap:
                    widget.onHeritageTap ?? () => HeritageSheet.show(context),
                borderRadius: context.radii.smBorder,
                child: const BrandWordmark(
                  size: BrandWordmarkSize.compact,
                  showRule: false,
                ),
              ),
            ),
          ],
        );

    return Container(
      height: scaledText ? null : 72,
      constraints: const BoxConstraints(minHeight: 72),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.94),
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
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: scaledText ? 340 : 420,
                  ),
                  child: leftIdentity,
                ),
                SizedBox(width: s.lg),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Stack(
                      key: _stackKey,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0;
                                i < widget.destinations.length;
                                i++) ...[
                              InkWell(
                                key: _tabKeys[i],
                                onTap: () => widget.onSelected(i),
                                borderRadius: context.radii.smBorder,
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: s.md,
                                    vertical: s.xs,
                                  ),
                                  decoration: _indicatorWidth == null &&
                                          i == widget.selectedIndex
                                      ? BoxDecoration(
                                          border: Border(
                                            bottom: BorderSide(
                                              color: c.saffron400,
                                              width: 2.5,
                                            ),
                                          ),
                                        )
                                      : null,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AppIcon(
                                        widget.destinations[i].icon,
                                        size: 16,
                                        color: i == widget.selectedIndex
                                            ? (c.isDark
                                                ? c.saffron400
                                                : c.navy900)
                                            : c.inkMuted,
                                      ),
                                      SizedBox(width: s.xs),
                                      Text(
                                        widget.destinations[i].label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: (i == widget.selectedIndex
                                                ? t.body.semibold
                                                : t.body)
                                            .withColor(
                                          i == widget.selectedIndex
                                              ? c.ink
                                              : c.inkMuted,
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
                        if (_indicatorWidth != null && _indicatorLeft != null)
                          AnimatedPositioned(
                            duration:
                                reduce ? Duration.zero : context.motion.base,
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
                ),
                if (!scaledText)
                  ...widget.actions
                else if (widget.actions.isNotEmpty) ...[
                  SizedBox(width: s.sm),
                  Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: widget.actions,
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

class _StaffSidebar extends StatefulWidget {
  const _StaffSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.collapsed,
    required this.onToggleCollapse,
    this.headerBanner,
    this.onHeritageTap,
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
  final Widget? headerBanner;
  final VoidCallback? onHeritageTap;
  final Widget? userFooterWidget;
  final String? userDisplayName;
  final String? userRoleLabel;
  final VoidCallback? onAccountTap;
  final VoidCallback? onSignOut;

  @override
  State<_StaffSidebar> createState() => _StaffSidebarState();
}

class _StaffSidebarState extends State<_StaffSidebar> {
  final GlobalKey _listStackKey = GlobalKey();
  late List<GlobalKey> _itemKeys;
  double? _indicatorTop;

  @override
  void initState() {
    super.initState();
    _itemKeys = List<GlobalKey>.generate(
      widget.destinations.length,
      (_) => GlobalKey(),
    );
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant _StaffSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destinations.length != widget.destinations.length) {
      _itemKeys = List<GlobalKey>.generate(
        widget.destinations.length,
        (_) => GlobalKey(),
      );
      _indicatorTop = null;
    }
    _scheduleMeasure();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.destinations.isEmpty) return;
      final idx = widget.selectedIndex.clamp(0, _itemKeys.length - 1);
      final stackObj = _listStackKey.currentContext?.findRenderObject();
      final itemObj = _itemKeys[idx].currentContext?.findRenderObject();
      if (stackObj is! RenderBox ||
          itemObj is! RenderBox ||
          !stackObj.hasSize ||
          !itemObj.hasSize) {
        return;
      }
      final offset = itemObj.localToGlobal(Offset.zero, ancestor: stackObj);
      final nextTop = offset.dy;
      if (_indicatorTop != nextTop) {
        setState(() => _indicatorTop = nextTop);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final reduce = context.motionPrefs.reduceMotion;
    final width =
        widget.collapsed ? s.sidebarCollapsedWidth : s.sidebarExpandedWidth;
    final showUserBlock = widget.userFooterWidget != null ||
        widget.userDisplayName != null ||
        widget.userRoleLabel != null ||
        widget.onAccountTap != null ||
        widget.onSignOut != null;

    return AnimatedContainer(
      duration: reduce ? Duration.zero : context.motion.base,
      curve: context.motion.curveEmphasizedDecel,
      width: width,
      decoration: BoxDecoration(
        color: c.isDark ? c.navy900 : SjbSaffronHeaderTokens.sidebarSurface,
        border: Border(
          right: BorderSide(
            color: c.isDark
                ? c.lineOnDark
                : SjbSaffronHeaderTokens.sidebarBorder,
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(s.md),
              child: widget.headerBanner ??
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final showCompactRow =
                          !widget.collapsed && constraints.maxWidth >= 172;
                      if (!showCompactRow) {
                        return Center(
                          child: HeritageBanner(
                            variant: HeritageVariant.mini,
                            onTap: widget.onHeritageTap,
                          ),
                        );
                      }
                      return Row(
                        children: [
                          MotionPreferencesScope(
                            preferences: context.motionPrefs
                                .copyWith(lowPowerMode: true),
                            child: HeritageBanner(
                              variant: HeritageVariant.mini,
                              onTap: widget.onHeritageTap,
                            ),
                          ),
                          SizedBox(width: s.sm),
                          Expanded(
                            child: Text(
                              'SJB Console',
                              style: t.bodyLarge.semibold.withColor(
                                c.isDark
                                    ? c.onNavy
                                    : SjbSaffronHeaderTokens.brandSaffron,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
            ),
            Divider(
              color: c.isDark
                  ? c.lineOnDark
                  : SjbSaffronHeaderTokens.sidebarBorder,
              height: 1,
            ),
            Expanded(
              child: Stack(
                key: _listStackKey,
                children: [
                  ListView.builder(
                    padding:
                        EdgeInsets.symmetric(vertical: s.sm, horizontal: s.xs),
                    itemCount: widget.destinations.length,
                    itemBuilder: (context, i) {
                      final d = widget.destinations[i];
                      final selected = i == widget.selectedIndex;
                      final prevGroup =
                          i > 0 ? widget.destinations[i - 1].group : null;
                      final showGroupHeader = !widget.collapsed &&
                          d.group != null &&
                          d.group != prevGroup;

                      final activeBg = c.isDark
                          ? c.navy700
                          : SjbSaffronHeaderTokens.sidebarActiveFill;
                      final activeText = c.isDark
                          ? c.onNavy
                          : SjbSaffronHeaderTokens.brandSaffron;
                      final inactiveText =
                          c.isDark ? c.onNavyMuted : c.inkMuted;
                      final activeIcon = c.isDark
                          ? c.saffron400
                          : SjbSaffronHeaderTokens.brandSaffronAccent;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showGroupHeader)
                            Padding(
                              padding:
                                  EdgeInsets.fromLTRB(s.sm, s.md, s.sm, s.xs),
                              child: Text(
                                d.group!.toUpperCase(),
                                style: t.overline.withColor(
                                  c.isDark ? c.onNavyMuted : c.inkMuted,
                                ),
                              ),
                            ),
                          Tooltip(
                            message: widget.collapsed ? d.label : '',
                            child: InkWell(
                              key: _itemKeys[i],
                              onTap: () => widget.onSelected(i),
                              borderRadius: r.smBorder,
                              child: Container(
                                height: 44,
                                padding: EdgeInsets.symmetric(horizontal: s.sm),
                                decoration: BoxDecoration(
                                  color:
                                      selected ? activeBg : Colors.transparent,
                                  borderRadius: r.smBorder,
                                  border: _indicatorTop == null
                                      ? Border(
                                          left: BorderSide(
                                            color: selected
                                                ? activeIcon
                                                : Colors.transparent,
                                            width: 2.5,
                                          ),
                                        )
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: widget.collapsed
                                      ? MainAxisAlignment.center
                                      : MainAxisAlignment.start,
                                  children: [
                                    AppIcon(
                                      d.icon,
                                      size: 18,
                                      color:
                                          selected ? activeIcon : inactiveText,
                                    ),
                                    if (!widget.collapsed) ...[
                                      SizedBox(width: s.sm),
                                      Expanded(
                                        child: Text(
                                          d.label,
                                          style: (selected
                                                  ? t.body.semibold
                                                  : t.body.medium)
                                              .withColor(
                                            selected
                                                ? activeText
                                                : inactiveText,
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
                                            color: activeIcon,
                                            borderRadius: r.fullBorder,
                                          ),
                                          child: Text(
                                            '${d.badgeCount}',
                                            style: t.caption.tabular.withColor(
                                              c.isDark
                                                  ? c.navy950
                                                  : Colors.white,
                                            ),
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
                  if (_indicatorTop != null)
                    AnimatedPositioned(
                      duration: reduce ? Duration.zero : context.motion.fast,
                      curve: context.motion.curveEmphasizedDecel,
                      left: s.xs,
                      top: _indicatorTop! + 8,
                      width: 2.5,
                      height: 28,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.isDark
                                ? c.saffron400
                                : SjbSaffronHeaderTokens.brandSaffronAccent,
                            borderRadius: r.fullBorder,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (showUserBlock) ...[
              Divider(
                color: c.isDark
                    ? c.lineOnDark
                    : SjbSaffronHeaderTokens.sidebarBorder,
                height: 1,
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(s.xs, s.sm, s.xs, s.xs),
                child: widget.userFooterWidget ??
                    (widget.collapsed
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.onAccountTap != null ||
                                  widget.userDisplayName != null)
                                Tooltip(
                                  message: widget.userDisplayName ??
                                      widget.userRoleLabel ??
                                      'Account',
                                  child: InkWell(
                                    onTap: widget.onAccountTap,
                                    borderRadius: r.fullBorder,
                                    child: AppAvatar(
                                      name: widget.userDisplayName ??
                                          widget.userRoleLabel ??
                                          'Staff',
                                      size: 32,
                                    ),
                                  ),
                                ),
                              if (widget.onSignOut != null) ...[
                                SizedBox(height: s.xxs),
                                AppIconButton(
                                  key: const ValueKey('sidebar-sign-out'),
                                  icon: AppIcons.logout,
                                  tooltip: 'Sign out',
                                  color: c.isDark
                                      ? c.onNavy
                                      : SjbSaffronHeaderTokens.chipIconAccent,
                                  onPressed: widget.onSignOut,
                                ),
                              ],
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.userDisplayName != null ||
                                  widget.userRoleLabel != null ||
                                  widget.onAccountTap != null)
                                InkWell(
                                  onTap: widget.onAccountTap,
                                  borderRadius: r.smBorder,
                                  child: Container(
                                    padding: EdgeInsets.all(s.xs),
                                    decoration: BoxDecoration(
                                      color: c.isDark
                                          ? c.navy950.withValues(alpha: 0.45)
                                          : Colors.white,
                                      borderRadius: r.smBorder,
                                      border: Border.all(
                                        color: c.isDark
                                            ? c.lineOnDark
                                            : SjbSaffronHeaderTokens
                                                .sidebarBorder,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        AppAvatar(
                                          name: widget.userDisplayName ??
                                              widget.userRoleLabel ??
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
                                                widget.userDisplayName ??
                                                    'Staff member',
                                                style: t.caption.semibold
                                                    .withColor(
                                                  c.isDark ? c.onNavy : c.ink,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              if (widget.userRoleLabel != null)
                                                Text(
                                                  widget.userRoleLabel!,
                                                  style: t.caption.withColor(
                                                    c.isDark
                                                        ? c.onNavyMuted
                                                        : c.inkMuted,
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
                              if (widget.onSignOut != null) ...[
                                SizedBox(height: s.xs),
                                InkWell(
                                  key: const ValueKey('sidebar-sign-out'),
                                  onTap: widget.onSignOut,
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
                                      color: c.isDark
                                          ? c.navy950.withValues(alpha: 0.55)
                                          : Colors.white,
                                      borderRadius: r.smBorder,
                                      border: Border.all(
                                        color: c.isDark
                                            ? c.lineOnDark
                                            : SjbSaffronHeaderTokens
                                                .sidebarBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        AppIcon(
                                          AppIcons.logout,
                                          size: 16,
                                          color: c.isDark
                                              ? c.brass500
                                              : SjbSaffronHeaderTokens
                                                  .chipIconAccent,
                                        ),
                                        SizedBox(width: s.xs),
                                        Text(
                                          'Sign out',
                                          style: t.caption.semibold.withColor(
                                            c.isDark ? c.onNavy : c.ink,
                                          ),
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
            Divider(
              color: c.isDark
                  ? c.lineOnDark
                  : SjbSaffronHeaderTokens.sidebarBorder,
              height: 1,
            ),
            Padding(
              padding: EdgeInsets.all(s.xs),
              child: AppIconButton(
                icon: widget.collapsed
                    ? AppIcons.chevronRight
                    : AppIcons.chevronLeft,
                tooltip:
                    widget.collapsed ? 'Expand sidebar' : 'Collapse sidebar',
                color: c.isDark ? c.onNavyMuted : c.inkMuted,
                onPressed: widget.onToggleCollapse,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsibleStaffHeader extends StatelessWidget {
  const _CollapsibleStaffHeader({
    required this.collapseListenable,
    required this.child,
  });

  final Animation<double> collapseListenable;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final disableBlur = context.motionPrefs.disableHeaderScale;
    return AnimatedBuilder(
      animation: collapseListenable,
      builder: (context, builtChild) {
        final t = collapseListenable.value.clamp(0.0, 1.0);
        if (t <= 0.001) return builtChild!;
        final opacity = (1.0 - t * 1.45).clamp(0.0, 1.0);
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: (1.0 - t).clamp(0.0, 1.0),
            child: IgnorePointer(
              ignoring: t > 0.85,
              child: ExcludeSemantics(
                excluding: t > 0.85,
                child: FractionalTranslation(
                  translation: Offset(0, -0.35 * t),
                  child: Opacity(
                    opacity: opacity,
                    child: (!disableBlur && t > 0.05)
                        ? Stack(
                            children: [
                              builtChild!,
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ClipRect(
                                    child: BackdropFilter(
                                      filter: ImageFilter.blur(
                                        sigmaX: 10 * t,
                                        sigmaY: 10 * t,
                                      ),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : builtChild!,
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: child,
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
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final totalHeight = textScale > 1.25 ? 92.0 : 80.0;
    final rowHeight = totalHeight - s.xxs - (s.xxs + 4);

    return SizedBox(
      height: totalHeight,
      child: SjbSaffronHeaderBand(
        showLeftSeamDivider: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(s.lg, s.xxs, s.lg, s.xxs + 4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 1100;
              final compactQuickJump = constraints.maxWidth < 820;
              return Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.34,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SjbHeritageLogosRow(logoSize: rowHeight),
                    ),
                  ),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: SizedBox(
                      height: rowHeight,
                      child: const SjbHeritageTitleLockup(),
                    ),
                  ),
                  SizedBox(width: s.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.44,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onCommandPaletteTap != null) ...[
                            Tooltip(
                              message: 'Quick jump (Ctrl+K)',
                              child: InkWell(
                                onTap: onCommandPaletteTap,
                                borderRadius: r.smBorder,
                                child: Container(
                                  height: 36,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: s.sm,
                                  ),
                                  decoration: SjbSaffronHeaderTokens
                                      .navyChipDecoration(r.smBorder),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const AppIcon(
                                        AppIcons.search,
                                        size: 15,
                                        color: SjbSaffronHeaderTokens
                                            .chipIconAccent,
                                      ),
                                      if (!compactQuickJump) ...[
                                        if (!narrow) ...[
                                          SizedBox(width: s.xs),
                                          Text(
                                            'Quick jump...',
                                            style: t.caption.withColor(
                                              SjbSaffronHeaderTokens.inkMuted,
                                            ),
                                          ),
                                          SizedBox(width: s.sm),
                                        ] else
                                          SizedBox(width: s.xs),
                                        Text(
                                          '⌘K',
                                          style: t.caption.semibold.withColor(
                                            SjbSaffronHeaderTokens.brandSaffron,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: s.xs),
                          ],
                          if (roleBadge != null) ...[
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: s.sm,
                                vertical: s.xxs,
                              ),
                              decoration: SjbSaffronHeaderTokens
                                  .navyChipDecoration(r.fullBorder),
                              child: Text(
                                roleBadge!,
                                style: t.caption.semibold.withColor(
                                  SjbSaffronHeaderTokens.brandSaffron,
                                ),
                              ),
                            ),
                            SizedBox(width: s.xs),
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
        ),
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
              style: (selected
                      ? context.text.caption.semibold
                      : context.text.caption)
                  .withColor(fg),
            ),
          ],
        ),
      ),
    );
  }
}
