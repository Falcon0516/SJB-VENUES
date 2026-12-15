import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/features/admin/presentation/screens/admin_hub_screen.dart';
import 'package:staff_console/features/ai_assistant/principal_ai_screen.dart';
import 'package:staff_console/features/approvals_mobile/presentation/mobile_companion_screen.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_login_screen.dart';
import 'package:staff_console/features/calendar/presentation/master_calendar_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/payments_read/presentation/payments_overview_screen.dart';
import 'package:staff_console/features/reports_executive/presentation/screens/priority_reservation_screen.dart';
import 'package:staff_console/features/reports_executive/presentation/screens/reports_executive_screen.dart';
import 'package:staff_console/features/requests/presentation/request_decision_screen.dart';
import 'package:staff_console/features/requests/presentation/request_queue_screen.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_navigation.dart';
import 'package:staff_console/features/shell/presentation/staff_realtime_controller.dart';
import 'package:staff_console/features/shell/presentation/staff_shell.dart';
import 'package:staff_console/features/super_admin/presentation/screens/setup_hub_screen.dart';

abstract final class _AdminPermissions {
  static const List<String> venues = [
    PermissionCode.venuesEdit,
    PermissionCode.venuesBookingMode,
    PermissionCode.catalogEdit,
  ];
  static const List<String> content = [
    PermissionCode.contentEdit,
    PermissionCode.formsEdit,
    PermissionCode.notificationsEdit,
    PermissionCode.contactEdit,
    PermissionCode.brandingEdit,
  ];
  static const List<String> users = [
    PermissionCode.usersView,
    PermissionCode.usersManage,
  ];
  static const List<String> anyAdmin = [
    ...venues,
    PermissionCode.pricingEdit,
    ...content,
    ...users,
  ];
  static const List<String> setup = [
    PermissionCode.configEscalation,
    PermissionCode.configApprovalWorkflows,
    PermissionCode.configCancellation,
    PermissionCode.configDeposit,
    PermissionCode.configTaxInvoice,
    PermissionCode.configIntegrations,
    PermissionCode.configAi,
    PermissionCode.configFlags,
    PermissionCode.rolesManage,
    PermissionCode.auditView,
  ];
}

final staffRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRefreshListenableProvider);

  return GoRouter(
    initialLocation: StaffConsoleRoutes.home,
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      if (loc == StaffConsoleRoutes.login) {
        if (auth.isStaff) {
          final fromRaw = state.uri.queryParameters['from'];
          final target = fromRaw == null ? null : Uri.decodeComponent(fromRaw);
          if (target != null &&
              target.startsWith('/') &&
              !target.startsWith(StaffConsoleRoutes.login) &&
              !target.startsWith(StaffConsoleRoutes.forbidden)) {
            return target;
          }
          return StaffConsoleRoutes.home;
        }
        return null;
      }
      if (loc == StaffConsoleRoutes.forbidden) {
        return null;
      }

      if (!auth.isStaff) {
        return AuthRouteGuards.requiresStaff(auth, state);
      }
      if (loc == '/') {
        return StaffConsoleRoutes.home;
      }
      if (loc.startsWith(StaffConsoleRoutes.requests) ||
          loc.startsWith(StaffConsoleRoutes.mobile) ||
          loc.startsWith('/assistant')) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.bookingsView,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.calendar)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          const [PermissionCode.bookingsView, PermissionCode.venuesView],
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.payments)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          const [
            PermissionCode.paymentsView,
            PermissionCode.depositsRelease,
            PermissionCode.invoicesView,
          ],
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.reports)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          const [
            PermissionCode.reportsView,
            PermissionCode.reportsExecutive,
          ],
        );
      }
      if (loc.startsWith('/priority')) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.priorityReserve,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.venues)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          _AdminPermissions.venues,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.content)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          _AdminPermissions.content,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.pricing)) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.pricingEdit,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.users)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          _AdminPermissions.users,
        );
      }
      if (loc.startsWith('/notifications')) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.notificationsEdit,
        );
      }
      if (loc.startsWith('/admin')) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          _AdminPermissions.anyAdmin,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.roles)) {
        return AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.rolesManage,
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.audit)) {
        final permRedirect = AuthRouteGuards.requiresPermission(
          auth,
          state,
          PermissionCode.auditView,
        );
        if (permRedirect != null) return permRedirect;
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          const [
            PermissionCode.rolesManage,
            PermissionCode.configEscalation,
          ],
        );
      }
      if (loc.startsWith(StaffConsoleRoutes.setup)) {
        return AuthRouteGuards.requiresAnyPermission(
          auth,
          state,
          _AdminPermissions.setup,
        );
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, __) => StaffConsoleRoutes.home,
      ),
      GoRoute(
        path: StaffConsoleRoutes.login,
        builder: (context, state) => StaffLoginScreen(
          sessionTimedOut: state.uri.queryParameters['timed_out'] == '1',
          onSignedIn: () {
            final fromRaw = state.uri.queryParameters['from'];
            final target =
                fromRaw == null ? null : Uri.decodeComponent(fromRaw);
            if (target != null &&
                target.startsWith('/') &&
                !target.startsWith(StaffConsoleRoutes.login) &&
                !target.startsWith(StaffConsoleRoutes.forbidden)) {
              context.go(target);
            } else {
              context.go(StaffConsoleRoutes.home);
            }
          },
        ),
      ),
      GoRoute(
        path: StaffConsoleRoutes.forbidden,
        builder: (context, state) => Scaffold(
          body: Center(
            child: ForbiddenStateView(
              onBack: () => context.go(StaffConsoleRoutes.home),
            ),
          ),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) => StaffConsoleShell(
          currentLocation: state.uri.path,
          onNavigate: (loc) => context.go(loc),
          onOpenRequest: (id) =>
              context.push(StaffConsoleRoutes.requestDetail(id)),
          onSignedOut: () => context.go(StaffConsoleRoutes.login),
          child: child,
        ),
        routes: [
          GoRoute(
            path: StaffConsoleRoutes.home,
            pageBuilder: (context, state) => NoTransitionPage(
              child: Consumer(
                builder: (context, ref, _) {
                  final realtime = ref.watch(staffRealtimeControllerProvider);
                  return StaffDashboardScreen(
                    isOffline:
                        realtime.connection == RealtimeConnectionState.offline,
                    onOpenRequest: (id) =>
                        context.push(StaffConsoleRoutes.requestDetail(id)),
                    onOpenQueue: () => context.go(StaffConsoleRoutes.requests),
                    onOpenCalendar: () =>
                        context.go(StaffConsoleRoutes.calendar),
                  );
                },
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.requests,
            pageBuilder: (context, state) => NoTransitionPage(
              child: Consumer(
                builder: (context, ref, _) {
                  final realtime = ref.watch(staffRealtimeControllerProvider);
                  final q = state.uri.queryParameters;
                  return RequestQueueScreen(
                    initialTriage: _parseQueueTriage(q['tab'] ?? q['triage']),
                    initialNeedsPrincipal: q['principal'] == '1' ||
                            q['needs_principal'] == '1'
                        ? true
                        : null,
                    initialSearch: q['q'],
                    isOffline:
                        realtime.connection == RealtimeConnectionState.offline,
                    onOpenRequest: (id) =>
                        context.push(StaffConsoleRoutes.requestDetail(id)),
                    onFilterUrlSync: (params) {
                      final nextUri = Uri(
                        path: StaffConsoleRoutes.requests,
                        queryParameters: params.isEmpty ? null : params,
                      );
                      if (nextUri.toString() != state.uri.toString()) {
                        context.replace(nextUri.toString());
                      }
                    },
                  );
                },
              ),
            ),
            routes: [
              GoRoute(
                path: ':id',
                pageBuilder: (context, state) {
                  final id = state.pathParameters['id']!;
                  return NoTransitionPage(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final realtime =
                            ref.watch(staffRealtimeControllerProvider);
                        return RequestDecisionScreen(
                          bookingId: id,
                          isOffline: realtime.connection ==
                              RealtimeConnectionState.offline,
                          onBack: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go(StaffConsoleRoutes.requests);
                            }
                          },
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: StaffConsoleRoutes.calendar,
            pageBuilder: (context, state) => NoTransitionPage(
              child: Consumer(
                builder: (context, ref, _) {
                  final realtime = ref.watch(staffRealtimeControllerProvider);
                  return MasterCalendarScreen(
                    isOffline:
                        realtime.connection == RealtimeConnectionState.offline,
                    onOpenBooking: (id) =>
                        context.push(StaffConsoleRoutes.requestDetail(id)),
                  );
                },
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.mobile,
            pageBuilder: (context, state) => NoTransitionPage(
              child: Consumer(
                builder: (context, ref, _) {
                  final realtime = ref.watch(staffRealtimeControllerProvider);
                  return MobileCompanionScreen(
                    initialTab:
                        _parseMobileTab(state.uri.queryParameters['tab']),
                    isOffline:
                        realtime.connection == RealtimeConnectionState.offline,
                    onOpenRequest: (id) =>
                        context.push(StaffConsoleRoutes.requestDetail(id)),
                  );
                },
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.payments,
            pageBuilder: (context, state) => NoTransitionPage(
              child: Consumer(
                builder: (context, ref, _) {
                  final auth = ref.watch(authControllerProvider);
                  final realtime = ref.watch(staffRealtimeControllerProvider);
                  return PaymentsOverviewScreen(
                    initialTab:
                        _parsePaymentsTab(state.uri.queryParameters['tab']),
                    isOffline:
                        realtime.connection == RealtimeConnectionState.offline,
                    onOpenBooking: auth.hasPermission(PermissionCode.bookingsView)
                        ? (id) =>
                            context.push(StaffConsoleRoutes.requestDetail(id))
                        : null,
                    onIssueRefund: (p) =>
                        showPaymentRefundDialog(context, ref, p),
                    onReleaseDeposit: (d) =>
                        showReleaseDepositDialog(context, ref, d),
                    onReissueInvoice: (inv) =>
                        showReissueInvoiceDialog(context, ref, inv),
                    onDownloadInvoicePdf: (inv) =>
                        downloadAndSaveInvoicePdf(context, ref, inv),
                    onBackHome: () => context.go(StaffConsoleRoutes.home),
                  );
                },
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.reports,
            pageBuilder: (context, state) => NoTransitionPage(
              child: ReportsExecutiveScreen(
                initialTabIndex:
                    int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
              ),
            ),
          ),
          GoRoute(
            path: '/priority',
            pageBuilder: (context, state) => NoTransitionPage(
              child: PriorityReservationScreen(
                onOpenBooking: (id) =>
                    context.push(StaffConsoleRoutes.requestDetail(id)),
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.venues,
            pageBuilder: (context, state) => NoTransitionPage(
              child: AdminHubScreen(
                onOpenAiWeights: () =>
                    context.go('${StaffConsoleRoutes.setup}?tab=ai'),
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.content,
            pageBuilder: (context, state) => NoTransitionPage(
              child: AdminHubScreen(
                initialSection: AdminSection.content,
                onOpenAiWeights: () =>
                    context.go('${StaffConsoleRoutes.setup}?tab=ai'),
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.pricing,
            pageBuilder: (context, state) => NoTransitionPage(
              child: AdminHubScreen(
                initialSection: AdminSection.pricing,
                onOpenAiWeights: () =>
                    context.go('${StaffConsoleRoutes.setup}?tab=ai'),
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.users,
            pageBuilder: (context, state) => NoTransitionPage(
              child: AdminHubScreen(
                initialSection: AdminSection.users,
                onOpenAiWeights: () =>
                    context.go('${StaffConsoleRoutes.setup}?tab=ai'),
              ),
            ),
          ),
          GoRoute(
            path: '/notifications',
            pageBuilder: (context, state) => NoTransitionPage(
              child: AdminHubScreen(
                initialSection: AdminSection.notifications,
                onOpenAiWeights: () =>
                    context.go('${StaffConsoleRoutes.setup}?tab=ai'),
              ),
            ),
          ),
          GoRoute(
            path: '/admin',
            pageBuilder: (context, state) => NoTransitionPage(
              child: AdminHubScreen(
                initialSection:
                    _parseAdminSection(state.uri.queryParameters['tab']),
                onOpenAiWeights: () =>
                    context.go('${StaffConsoleRoutes.setup}?tab=ai'),
              ),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.roles,
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SetupHubScreen(initialSection: SetupSection.roles),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.audit,
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SetupHubScreen(initialSection: SetupSection.auditLog),
            ),
          ),
          GoRoute(
            path: StaffConsoleRoutes.setup,
            pageBuilder: (context, state) => NoTransitionPage(
              child: SetupHubScreen(
                initialSection:
                    _parseSetupSection(state.uri.queryParameters['tab']),
              ),
            ),
          ),
          GoRoute(
            path: '/assistant',
            pageBuilder: (context, state) {
              final q = state.uri.queryParameters;
              return NoTransitionPage(
                child: PrincipalAiScreen(
                  initialQuery: q['q'],
                  initialScope: q['scope'],
                  bookingId: q['booking_id'],
                  userId: q['user_id'],
                  month: q['month'],
                  onNavigate: (route) => context.go(route),
                ),
              );
            },
          ),
        ],
      ),
    ],
  );
});

QueueTriageTab? _parseQueueTriage(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  for (final value in QueueTriageTab.values) {
    if (value.name == raw) return value;
  }
  return null;
}

MobileCompanionTab _parseMobileTab(String? raw) {
  return switch (raw) {
    'calendar' => MobileCompanionTab.calendar,
    'today' => MobileCompanionTab.today,
    'alerts' => MobileCompanionTab.alerts,
    _ => MobileCompanionTab.approvals,
  };
}

PaymentsOverviewTab _parsePaymentsTab(String? raw) {
  return switch (raw) {
    'pending' => PaymentsOverviewTab.pending,
    'deposits' => PaymentsOverviewTab.deposits,
    'invoices' => PaymentsOverviewTab.invoices,
    'reconciliation' => PaymentsOverviewTab.reconciliation,
    _ => PaymentsOverviewTab.transactions,
  };
}

AdminSection _parseAdminSection(String? raw) {
  return switch (raw) {
    'catalog' => AdminSection.catalog,
    'pricing' => AdminSection.pricing,
    'forms' => AdminSection.forms,
    'content' => AdminSection.content,
    'contact' => AdminSection.contact,
    'notifications' => AdminSection.notifications,
    'users' => AdminSection.users,
    'branding' => AdminSection.branding,
    _ => AdminSection.venues,
  };
}

SetupSection _parseSetupSection(String? raw) {
  return switch (raw) {
    'escalation' => SetupSection.escalation,
    'approval_flows' => SetupSection.approvalFlows,
    'cancellation' => SetupSection.cancellation,
    'deposit' => SetupSection.deposit,
    'roles' => SetupSection.roles,
    'integrations' => SetupSection.integrations,
    'ai' || 'ai_flags' => SetupSection.aiAndFlags,
    'notification_centre' ||
    'notification-centre' ||
    'notifications' ||
    'hod' =>
      SetupSection.notificationCentre,
    'audit' || 'audit_log' => SetupSection.auditLog,
    'system' => SetupSection.system,
    _ => SetupSection.invoiceAndTax,
  };
}
