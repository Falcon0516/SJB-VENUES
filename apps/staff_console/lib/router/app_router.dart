import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/l10n/app_localizations.dart';

class _StaffNavEntry {
  const _StaffNavEntry({
    required this.path,
    required this.destination,
    this.requiredPermission,
  });

  final String path;
  final AdaptiveNavDestination destination;
  final String? requiredPermission;
}

final staffRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRefreshListenableProvider);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      if (loc == '/login' || loc == '/forbidden') return null;

      if (!auth.isStaff) {
        return AuthRouteGuards.requiresStaff(auth, state);
      }
      if (loc.startsWith('/venues')) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.venuesEdit,
        );
      }
      if (loc.startsWith('/setup')) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.configEscalation,
        );
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const _StaffLoginPlaceholder(),
      ),
      GoRoute(
        path: '/forbidden',
        builder: (context, state) => Scaffold(
          body: Center(
            child: ForbiddenStateView(
              onBack: () => context.go('/home'),
            ),
          ),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final auth = ref.watch(authControllerProvider);
          final l10n = AppLocalizations.of(context);
          final entries = <_StaffNavEntry>[
            _StaffNavEntry(
              path: '/home',
              destination: AdaptiveNavDestination(
                icon: AppIcons.dashboard,
                label: l10n.navHome,
                group: 'Operations',
              ),
            ),
            _StaffNavEntry(
              path: '/requests',
              destination: AdaptiveNavDestination(
                icon: AppIcons.inbox,
                label: l10n.navRequests,
                group: 'Operations',
                badgeCount: 4,
              ),
              requiredPermission: PermissionCode.bookingsView,
            ),
            _StaffNavEntry(
              path: '/calendar',
              destination: AdaptiveNavDestination(
                icon: AppIcons.calendar,
                label: l10n.navCalendar,
                group: 'Operations',
              ),
              requiredPermission: PermissionCode.bookingsView,
            ),
            _StaffNavEntry(
              path: '/venues',
              destination: AdaptiveNavDestination(
                icon: AppIcons.venueAdmin,
                label: l10n.navVenues,
                group: 'Manage',
              ),
              requiredPermission: PermissionCode.venuesEdit,
            ),
            _StaffNavEntry(
              path: '/reports',
              destination: AdaptiveNavDestination(
                icon: AppIcons.reports,
                label: l10n.navReports,
                group: 'Insights',
              ),
              requiredPermission: PermissionCode.reportsView,
            ),
            _StaffNavEntry(
              path: '/setup',
              destination: AdaptiveNavDestination(
                icon: AppIcons.rules,
                label: l10n.navSetup,
                group: 'Admin',
              ),
              requiredPermission: PermissionCode.configEscalation,
            ),
          ].where(
            (e) =>
                e.requiredPermission == null ||
                auth.hasPermission(e.requiredPermission!),
          ).toList();

          final matched = state.matchedLocation;
          final idx = entries
              .indexWhere((e) => matched.startsWith(e.path))
              .clamp(0, entries.isEmpty ? 0 : entries.length - 1);

          return AdaptiveScaffold(
            mode: AdaptiveNavigationMode.staff,
            selectedIndex: idx,
            staffRoleBadge: auth.staffMe?.roles.join(', ').toUpperCase(),
            onDestinationSelected: (i) => context.go(entries[i].path),
            destinations: [for (final e in entries) e.destination],
            body: child,
          );
        },
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _StaffHomePlaceholder(),
            ),
          ),
          GoRoute(
            path: '/requests',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _StaffSectionPlaceholder(
                title: 'Requests queue',
                description:
                    'Plain-English approval desk wired to FakeApi & permission guards.',
              ),
            ),
          ),
          GoRoute(
            path: '/calendar',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _StaffSectionPlaceholder(
                title: 'Master campus calendar',
                description: 'Resource timeline and internal blocks.',
              ),
            ),
          ),
          GoRoute(
            path: '/reports',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _StaffSectionPlaceholder(
                title: 'Executive & utilisation reports',
                description: 'Venue utilisation, turnaround, and revenue charts.',
              ),
            ),
          ),
          GoRoute(
            path: '/venues',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _StaffSectionPlaceholder(
                title: 'Venues & booking mode',
                description: 'Per-venue instant booking toggle and media.',
              ),
            ),
          ),
          GoRoute(
            path: '/setup',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _StaffSectionPlaceholder(
                title: 'Governance setup',
                description:
                    'Escalation rules, approval policies, cancellation, deposit, and GST invoice designer.',
              ),
            ),
          ),
        ],
      ),
    ],
  );
});

