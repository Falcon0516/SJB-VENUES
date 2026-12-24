import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/approvals_mobile/presentation/mobile_companion_screen.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_totp_dialog.dart';
import 'package:staff_console/features/calendar/presentation/calendar_controller.dart';
import 'package:staff_console/features/dashboard/presentation/dashboard_controller.dart';
import 'package:staff_console/features/payments_read/presentation/payments_controller.dart';
import 'package:staff_console/features/reports_executive/presentation/reports_providers.dart';
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_navigation.dart';
import 'package:staff_console/features/shell/presentation/staff_realtime_controller.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

final staffShowKannadaProvider = StateProvider<bool>((ref) => false);

/// Role-adaptive Staff Console shell (§1):
/// - Sidebar navigation gated per role & permissions
/// - Ctrl+K / Cmd+K Command Palette (routes, queued requests, venues)
/// - Live SSE status pill & OfflineBanner
/// - Notification bell with unread badge and slide-down tray
/// - Avatar menu (profile, change password, 2FA, theme toggle, reduce motion, sign out)
class StaffConsoleShell extends ConsumerWidget {
  const StaffConsoleShell({
    required this.currentLocation,
    required this.onNavigate,
    required this.child,
    this.onOpenRequest,
    this.onSignedOut,
    super.key,
  });

  final String currentLocation;
  final ValueChanged<String> onNavigate;
  final ValueChanged<String>? onOpenRequest;
  final VoidCallback? onSignedOut;
  final Widget child;

  void _openCommandPalette(BuildContext context, WidgetRef ref) {
    final auth = ref.read(authControllerProvider);
    final entries = visibleStaffNavEntries(auth.staffMe);
    final queue = ref.read(requestsQueueProvider).valueOrNull ?? const [];
    final items = <CommandPaletteItem>[
      for (final nav in entries)
        CommandPaletteItem(
          title: nav.label,
          category: nav.group,
          subtitle: nav.route,
          icon: nav.icon,
          onSelected: () => onNavigate(nav.route),
        ),
      if (auth.hasPermission(PermissionCode.bookingsView)) ...[
        CommandPaletteItem(
          title: 'Principal AI Advisor',
          category: 'Workspace',
          subtitle: '/assistant',
          icon: AppIcons.customise,
          onSelected: () => onNavigate('/assistant'),
        ),
        CommandPaletteItem(
          title: 'Mobile quick view',
          category: 'Workspace',
          subtitle: StaffConsoleRoutes.mobile,
          icon: AppIcons.mobile,
          onSelected: () => onNavigate(StaffConsoleRoutes.mobile),
        ),
        for (final req in queue.take(8))
          CommandPaletteItem(
            title: '${req.referenceCode} — ${req.eventName}',
            category: 'Booking request',
            subtitle: '${req.venueName} · ${req.organisationName}',
            icon: AppIcons.inbox,
            onSelected: () {
              if (onOpenRequest != null) {
                onOpenRequest!(req.id);
              } else {
                onNavigate(StaffConsoleRoutes.requestDetail(req.id));
              }
            },
          ),
      ],
    ];
    CommandPalette.show(context, items: items);
  }

