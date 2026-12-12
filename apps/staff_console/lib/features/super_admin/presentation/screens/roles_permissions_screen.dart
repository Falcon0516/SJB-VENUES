import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Plain-Language Roles & Permission Matrix (prompt 14 §3.6).
class RolesPermissionsScreen extends ConsumerStatefulWidget {
  const RolesPermissionsScreen({super.key});

  @override
  ConsumerState<RolesPermissionsScreen> createState() =>
      _RolesPermissionsScreenState();
}

class _RolesPermissionsScreenState
    extends ConsumerState<RolesPermissionsScreen> {
  String? _previewRoleId;

  static const List<PermissionDescriptor> _descriptors = [
    PermissionDescriptor(
      code: PermissionCode.bookingsView,
      plainLabel: 'View booking queue & calendar',
      group: 'Bookings',
    ),
    PermissionDescriptor(
      code: PermissionCode.bookingsApprove,
      plainLabel: 'Approve, request changes, or reject requests',
      group: 'Bookings',
    ),
    PermissionDescriptor(
      code: PermissionCode.bookingsOverride,
      plainLabel: 'Override existing bookings',
      group: 'Bookings',
    ),
    PermissionDescriptor(
      code: PermissionCode.priorityReserve,
      plainLabel: 'Create institute priority reservations',
      group: 'Bookings',
    ),
    PermissionDescriptor(
      code: PermissionCode.venuesEdit,
      plainLabel: 'Edit venues, hours & photography',
      group: 'Venues & Pricing',
    ),
    PermissionDescriptor(
      code: PermissionCode.venuesBookingMode,
      plainLabel: 'Toggle Instant booking & approval flow',
      group: 'Venues & Pricing',
    ),
    PermissionDescriptor(
      code: PermissionCode.pricingEdit,
      plainLabel: 'Change prices, rate cards & rules',
      group: 'Venues & Pricing',
    ),
    PermissionDescriptor(
      code: PermissionCode.paymentsRefund,
      plainLabel: 'Issue payment refunds',
      group: 'Finance',
    ),
    PermissionDescriptor(
      code: PermissionCode.depositsRelease,
      plainLabel: 'Release security deposits',
      group: 'Finance',
    ),
    PermissionDescriptor(
      code: PermissionCode.invoicesReissue,
      plainLabel: 'Reissue tax invoices',
      group: 'Finance',
    ),
    PermissionDescriptor(
      code: PermissionCode.reportsView,
      plainLabel: 'View operational reports',
      group: 'Insights & Users',
    ),
    PermissionDescriptor(
      code: PermissionCode.reportsExecutive,
      plainLabel: 'View Principal executive overview',
      group: 'Insights & Users',
    ),
    PermissionDescriptor(
      code: PermissionCode.usersManage,
      plainLabel: 'Verify documents & manage users',
      group: 'Insights & Users',
    ),
    PermissionDescriptor(
      code: PermissionCode.auditView,
      plainLabel: 'Inspect append-only audit log',
      group: 'Insights & Users',
    ),
    PermissionDescriptor(
      code: PermissionCode.configEscalation,
      plainLabel: 'Edit escalation rules',
      group: 'System Setup',
    ),
    PermissionDescriptor(
      code: PermissionCode.configTaxInvoice,
      plainLabel: 'Edit GST tax & invoice designer',
      group: 'System Setup',
    ),
    PermissionDescriptor(
      code: PermissionCode.rolesManage,
      plainLabel: 'Edit role-permission matrix',
      group: 'System Setup',
    ),
  ];

  List<String> _navItemsForRole(RolePermissionRow role) {
    final perms = role.permissions.toSet();
    return [
      'Home',
      if (perms.contains(PermissionCode.bookingsView)) 'Requests',
      if (perms.contains(PermissionCode.bookingsView)) 'Calendar',
      if (perms.contains(PermissionCode.venuesEdit)) 'Venues',
      if (perms.contains(PermissionCode.contentEdit)) 'Content',
      if (perms.contains(PermissionCode.paymentsView)) 'Payments',
      if (perms.contains(PermissionCode.usersView)) 'Users',
      if (perms.contains(PermissionCode.reportsView)) 'Reports',
      if (perms.any((p) => p.startsWith('config.'))) 'Setup',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.rolesManage,
      editPermission: PermissionCode.rolesManage,
      builder: (context, {required canEdit}) {
        final asyncRoles = ref.watch(rolesMatrixProvider);
        return StaffAsyncView<List<RolePermissionRow>>(
          value: asyncRoles,
          onRetry: () => ref.invalidate(rolesMatrixProvider),
          data: (roles) {
            _previewRoleId ??= roles.isNotEmpty ? roles.first.id : null;
            final previewRole = roles.firstWhere(
              (r) => r.id == _previewRoleId,
              orElse: () => roles.first,
            );

            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                const PageHeader(
                  title: 'Roles & Permission Matrix',
                  description:
                      'Control what each staff role can view and decide. Changes take effect immediately.',
                ),
                PlasterCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: s.sm,
                        runSpacing: s.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'What this role can see:',
                            style: context.text.body.semibold
                                .withColor(c.onNavy),
                          ),
                          for (final r in roles)
                            AppChoiceChip(
                              label: r.displayName,
                              selected: r.id == previewRole.id,
                              onSelected: () =>
                                  setState(() => _previewRoleId = r.id),
                            ),
                        ],
                      ),
                      SizedBox(height: s.md),
                      Wrap(
                        spacing: s.xs,
                        runSpacing: s.xs,
                        children: [
                          for (final item in _navItemsForRole(previewRole))
                            StatusPill(
                              label: item,
                              tone: StatusTone.brass,
                              icon: AppIcons.check,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(height: s.lg),
                if (!context.isExpanded) ...[
                  for (final r in roles)
                    Padding(
                      padding: EdgeInsets.only(bottom: s.sm),
                      child: InkWell(
                        onTap: () => _openRoleInspectorSheet(
                          context,
                          r,
                          canEdit: canEdit && r.name != 'super_admin',
                        ),
                        borderRadius: context.radii.mdBorder,
                        child: Container(
                          padding: EdgeInsets.all(s.md),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: context.radii.mdBorder,
                            border: Border.all(color: c.line),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.displayName,
                                      style: context.text.h3,
                                    ),
                                    SizedBox(height: s.xxs),
                                    Text(
                                      '${r.permissions.length} capability grant(s) · Tap to inspect',
                                      style: context.text.caption
                                          .withColor(c.inkMuted),
                                    ),
                                  ],
                                ),
                              ),
                              AppIcon(
                                AppIcons.chevronRight,
                                size: 18,
                                color: c.inkMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ] else
                  LinenCard(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: [
                          const DataColumn(label: Text('Capability')),
                          for (final r in roles)
                            DataColumn(label: Text(r.displayName)),
                        ],
                        rows: [
                          for (final perm in _descriptors)
                            DataRow(
                              cells: [
                                DataCell(
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        perm.plainLabel,
                                        style: context.text.body.semibold,
                                      ),
                                      Text(
                                        '${perm.group} · ${perm.code}',
                                        style: context.text.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                for (final r in roles)
                                  DataCell(
                                    Switch(
                                      value: r.permissions.contains(perm.code),
                                      onChanged: (!canEdit ||
                                              r.name == 'super_admin')
                                          ? null
                                          : (enabled) => _togglePermission(
                                                context,
                                                r,
                                                perm,
                                                enabled,
                                              ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _togglePermission(
    BuildContext context,
    RolePermissionRow r,
    PermissionDescriptor perm,
    bool enabled,
  ) async {
    final ok = await ConfirmationSheet.show(
      context,
      title: 'Update ${r.displayName}?',
      consequenceText: enabled
          ? 'Staff with role ${r.displayName} will immediately gain "${perm.plainLabel}".'
          : 'Staff with role ${r.displayName} will immediately lose "${perm.plainLabel}".',
      confirmLabel: 'Apply change',
    );
    if (!ok || !context.mounted) return;
    final next = Set<String>.from(r.permissions);
    if (enabled) {
      next.add(perm.code);
    } else {
      next.remove(perm.code);
    }
    await ref
        .read(superAdminRepositoryProvider)
        .updateRolePermissions(r.id, next.toList());
    ref.invalidate(rolesMatrixProvider);
  }

  Future<void> _openRoleInspectorSheet(
    BuildContext context,
    RolePermissionRow role, {
    required bool canEdit,
  }) async {
    await AppBottomSheet.show<void>(
      context,
      title: role.displayName,
      subtitle: '${role.permissions.length} granted capabilities',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final perm in _descriptors)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(perm.plainLabel, style: context.text.body.semibold),
                      Text(
                        '${perm.group} · ${perm.code}',
                        style: context.text.caption,
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: role.permissions.contains(perm.code),
                  onChanged: !canEdit
                      ? null
                      : (enabled) {
                          Navigator.of(context).pop();
                          _togglePermission(context, role, perm, enabled);
                        },
                ),
              ],
            ),
        ],
      ),
    );
  }
}