class _StaffHomePlaceholder extends ConsumerWidget {
  const _StaffHomePlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    final dashboardFuture = ref.watch(staffRepositoryProvider).getDashboard();

    return FutureBuilder(
      future: dashboardFuture,
      builder: (context, snapshot) {
        final data = snapshot.data?.getOrNull;
        return ListView(
          padding: EdgeInsets.all(s.lg),
          children: [
            PageHeader(
              title: AppLocalizations.of(context).navHome,
              description: AppLocalizations.of(context).consoleSubtitle,
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const ResponsiveGrid(
                expandedColumns: 4,
                children: [
                  KpiTileSkeleton(),
                  KpiTileSkeleton(),
                  KpiTileSkeleton(),
                  KpiTileSkeleton(),
                ],
              )
            else if (data != null) ...[
              ResponsiveGrid(
                expandedColumns: 4,
                children: [
                  for (final kpi in data.kpis)
                    KpiTile(
                      label: kpi.label,
                      value: kpi.valueLabel,
                      deltaLabel: kpi.deltaLabel,
                      deltaPositive: kpi.deltaPositive,
                      sparklineValues: kpi.sparkline,
                    ),
                ],
              ),
              SizedBox(height: s.xl),
              OpenSection(
                title: 'Needs your decision',
                subtitle: data.executiveSummary,
                child: Column(
                  children: [
                    for (final req in data.pendingQueue) ...[
                      ApprovalCard(
                        summarySentence:
                            '${req.organisationName} requests ${req.venueName} for ${formatGuests(req.attendees)}.',
                        dateTimeLabel: formatDateTimeRangeIst(
                          req.startsAtUtc,
                          req.endsAtUtc,
                        ),
                        guestsLabel: formatGuests(req.attendees),
                        amountLabel: formatInrFromPaise(req.totalPayablePaise),
                        waitingLabel: formatRelativeTime(
                          req.createdAtUtc,
                          pastAsWaiting: true,
                        ),
                        needsPrincipal: req.needsPrincipal,
                        escalationReason: req.escalationReason,
                        onApprove: () async {
                          final ok = await ConfirmationSheet.show(
                            context,
                            title: 'Approve this request?',
                            consequenceText:
                                'The renter will be asked to pay ${formatInrFromPaise(req.totalPayablePaise)} within 24 hours.',
                            confirmLabel: 'Confirm approval',
                          );
                          if (ok && context.mounted) {
                            await ref.read(staffRepositoryProvider).decideBooking(
                                  bookingId: req.id,
                                  decision: ApprovalDecision.approve,
                                );
                            if (context.mounted) {
                              AppToast.show(
                                context,
                                message: 'Approved ${req.referenceCode}.',
                                tone: AppToastTone.success,
                              );
                            }
                          }
                        },
                        onRequestChanges: () {},
                        onReject: () {},
                      ),
                      SizedBox(height: s.md),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _StaffSectionPlaceholder extends StatelessWidget {
  const _StaffSectionPlaceholder({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(context.space.lg),
      children: [
        PageHeader(title: title, description: description),
        const LinenCard(
          child: EmptyStateView(
            title: 'Staff Console foundation wired',
            message:
                'RBAC entitlements, FakeApi, and design system layout are ready.',
            icon: AppIcons.shieldCheck,
          ),
        ),
      ],
    );
  }
}

class _StaffLoginPlaceholder extends ConsumerWidget {
  const _StaffLoginPlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: EdgeInsets.all(s.lg),
            child: LinenCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BrandWordmark(showMark: true),
                  SizedBox(height: s.lg),
                  Text('Staff Console', style: context.text.h1),
                  SizedBox(height: s.md),
                  AppPrimaryButton(
                    label: 'Sign in as Principal (Dev 2FA)',
                    expanded: true,
                    onPressed: () async {
                      final auth = ref.read(authControllerProvider.notifier);
                      await auth.signInStaff(
                        email: 'principal@sjbit.local',
                        password: 'demo-local-password',
                      );
                      await auth.verifyStaffTwoFactor('000000');
                      if (context.mounted) context.go('/home');
                    },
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