  Future<void> _handleSignOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authControllerProvider.notifier).logout();
    if (!context.mounted) return;
    if (onSignedOut != null) {
      onSignedOut!();
    } else {
      onNavigate(StaffConsoleRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final staffMe = auth.staffMe;
    final entries = visibleStaffNavEntries(staffMe);
    final queue = ref.watch(requestsQueueProvider).valueOrNull ?? const [];
    final pendingCount = queue.where((b) => b.needsDecision).length;
    final realtime = ref.watch(staffRealtimeControllerProvider);
    final notifications =
        ref.watch(staffNotificationsProvider).valueOrNull ?? const [];
    final unreadCount = notifications.where((n) => !n.isRead).length;

    final destinations = [
      for (final entry in entries)
        AdaptiveNavDestination(
          icon: entry.icon,
          label: entry.label,
          group: entry.group,
          badgeCount:
              entry.route == StaffConsoleRoutes.requests ? pendingCount : 0,
        ),
    ];

    final selectedIndex = selectedNavIndexForPath(entries, currentLocation);
    final isOffline = realtime.connection == RealtimeConnectionState.offline;
    final showKannada = ref.watch(staffShowKannadaProvider);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _openCommandPalette(context, ref),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _openCommandPalette(context, ref),
      },
      child: Focus(
        autofocus: true,
        child: _StaffAutoRefreshHost(
          currentLocation: currentLocation,
          child: AdaptiveScaffold(
            mode: AdaptiveNavigationMode.staff,
            destinations: destinations,
            selectedIndex: selectedIndex,
            onDestinationSelected: (idx) {
              if (idx >= 0 && idx < entries.length) {
                onNavigate(entries[idx].route);
              }
            },
            staffRoleBadge: staffRoleDisplayLabel(staffMe),
            userDisplayName: staffMe?.user.name,
            userRoleLabel: staffRoleDisplayLabel(staffMe),
            onAccountTap: () => _StaffAccountDialog.show(
              context,
              staffMe: staffMe,
              onSignedOut: () {
                if (onSignedOut != null) {
                  onSignedOut!();
                } else {
                  onNavigate(StaffConsoleRoutes.login);
                }
              },
            ),
            onSignOut: () => _handleSignOut(context, ref),
            onHeritageTap: () => HeritageSheet.show(
              context,
              showKannada: showKannada,
            ),
            onCommandPaletteTap: () => _openCommandPalette(context, ref),
            banner: isOffline
                ? OfflineBanner(
                    message:
                        'Realtime connection offline. Showing cached data until connectivity returns.',
                    onRetry: () => ref
                        .read(staffRealtimeControllerProvider.notifier)
                        .reconnect(),
                  )
                : null,
            topActions: [
              _RealtimeStatusChip(
                status: realtime,
                onReconnect: () => ref
                    .read(staffRealtimeControllerProvider.notifier)
                    .reconnect(),
              ),
              if (auth.hasPermission(PermissionCode.bookingsView)) ...[
                SizedBox(width: context.space.xs),
                _AiAdvisorChip(
                  compact: context.isCompact ||
                      MediaQuery.sizeOf(context).width < 1380,
                  onPressed: () => onNavigate('/assistant'),
                ),
              ],
              SizedBox(width: context.space.xs),
              _NotificationBellButton(
                unreadCount: unreadCount,
                onPressed: () => _NotificationDrawerDialog.show(
                  context,
                  onOpenRequest: (id) {
                    if (onOpenRequest != null) {
                      onOpenRequest!(id);
                    } else {
                      onNavigate(StaffConsoleRoutes.requestDetail(id));
                    }
                  },
                  onOpenNotifications: auth.hasPermission(
                    PermissionCode.notificationsEdit,
                  )
                      ? () => onNavigate('/notifications?section=broadcast')
                      : (auth.hasPermission(PermissionCode.bookingsView)
                          ? () => onNavigate(
                                '${StaffConsoleRoutes.mobile}?tab=alerts',
                              )
                          : null),
                ),
              ),
              SizedBox(width: context.space.xs),
              _StaffAvatarMenuButton(
                staffMe: staffMe,
                onSignedOut: () {
                  if (onSignedOut != null) {
                    onSignedOut!();
                  } else {
                    onNavigate(StaffConsoleRoutes.login);
                  }
                },
              ),
              if (context.isCompact) ...[
                SizedBox(width: context.space.xxs),
                AppIconButton(
                  key: const ValueKey('staff-compact-sign-out'),
                  icon: AppIcons.logout,
                  tooltip: 'Sign out',
                  color: context.colors.dangerInk,
                  onPressed: () => _handleSignOut(context, ref),
                ),
              ],
            ],
            body: _ShellScrollProgressWrapper(child: child),
          ),
        ),
      ),
    );
  }
}

class _StaffAutoRefreshHost extends ConsumerStatefulWidget {
  const _StaffAutoRefreshHost({
    required this.currentLocation,
    required this.child,
  });

