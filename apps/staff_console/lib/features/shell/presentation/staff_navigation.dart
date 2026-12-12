import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';

abstract final class StaffConsoleRoutes {
  static const String login = '/login';
  static const String forbidden = '/forbidden';
  static const String home = '/home';
  static const String requests = '/requests';
  static const String calendar = '/calendar';
  static const String venues = '/venues';
  static const String content = '/content';
  static const String pricing = '/pricing';
  static const String payments = '/payments';
  static const String reports = '/reports';
  static const String priority = '/priority';
  static const String users = '/users';
  static const String roles = '/roles';
  static const String audit = '/audit';
  static const String setup = '/setup';
  static const String mobile = '/mobile';

  static String requestDetail(String id) => '$requests/$id';
}

@immutable
class StaffNavEntry {
  const StaffNavEntry({
    required this.route,
    required this.label,
    required this.group,
    required this.icon,
    required this.isVisible,
  });

  final String route;
  final String label;
  final String group;
  final AppIcons icon;
  final bool Function(StaffMeDto staffMe) isVisible;
}

final List<StaffNavEntry> allStaffNavEntries = [
  StaffNavEntry(
    route: StaffConsoleRoutes.home,
    label: 'Home',
    group: 'Operations',
    icon: AppIcons.home,
    isVisible: (_) => true,
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.requests,
    label: 'Requests',
    group: 'Operations',
    icon: AppIcons.inbox,
    isVisible: (me) => me.hasPermission(PermissionCode.bookingsView),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.calendar,
    label: 'Calendar',
    group: 'Operations',
    icon: AppIcons.calendar,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.bookingsView,
      PermissionCode.venuesView,
    ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.venues,
    label: 'Venues',
    group: 'Manage',
    icon: AppIcons.venueAdmin,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.venuesEdit,
      PermissionCode.venuesBookingMode,
      PermissionCode.catalogEdit,
    ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.content,
    label: 'Content',
    group: 'Manage',
    icon: AppIcons.contentAdmin,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.contentEdit,
      PermissionCode.formsEdit,
      PermissionCode.notificationsEdit,
      PermissionCode.contactEdit,
    ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.pricing,
    label: 'Pricing',
    group: 'Manage',
    icon: AppIcons.pricingAdmin,
    isVisible: (me) => me.hasPermission(PermissionCode.pricingEdit),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.payments,
    label: 'Payments',
    group: 'Insights',
    icon: AppIcons.paymentsAdmin,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.paymentsView,
      PermissionCode.depositsRelease,
      PermissionCode.invoicesView,
    ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.reports,
    label: 'Reports',
    group: 'Insights',
    icon: AppIcons.reports,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.reportsView,
      PermissionCode.reportsExecutive,
    ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.priority,
    label: 'Priority reserve',
    group: 'Operations',
    icon: AppIcons.shieldCheck,
    isVisible: (me) => me.hasPermission(PermissionCode.priorityReserve),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.users,
    label: 'Users',
    group: 'Admin',
    icon: AppIcons.usersAdmin,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.usersView,
      PermissionCode.usersManage,
    ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.roles,
    label: 'Roles',
    group: 'Admin',
    icon: AppIcons.roles,
    isVisible: (me) => me.hasPermission(PermissionCode.rolesManage),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.audit,
    label: 'Audit log',
    group: 'Admin',
    icon: AppIcons.audit,
    isVisible: (me) =>
        me.hasPermission(PermissionCode.auditView) &&
        me.hasAnyPermission(const [
          PermissionCode.rolesManage,
          PermissionCode.configEscalation,
        ]),
  ),
  StaffNavEntry(
    route: StaffConsoleRoutes.setup,
    label: 'Setup',
    group: 'Setup',
    icon: AppIcons.rules,
    isVisible: (me) => me.hasAnyPermission(const [
      PermissionCode.configEscalation,
      PermissionCode.configApprovalWorkflows,
      PermissionCode.configCancellation,
      PermissionCode.configDeposit,
      PermissionCode.configTaxInvoice,
      PermissionCode.configIntegrations,
      PermissionCode.configAi,
      PermissionCode.configFlags,
    ]),
  ),
];

/// Returns only the navigation items permitted for [staffMe].
/// - Principal sees Home, Requests, Calendar, Reports, Priority reserve.
/// - Finance sees ONLY Home, Payments, Reports.
/// - Venue Coordinator sees ONLY Home, Requests, Calendar.
/// - Administration sees Operations + Manage + Insights + Users.
/// - Super Admin sees all 13 navigation items.
List<StaffNavEntry> visibleStaffNavEntries(StaffMeDto? staffMe) {
  if (staffMe == null) return const [];
  return allStaffNavEntries
      .where((entry) => entry.isVisible(staffMe))
      .toList(growable: false);
}

int selectedNavIndexForPath(List<StaffNavEntry> entries, String location) {
  if (entries.isEmpty) return 0;
  for (var i = 0; i < entries.length; i++) {
    final route = entries[i].route;
    if (location == route || location.startsWith('$route/')) {
      return i;
    }
  }
  return 0;
}

String staffRoleDisplayLabel(StaffMeDto? staffMe) {
  if (staffMe == null || staffMe.roles.isEmpty) return 'Staff';
  final primary = StaffRoleName.fromWire(staffMe.roles.first);
  return switch (primary) {
    StaffRoleName.superAdmin => 'Super Admin',
    StaffRoleName.administration => 'Administration',
    StaffRoleName.principal => 'Principal',
    StaffRoleName.venueCoordinator => 'Venue Coordinator',
    StaffRoleName.finance => 'Finance',
  };
}