  final String currentLocation;
  final Widget child;

  @override
  ConsumerState<_StaffAutoRefreshHost> createState() =>
      _StaffAutoRefreshHostState();
}

class _StaffAutoRefreshHostState extends ConsumerState<_StaffAutoRefreshHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_isForeground == active) return;
    _isForeground = active;
    if (active) {
      _refreshVisibleRoute();
    }
  }

  void _scheduleTimer() {
    _timer?.cancel();
    final interval = ref.read(staffAutoRefreshIntervalProvider);
    if (interval == null || interval <= Duration.zero) return;
    _timer = Timer.periodic(interval, (_) => _refreshVisibleRoute());
  }

  void _refreshVisibleRoute() {
    if (!mounted || !_isForeground) return;
    final auth = ref.read(authControllerProvider);
    if (!auth.isStaff) return;
    final realtime = ref.read(staffRealtimeControllerProvider);
    if (realtime.connection == RealtimeConnectionState.offline) return;

    ref
      ..invalidate(requestsQueueProvider)
      ..invalidate(staffNotificationsProvider);

    final loc = widget.currentLocation.split('?').first;
    if (loc.startsWith(StaffConsoleRoutes.home)) {
      ref.invalidate(staffDashboardProvider);
    } else if (loc.startsWith('${StaffConsoleRoutes.requests}/')) {
      final id = loc.substring('${StaffConsoleRoutes.requests}/'.length);
      if (id.isNotEmpty) {
        ref.invalidate(requestDetailProvider(id));
      }
    } else if (loc.startsWith(StaffConsoleRoutes.calendar)) {
      ref.invalidate(staffCalendarProvider);
    } else if (loc.startsWith(StaffConsoleRoutes.payments)) {
      ref
        ..invalidate(paymentsTransactionsProvider)
        ..invalidate(paymentsDepositsProvider)
        ..invalidate(paymentsInvoicesProvider)
        ..invalidate(paymentsReconciliationProvider);
    } else if (loc.startsWith(StaffConsoleRoutes.reports)) {
      ref
        ..invalidate(executiveOverviewProvider)
        ..invalidate(operationalReportProvider);
    } else if (loc.startsWith(StaffConsoleRoutes.roles)) {
      ref.invalidate(rolesMatrixProvider);
    } else if (loc.startsWith(StaffConsoleRoutes.audit)) {
      ref.invalidate(auditLogsProvider);
    } else if (loc.startsWith(StaffConsoleRoutes.setup)) {
      ref
        ..invalidate(escalationRulesProvider)
        ..invalidate(superAdminPoliciesProvider)
        ..invalidate(cancellationPolicyProvider)
        ..invalidate(depositPolicyProvider)
        ..invalidate(taxSettingsProvider)
        ..invalidate(invoiceTemplatesProvider)
        ..invalidate(integrationsStatusProvider)
        ..invalidate(aiWeightsConfigProvider)
        ..invalidate(featureFlagsProvider)
        ..invalidate(systemStatusProvider);
    } else if (loc.startsWith(StaffConsoleRoutes.venues) ||
        loc.startsWith(StaffConsoleRoutes.content) ||
        loc.startsWith(StaffConsoleRoutes.pricing) ||
        loc.startsWith(StaffConsoleRoutes.users) ||
        loc.startsWith(StaffConsoleRoutes.priority) ||
        loc.startsWith('/notifications') ||
        loc.startsWith('/admin')) {
      ref
        ..invalidate(adminVenuesProvider)
        ..invalidate(adminApprovalPoliciesProvider)
        ..invalidate(adminFacilitiesProvider)
        ..invalidate(adminAddonsProvider)
        ..invalidate(adminRateCardsProvider)
        ..invalidate(adminPricingRulesProvider)
        ..invalidate(adminBookingRulesProvider)
        ..invalidate(adminBlackoutsProvider)
        ..invalidate(adminCmsBlocksProvider)
        ..invalidate(adminFormDraftProvider)
        ..invalidate(adminNotificationTemplatesProvider)
        ..invalidate(adminContactConfigProvider)
        ..invalidate(adminBrandingProvider)
        ..invalidate(adminUsersProvider)
        ..invalidate(adminBroadcastsProvider)
        ..invalidate(adminSmsQueueStatusProvider)
        ..invalidate(adminHodDirectoryProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen<Duration?>(staffAutoRefreshIntervalProvider, (prev, next) {
        if (prev != next) _scheduleTimer();
      })
      ..listen<int>(
        staffRealtimeControllerProvider.select((s) => s.eventCount),
        (prev, next) {
          if (prev != null && next > prev) {
            _refreshVisibleRoute();
          }
        },
      );
    return widget.child;
  }
}

class _AiAdvisorChip extends StatelessWidget {
  const _AiAdvisorChip({
    required this.compact,
    required this.onPressed,
  });

  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final r = context.radii;
    final t = context.text;
    final s = context.space;

    return Tooltip(
      message: 'Principal AI Advisor',
      child: InkWell(
        key: const ValueKey('staff-ai-advisor-btn'),
        onTap: onPressed,
        borderRadius: r.fullBorder,
        child: Container(
          height: 32,
          padding: EdgeInsets.symmetric(horizontal: compact ? s.xs : s.sm),
          decoration: SjbSaffronHeaderTokens.navyChipDecoration(r.fullBorder),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppIcon(
                AppIcons.customise,
                size: 14,
                color: SjbSaffronHeaderTokens.chipIconAccent,
              ),
              if (!compact) ...[
                SizedBox(width: s.xxs),
                Text(
                  'AI Advisor',
                  style: t.caption.semibold.withColor(
                    SjbSaffronHeaderTokens.chipForeground,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RealtimeStatusChip extends StatelessWidget {
  const _RealtimeStatusChip({
    required this.status,
    required this.onReconnect,
  });

  final StaffRealtimeStatus status;
  final VoidCallback onReconnect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final r = context.radii;
    final (label, dotColor) = switch (status.connection) {
      RealtimeConnectionState.connected => ('Live', c.success),
      RealtimeConnectionState.reconnecting => ('Reconnecting', c.warning),
      RealtimeConnectionState.offline => ('Offline', c.danger),
    };

    return Tooltip(
      message: status.lastEvent != null
          ? 'Last update: ${status.lastEvent!.summary}'
          : 'Realtime event stream',
      child: InkWell(
        onTap: onReconnect,
        borderRadius: r.fullBorder,
        child: Container(
          height: 32,
          padding: EdgeInsets.symmetric(horizontal: context.space.sm),
          decoration: SjbSaffronHeaderTokens.navyChipDecoration(r.fullBorder),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: context.space.xs),
              Text(
                label,
                style: t.caption.semibold.withColor(
                  SjbSaffronHeaderTokens.chipForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationBellButton extends StatelessWidget {
  const _NotificationBellButton({
    required this.unreadCount,
    required this.onPressed,
  });

  final int unreadCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final r = context.radii;

    return Tooltip(
      message: 'Notifications',
      child: DecoratedBox(
        decoration: SjbSaffronHeaderTokens.navyChipDecoration(r.fullBorder),
        child: InkWell(
          onTap: onPressed,
          borderRadius: r.fullBorder,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                AppIcon(
                  AppIcons.bell,
                  size: 18,
                  color: SjbSaffronHeaderTokens.chipIconAccent,
                  semanticLabel: 'Notifications ($unreadCount unread)',
                ),
                if (unreadCount > 0)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: SjbSaffronHeaderTokens.brandSaffronAccent,
                        borderRadius: r.fullBorder,
                        border: Border.all(
                          color: SjbSaffronHeaderTokens.cream,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        unreadCount > 99 ? '99+' : '$unreadCount',
                        style: t.caption.semibold.withColor(
                          SjbSaffronHeaderTokens.cream,
                        ).copyWith(fontSize: 10, height: 1.1),
                      ),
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

class _NotificationDrawerDialog extends ConsumerWidget {
  const _NotificationDrawerDialog({
    required this.onOpenRequest,
    this.onOpenNotifications,
  });

  final ValueChanged<String> onOpenRequest;
  final VoidCallback? onOpenNotifications;

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<String> onOpenRequest,
    VoidCallback? onOpenNotifications,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _NotificationDrawerDialog(
        onOpenRequest: onOpenRequest,
        onOpenNotifications: onOpenNotifications,
      ),
    );
  }

  static String _sanitizeNotificationBody(String raw, String fallbackTitle) {
    if (!raw.contains('{')) return raw;
    // Legacy rows occasionally stored unrendered `{placeholder}` templates.
    final cleaned = raw
        .replaceAll(RegExp(r'\s*\(\{[a-zA-Z0-9_]+\}\)'), '')
        .replaceAll(RegExp(r'Schedule:\s*\{[a-zA-Z0-9_]+\}\.?'), '')
        .replaceAll(RegExp(r'Hello\s+\{[a-zA-Z0-9_]+\},\s*'), '')
        .replaceAll(RegExp(r'\{[a-zA-Z0-9_]+\}'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (cleaned.isEmpty ||
        cleaned.toLowerCase().startsWith('update regarding:')) {
      return '$fallbackTitle — open the booking request for full venue and schedule details.';
    }
    return cleaned;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final notificationsAsync = ref.watch(staffNotificationsProvider);
    final viewportH = MediaQuery.sizeOf(context).height;
    final listMaxHeight = (viewportH * 0.44).clamp(160.0, 360.0);

    return AppDialog(
      icon: AppIcons.bell,
      title: 'Notifications',
      body: SizedBox(
        width: 460,
        child: notificationsAsync.when(
          loading: () => const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSkeletonLine(height: 18),
              SizedBox(height: 12),
              AppSkeletonLine(height: 18),
            ],
          ),
          error: (err, _) => ErrorStateView(
            failure: err is AppFailure ? err : null,
            message: 'Unable to load notifications.',
            onRetry: () => ref.invalidate(staffNotificationsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyStateView(
                title: 'All clear',
                message: 'No new alerts or decision notifications.',
                icon: AppIcons.bell,
              );
            }
            final unread = items.where((n) => !n.isRead).length;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: StatusPill(
                        label: '$unread unread · ${items.length} total',
                        tone: unread > 0 ? StatusTone.brass : StatusTone.neutral,
                        icon: AppIcons.bell,
                      ),
                    ),
                    const Spacer(),
                    AppIconButton(
                      icon: AppIcons.refresh,
                      tooltip: 'Refresh notifications',
                      onPressed: () => ref
                          .read(staffNotificationsProvider.notifier)
                          .refresh(),
                    ),
                  ],
                ),
                SizedBox(height: s.xs),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: listMaxHeight),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => SizedBox(height: s.xs),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final cleanBody = _sanitizeNotificationBody(
                          item.body,
                          item.title,
                        );
                        return InkWell(
                          onTap: () {
                            ref
                                .read(staffNotificationsProvider.notifier)
                                .markRead(item.id);
                            if (item.bookingId != null) {
                              Navigator.of(context).pop();
                              onOpenRequest(item.bookingId!);
                            }
                          },
                          borderRadius: context.radii.smBorder,
                          child: Container(
                            padding: EdgeInsets.all(s.sm),
                            decoration: BoxDecoration(
                              color: item.isRead ? c.surface : c.brass100,
                              borderRadius: context.radii.smBorder,
                              border: Border.all(color: c.line),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: t.body.semibold,
                                      ),
                                    ),
                                    if (!item.isRead) ...[
                                      SizedBox(width: s.xs),
                                      const StatusPill(
                                        label: 'Unread',
                                        tone: StatusTone.brass,
                                      ),
                                    ],
                                  ],
                                ),
                                SizedBox(height: s.xxs),
                                Text(
                                  cleanBody,
                                  style: t.caption.withColor(c.inkMuted),
                                ),
                                SizedBox(height: s.xxs),
                                Text(
                                  formatRelativeTime(item.createdAtUtc),
                                  style: t.caption.withColor(c.inkMuted),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        AppTextButton(
          label: 'Mark all read',
          onPressed: () =>
              ref.read(staffNotificationsProvider.notifier).markAllRead(),
        ),
        if (onOpenNotifications != null)
          AppSecondaryButton(
            label: 'Open Notifications',
            leadingIcon: AppIcons.bell,
            onPressed: () {
              Navigator.of(context).pop();
              onOpenNotifications!();
            },
          ),
        AppPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _StaffAvatarMenuButton extends ConsumerWidget {
  const _StaffAvatarMenuButton({
    required this.staffMe,
    required this.onSignedOut,
  });

  final StaffMeDto? staffMe;
  final VoidCallback onSignedOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.text;
    final r = context.radii;
    final name = staffMe?.user.name ?? 'Staff';
    final cleanedParts = name
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .map((String p) => p.replaceAll(RegExp('[^A-Za-z0-9]'), ''))
        .where((String p) => p.isNotEmpty)
        .toList();
    final initials = cleanedParts.isEmpty
        ? 'S'
        : (cleanedParts.length == 1
            ? cleanedParts.first.substring(0, cleanedParts.first.length >= 2 ? 2 : 1)
            : '${cleanedParts.first[0]}${cleanedParts.last[0]}')
            .toUpperCase();
    final showName = MediaQuery.sizeOf(context).width >= 1520;

    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Staff profile and settings menu ($name)',
      child: Tooltip(
        message: name,
        child: InkWell(
          key: const ValueKey('staff-avatar-menu'),
          onTap: () => _StaffAccountDialog.show(
            context,
            staffMe: staffMe,
            onSignedOut: onSignedOut,
          ),
          borderRadius: r.fullBorder,
          child: Container(
            height: 36,
            constraints: const BoxConstraints(minWidth: 36),
            padding: EdgeInsets.symmetric(
              horizontal: showName ? context.space.sm : context.space.xs,
            ),
            decoration: SjbSaffronHeaderTokens.navyChipDecoration(r.fullBorder),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 164),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    initials,
                    style: t.caption.semibold.withColor(
                      SjbSaffronHeaderTokens.brandSaffron,
                    ),
                  ),
                  if (showName) ...[
                    SizedBox(width: context.space.xs),
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.caption.semibold.withColor(
                          SjbSaffronHeaderTokens.chipForeground,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StaffAccountDialog extends ConsumerWidget {
  const _StaffAccountDialog({
    required this.staffMe,
    required this.onSignedOut,
  });

  final StaffMeDto? staffMe;
  final VoidCallback onSignedOut;

  static Future<void> show(
    BuildContext context, {
    required StaffMeDto? staffMe,
    required VoidCallback onSignedOut,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _StaffAccountDialog(
        staffMe: staffMe,
        onSignedOut: onSignedOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.text;
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final themeMode = ref.watch(staffThemeModeProvider);
    final motionPrefs = ref.watch(staffMotionPreferencesProvider);

    final assignedCount = staffMe?.assignedVenueIds?.length;
    final scopeText = assignedCount == null || assignedCount == 0
        ? 'All 6 institutional venues'
        : '$assignedCount assigned venue(s)';
    final apiConfig = ref.watch(apiConfigProvider);
    final serverIndicator = apiConfig.useFakeApi
        ? 'FakeApi (offline demo mode)'
        : apiConfig.baseUrl;

    return AppDialog(
      icon: AppIcons.profile,
      title: staffMe?.user.name ?? 'Staff profile',
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.all(s.md),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: r.mdBorder,
                border: Border.all(color: c.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusPill(
                    label: staffRoleDisplayLabel(staffMe),
                    tone: StatusTone.brass,
                  ),
                  SizedBox(height: s.xs),
                  Text(staffMe?.user.email ?? '', style: t.body),
                  Text(
                    'Scope: $scopeText',
                    style: t.caption.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.xxs),
                  Row(
                    children: [
                      AppIcon(
                        apiConfig.useFakeApi
                            ? AppIcons.offline
                            : AppIcons.shieldCheck,
                        size: 14,
                        color: apiConfig.useFakeApi ? c.inkMuted : c.successInk,
                      ),
                      SizedBox(width: s.xxs),
                      Expanded(
                        child: Text(
                          'Server: $serverIndicator',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.caption.withColor(c.inkMuted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: s.md),
            ToggleWithDescription(
              title: 'Dark surface theme',
              description:
                  'Switch between Warm Ivory and Deep Midnight console.',
              value: themeMode == ThemeMode.dark,
              onChanged: (dark) {
                ref.read(staffThemeModeProvider.notifier).state =
                    dark ? ThemeMode.dark : ThemeMode.light;
              },
            ),
            SizedBox(height: s.sm),
            ToggleWithDescription(
              title: 'Reduce motion',
              description:
                  'Crossfade transitions only without parallax or drift.',
              value: motionPrefs.reduceMotion,
              onChanged: (reduce) {
                ref.read(staffMotionPreferencesProvider.notifier).state =
                    MotionPreferences(reduceMotion: reduce);
              },
            ),
            SizedBox(height: s.sm),
            ToggleWithDescription(
              title: 'Kannada heritage preview (ಕನ್ನಡ)',
              description:
                  'Show Kannada titles in the Heritage Banner and Lineage sheet.',
              value: ref.watch(staffShowKannadaProvider),
              onChanged: (v) {
                ref.read(staffShowKannadaProvider.notifier).state = v;
              },
            ),
            SizedBox(height: s.md),
            Wrap(
              spacing: s.sm,
              runSpacing: s.sm,
              children: [
                AppSecondaryButton(
                  label: 'Two-factor auth',
                  leadingIcon: AppIcons.shieldCheck,
                  onPressed: () {
                    Navigator.of(context).pop();
                    StaffTotpDialog.show(context);
                  },
                ),
                AppTextButton(
                  label: 'Change password',
                  leadingIcon: AppIcons.lock,
                  onPressed: () async {
                    final email = staffMe?.user.email ?? '';
                    if (email.isEmpty) return;
                    final res = await ref
                        .read(staffConsoleRepositoryProvider)
                        .requestPasswordReset(email);
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                    res.fold(
                      ok: (_) => AppToast.show(
                        context,
                        message: 'Password reset instructions sent to $email.',
                      ),
                      err: (e) => AppToast.show(
                        context,
                        message: e.message,
                        tone: AppToastTone.danger,
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        AppDestructiveButton(
          label: 'Sign out',
          leadingIcon: AppIcons.logout,
          filled: true,
          onPressed: () async {
            await ref.read(authControllerProvider.notifier).logout();
            if (!context.mounted) return;
            Navigator.of(context).pop();
            onSignedOut();
          },
        ),
        AppSecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Top 2 px Saffron scroll-progress indicator listening to descendant vertical
/// scroll views in the Staff Console shell (M14).
class _ShellScrollProgressWrapper extends StatefulWidget {
  const _ShellScrollProgressWrapper({required this.child});

  final Widget child;

  @override
  State<_ShellScrollProgressWrapper> createState() =>
      _ShellScrollProgressWrapperState();
}

class _ShellScrollProgressWrapperState
    extends State<_ShellScrollProgressWrapper> {
  final ValueNotifier<double> _progress = ValueNotifier<double>(0);

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.vertical &&
            notification.depth == 0) {
          final max = notification.metrics.maxScrollExtent;
          final next = max <= 0
              ? 0.0
              : (notification.metrics.pixels / max).clamp(0.0, 1.0);
          if ((next - _progress.value).abs() > 0.005) {
            _progress.value = next;
          }
        }
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: SizedBox(
                  height: 2,
                  child: ValueListenableBuilder<double>(
                    valueListenable: _progress,
                    builder: (context, value, _) {
                      if (value <= 0.001) return const SizedBox.shrink();
                      return FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: value,
                        child: const DecoratedBox(
                          decoration:
                              BoxDecoration(gradient: AppColors.gradKesari),
                        ),
                      );
                    },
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
