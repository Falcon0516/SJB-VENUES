import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/requests/presentation/widgets/document_preview_dialog.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

const List<String> _kDesignationPresets = <String>[
  'Principal',
  'CSE HOD',
  'ISE HOD',
  'Mechanical HOD',
  'ECE HOD',
  'Civil HOD',
  'AI & ML HOD',
  'Dean – Academics',
  'Dean – Student Welfare',
  'College Management',
  'Venue Coordinator',
  'Finance Officer',
];

const List<(String, String)> _kDepartmentOptions = <(String, String)>[
  ('ADMIN', 'Administration / Campus'),
  ('CSE', 'CSE / CSC'),
  ('ISE', 'ISE'),
  ('MECH', 'Mechanical'),
  ('ECE', 'ECE'),
  ('CIVIL', 'Civil'),
  ('AIML', 'AI & ML'),
  ('DEPT_SEMINAR', 'Dept Seminar Hall'),
];

String? _normalizePhoneInput(String raw) {
  final cleaned = raw.trim().replaceAll(RegExp(r'[\s\-().]+'), '');
  if (cleaned.isEmpty) return null;
  if (RegExp(r'^[6-9]\d{9}$').hasMatch(cleaned)) {
    return '+91$cleaned';
  }
  if (RegExp(r'^0[6-9]\d{9}$').hasMatch(cleaned)) {
    return '+91${cleaned.substring(1)}';
  }
  if (RegExp(r'^91[6-9]\d{9}$').hasMatch(cleaned)) {
    return '+$cleaned';
  }
  if (RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(cleaned)) {
    return cleaned;
  }
  return null;
}

String? _validateOptionalPhone(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (_normalizePhoneInput(trimmed) == null) {
    return 'Enter a valid 10-digit Indian mobile or E.164 (+91...) number.';
  }
  return null;
}

String? _validateOptionalEmail(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
  return ok ? null : 'Enter a valid email address.';
}

/// Admin Panel — Renters & Staff/Faculty Directory with live SMS Routing sync.
class UsersAdminScreen extends ConsumerStatefulWidget {
  const UsersAdminScreen({super.key});

  @override
  ConsumerState<UsersAdminScreen> createState() => _UsersAdminScreenState();
}

class _UsersAdminScreenState extends ConsumerState<UsersAdminScreen> {
  UserRoleType _filter = UserRoleType.staff;
  final TextEditingController _searchCtrl = TextEditingController();
  AdminUserAccount? _selected;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _invalidateDirectoryAndSms() {
    ref
      ..invalidate(adminUsersProvider)
      ..invalidate(adminHodDirectoryProvider)
      ..invalidate(adminVenuesProvider);
  }

  List<AdminUserAccount> _applyFilterAndSearch(List<AdminUserAccount> all) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return all.where((u) {
      if (u.roleType != _filter) return false;
      if (q.isEmpty) return true;
      return u.name.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q) ||
          u.phone.toLowerCase().contains(q) ||
          u.effectiveDesignationLabel.toLowerCase().contains(q) ||
          (u.departmentCode ?? '').toLowerCase().contains(q) ||
          (u.organisationName ?? '').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final auth = ref.watch(authControllerProvider);
    final canChangeRole = auth.hasPermission(PermissionCode.rolesManage);

    return AdminPermissionGate(
      viewPermission: PermissionCode.usersView,
      editPermission: PermissionCode.usersManage,
      builder: (context, {required canEdit}) {
        final asyncUsers = ref.watch(adminUsersProvider);
        return StaffAsyncView<List<AdminUserAccount>>(
          value: asyncUsers,
          onRetry: () => ref.invalidate(adminUsersProvider),
          data: (allUsers) {
            final filtered = _applyFilterAndSearch(allUsers);
            if (_selected == null ||
                !filtered.any((u) => u.id == _selected!.id)) {
              _selected = filtered.isNotEmpty ? filtered.first : null;
            } else {
              // Keep detail synchronized with latest refreshed record.
              _selected = filtered.firstWhere((u) => u.id == _selected!.id);
            }

            return MasterDetail(
              master: ListView(
                padding: EdgeInsets.all(s.md),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Faculty, staff & users',
                          style: context.text.h2,
                        ),
                      ),
                      if (_filter == UserRoleType.staff && canEdit)
                        AppPrimaryButton(
                          key: const ValueKey('add-faculty-btn'),
                          label: 'Add faculty',
                          leadingIcon: AppIcons.userPlus,
                          onPressed: () => _openAddFacultyDialog(
                            context,
                            canChangeRole: canChangeRole,
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: s.sm),
                  AppSegmentedControl<UserRoleType>(
                    segments: const {
                      UserRoleType.staff: 'Staff & Faculty',
                      UserRoleType.renter: 'Renters',
                    },
                    selected: _filter,
                    onChanged: (v) => setState(() {
                      _filter = v;
                      _selected = null;
                    }),
                  ),
                  SizedBox(height: s.sm),
                  AppTextField(
                    controller: _searchCtrl,
                    label: 'Search directory',
                    hintText: 'Name, Principal, CSE HOD, phone, email...',
                    prefixIcon: AppIcons.search,
                    onChanged: (_) => setState(() {}),
                  ),
                  SizedBox(height: s.md),
                  if (filtered.isEmpty)
                    const EmptyStateView(
                      title: 'No matching accounts',
                      message:
                          'Try clearing the search query or add a new faculty member.',
                      icon: AppIcons.users,
                    )
                  else
                    for (final u in filtered)
                      Padding(
                        padding: EdgeInsets.only(bottom: s.xs),
                        child: InkWell(
                          onTap: () => setState(() => _selected = u),
                          borderRadius: context.radii.mdBorder,
                          child: Container(
                            padding: EdgeInsets.all(s.md),
                            decoration: BoxDecoration(
                              color: _selected?.id == u.id
                                  ? c.brass100.withValues(alpha: 0.72)
                                  : c.surface,
                              borderRadius: context.radii.mdBorder,
                              border: Border.all(
                                color: _selected?.id == u.id
                                    ? c.saffron500
                                    : c.line,
                              ),
                            ),
                            child: Row(
                              children: [
                                AppAvatar(
                                  name: u.name,
                                  verified: u.isVerified,
                                  size: 38,
                                ),
                                SizedBox(width: s.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        u.name,
                                        style: context.text.body.semibold,
                                      ),
                                      Text(
                                        u.roleType == UserRoleType.staff
                                            ? u.effectiveDesignationLabel
                                            : (u.organisationName ?? u.email),
                                        style: context.text.caption
                                            .withColor(c.saffronInk),
                                      ),
                                      if (u.phone.isNotEmpty)
                                        Text(
                                          u.phone,
                                          style: context.text.caption.tabular
                                              .withColor(c.inkMuted),
                                        ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (u.isBlocked)
                                      const StatusPill(
                                        label: 'Blocked',
                                        tone: StatusTone.danger,
                                      )
                                    else if (u.smsRoutingRoles.isNotEmpty)
                                      StatusPill(
                                        label: u.smsRoutingRoles
                                                .contains('principal')
                                            ? 'Principal SMS'
                                            : (u.smsRoutingRoles
                                                    .contains('management')
                                                ? 'Mgmt SMS'
                                                : '${u.departmentCode ?? 'Dept'} HOD'),
                                        tone: StatusTone.brass,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                ],
              ),
              detail: _selected == null
                  ? const EmptyStateView(
                      title: 'Select a faculty or user',
                      message:
                          'Choose a record to edit name, designation, phone number, or SMS routing.',
                    )
                  : _buildDetailPane(
                      context,
                      _selected!,
                      canEdit: canEdit,
                      canChangeRole: canChangeRole,
                    ),
            );
          },
        );
      },
    );
  }

  Widget _buildDetailPane(
    BuildContext context,
    AdminUserAccount selected, {
    required bool canEdit,
    required bool canChangeRole,
  }) {
    final s = context.space;
    final c = context.colors;
    final t = context.text;
    final isStaff = selected.roleType == UserRoleType.staff;

    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        PageHeader(
          title: selected.name,
          description: isStaff
              ? '${selected.effectiveDesignationLabel}'
                  '${(selected.departmentCode ?? '').isNotEmpty ? ' · ${selected.departmentCode}' : ''}'
                  '${selected.email.isNotEmpty ? ' · ${selected.email}' : ''}'
                  '${selected.phone.isNotEmpty ? ' · ${selected.phone}' : ''}'
              : '${selected.email} · ${selected.phone}',
          primaryAction: Wrap(
            spacing: s.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: selected.isBlocked
                    ? 'Blocked'
                    : (selected.isVerified ? 'Active' : 'Unverified'),
                tone: selected.isBlocked
                    ? StatusTone.danger
                    : StatusTone.success,
              ),
              if (canEdit)
                AppPrimaryButton(
                  key: const ValueKey('edit-staff-details-btn'),
                  label: 'Edit details',
                  leadingIcon: AppIcons.edit,
                  onPressed: () => _openEditUserDialog(
                    context,
                    selected,
                    canChangeRole: canChangeRole,
                  ),
                ),
            ],
          ),
        ),
        if (isStaff) ...[
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: selected.smsRoutingRoles.isNotEmpty && !selected.isBlocked
                  ? c.ivory100
                  : c.surface,
              borderRadius: context.radii.mdBorder,
              border: Border.all(
                color: selected.smsRoutingRoles.isNotEmpty && !selected.isBlocked
                    ? c.saffron500
                    : c.line,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppIcon(
                      AppIcons.bell,
                      size: 18,
                      color: c.saffronInk,
                    ),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Text(
                        'Notification Center & SMS Broadcast Sync',
                        style: t.bodyLarge.semibold,
                      ),
                    ),
                    StatusPill(
                      label: selected.smsRoutingRoles.isNotEmpty &&
                              !selected.isBlocked
                          ? 'Live SMS Active'
                          : 'Not in SMS Routing',
                      tone: selected.smsRoutingRoles.isNotEmpty &&
                              !selected.isBlocked
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                  ],
                ),
                SizedBox(height: s.xs),
                Text(
                  selected.smsRoutingSummaryText,
                  style: t.body.withColor(c.inkMuted),
                ),
                SizedBox(height: s.xs),
                Text(
                  'Any update to this phone number automatically syncs with Main Auditorium, CSE/ISE Seminar Halls, and Broadcast SMS alerts.',
                  style: t.caption.withColor(c.inkMuted),
                ),
              ],
            ),
          ),
          SizedBox(height: s.md),
        ],
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Contact & profile details', style: t.h3),
              SizedBox(height: s.sm),
              ResponsiveGrid(
                expandedColumns: 2,
                children: [
                  _DetailInfoTile(label: 'Full Name', value: selected.name),
                  _DetailInfoTile(
                    label: isStaff ? 'Designation' : 'Organisation',
                    value: isStaff
                        ? selected.effectiveDesignationLabel
                        : (selected.organisationName ?? 'Individual renter'),
                  ),
                  _DetailInfoTile(
                    label: 'Mobile / SMS Number',
                    value: selected.phone.isNotEmpty
                        ? selected.phone
                        : 'Not set — click Edit details',
                  ),
                  _DetailInfoTile(
                    label: 'Email Address',
                    value: selected.email.isNotEmpty
                        ? selected.email
                        : 'Not set',
                  ),
                  if (isStaff) ...[
                    _DetailInfoTile(
                      label: 'Department Code',
                      value: (selected.departmentCode ?? '').isNotEmpty
                          ? selected.departmentCode!
                          : '—',
                    ),
                    _DetailInfoTile(
                      label: 'System Access Role',
                      value: selected.staffRole != null
                          ? selected.staffRole!.wireValue
                              .replaceAll('_', ' ')
                              .toUpperCase()
                          : '—',
                    ),
                  ],
                ],
              ),
              if (isStaff) ...[
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                AppDropdown<StaffRoleName>(
                  label: 'Quick-change staff role',
                  items: StaffRoleName.values,
                  value: selected.staffRole,
                  enabled: canEdit && canChangeRole,
                  helperText: canChangeRole
                      ? 'Role permissions are configured under Setup → Roles & permissions.'
                      : 'Only Super Admin can change staff roles.',
                  itemLabel: (r) =>
                      r.wireValue.replaceAll('_', ' ').toUpperCase(),
                  onChanged: (role) async {
                    if (role == null) return;
                    final updated = selected.copyWith(staffRole: role);
                    final res = await ref
                        .read(adminRepositoryProvider)
                        .updateUser(updated);
                    if (!context.mounted) return;
                    res.fold(
                      ok: (saved) {
                        setState(() => _selected = saved);
                        _invalidateDirectoryAndSms();
                        AppToast.show(
                          context,
                          message:
                              'Updated role for ${saved.name} to ${role.wireValue}.',
                          tone: AppToastTone.success,
                        );
                      },
                      err: (f) => AppToast.show(
                        context,
                        message: f.message,
                        tone: AppToastTone.danger,
                      ),
                    );
                  },
                ),
              ],
              if (selected.documents.isNotEmpty) ...[
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                Text('Verification documents', style: t.h3),
                SizedBox(height: s.xs),
                for (final doc in selected.documents)
                  Padding(
                    padding: EdgeInsets.only(bottom: s.xs),
                    child: InkWell(
                      onTap: () => _openKycDocModal(
                        context,
                        doc,
                        canEdit: canEdit,
                      ),
                      borderRadius: context.radii.smBorder,
                      child: Container(
                        padding: EdgeInsets.all(s.sm),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: context.radii.smBorder,
                          border: Border.all(color: c.line),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: c.ivory100,
                                borderRadius: context.radii.smBorder,
                              ),
                              child: Center(
                                child: AppIcon(
                                  AppIcons.file,
                                  size: 18,
                                  color: c.saffronInk,
                                ),
                              ),
                            ),
                            SizedBox(width: s.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    doc.fileName,
                                    style: t.body.semibold,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    doc.kind.wireValue.replaceAll('_', ' '),
                                    style: t.caption.withColor(c.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: doc.status.wireValue,
                              tone: doc.status == DocumentStatus.verified
                                  ? StatusTone.success
                                  : (doc.status == DocumentStatus.rejected
                                      ? StatusTone.danger
                                      : StatusTone.warning),
                            ),
                            SizedBox(width: s.xs),
                            AppIcon(
                              AppIcons.chevronRight,
                              size: 16,
                              color: c.inkMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              if (canEdit) ...[
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                Wrap(
                  spacing: s.sm,
                  runSpacing: s.sm,
                  children: [
                    AppSecondaryButton(
                      label: 'Revoke active sessions',
                      leadingIcon: AppIcons.logout,
                      onPressed: () async {
                        final res = await ref
                            .read(adminRepositoryProvider)
                            .revokeUserSessions(selected.id);
                        if (!context.mounted) return;
                        res.fold(
                          ok: (msg) => AppToast.show(context, message: msg),
                          err: (f) => AppToast.show(
                            context,
                            message: f.message,
                            tone: AppToastTone.danger,
                          ),
                        );
                      },
                    ),
                    AppDestructiveButton(
                      label: selected.isBlocked
                          ? 'Unblock account'
                          : 'Block account',
                      leadingIcon: AppIcons.lock,
                      onPressed: () => _toggleBlock(context, selected),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _toggleBlock(
    BuildContext context,
    AdminUserAccount user,
  ) async {
    final reasonCtrl = TextEditingController();
    final confirm = await AppDialog.show<bool>(
      context,
      title: user.isBlocked ? 'Unblock ${user.name}?' : 'Block ${user.name}?',
      icon: AppIcons.lock,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            user.isBlocked
                ? 'Restores sign-in, booking access, and configured SMS routing.'
                : 'Prevents signing in and pauses automatic SMS alerts. Reason is required for the audit log.',
            style: context.text.body,
          ),
          if (!user.isBlocked) ...[
            SizedBox(height: context.space.sm),
            AppTextField(
              controller: reasonCtrl,
              label: 'Reason',
              requiredField: true,
            ),
          ],
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppDestructiveButton(
          label: user.isBlocked ? 'Unblock' : 'Confirm block',
          filled: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
    if (confirm != true || !context.mounted) return;
    final next = user.copyWith(
      isBlocked: !user.isBlocked,
      blockReason: reasonCtrl.text.trim(),
    );
    final res = await ref.read(adminRepositoryProvider).updateUser(next);
    if (!context.mounted) return;
    res.fold(
      ok: (saved) {
        setState(() => _selected = saved);
        _invalidateDirectoryAndSms();
        AppToast.show(
          context,
          message: saved.isBlocked
              ? '${saved.name} blocked and paused from SMS routing.'
              : '${saved.name} unblocked and restored.',
          tone: AppToastTone.success,
        );
      },
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _openEditUserDialog(
    BuildContext context,
    AdminUserAccount user, {
    required bool canChangeRole,
  }) async {
    final nameCtrl = TextEditingController(text: user.name);
    final designationCtrl =
        TextEditingController(text: user.designation ?? '');
    final phoneCtrl = TextEditingController(text: user.phone);
    final emailCtrl = TextEditingController(text: user.email);
    final isStaff = user.roleType == UserRoleType.staff;

    var deptCode = (user.departmentCode ?? '').trim().toUpperCase();
    if (deptCode.isEmpty) deptCode = 'ADMIN';
    var staffRole = user.staffRole ?? StaffRoleName.venueCoordinator;
    var routePrincipal = user.smsRoutingRoles.contains('principal');
    var routeManagement = user.smsRoutingRoles.contains('management');
    var routeHod = user.smsRoutingRoles.contains('hod');
    String? formError;

    AdminUserAccount? saved;
    try {
      saved = await AppDialog.show<AdminUserAccount>(
        context,
        title: isStaff ? 'Edit faculty / staff details' : 'Edit user details',
        icon: AppIcons.edit,
      body: StatefulBuilder(
        builder: (ctx, setModalState) {
          final s = ctx.space;
          final c = ctx.colors;
          final t = ctx.text;
          return SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (formError != null) ...[
                    Container(
                      padding: EdgeInsets.all(s.sm),
                      decoration: BoxDecoration(
                        color: c.dangerSoft,
                        borderRadius: ctx.radii.smBorder,
                        border: Border.all(color: c.dangerInk),
                      ),
                      child: Text(
                        formError!,
                        style: t.caption.semibold.withColor(c.dangerInk),
                      ),
                    ),
                    SizedBox(height: s.sm),
                  ],
                  AppTextField(
                    controller: nameCtrl,
                    label: 'Full name',
                    requiredField: true,
                  ),
                  SizedBox(height: s.sm),
                  if (isStaff) ...[
                    AppTextField(
                      controller: designationCtrl,
                      label: 'Designation',
                      hintText: 'e.g. Principal, CSE HOD, ISE HOD, Dean',
                    ),
                    SizedBox(height: s.xs),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in _kDesignationPresets)
                          AppChoiceChip(
                            label: preset,
                            selected:
                                designationCtrl.text.trim() == preset,
                            onSelected: () => setModalState(() {
                              designationCtrl.text = preset;
                              if (preset == 'Principal') {
                                deptCode = 'ADMIN';
                                routePrincipal = true;
                              } else if (preset == 'College Management') {
                                deptCode = 'ADMIN';
                                routeManagement = true;
                              } else if (preset.startsWith('CSE')) {
                                deptCode = 'CSE';
                                routeHod = true;
                              } else if (preset.startsWith('ISE')) {
                                deptCode = 'ISE';
                                routeHod = true;
                              } else if (preset.startsWith('Mechanical')) {
                                deptCode = 'MECH';
                                routeHod = true;
                              } else if (preset.startsWith('ECE')) {
                                deptCode = 'ECE';
                                routeHod = true;
                              } else if (preset.startsWith('Civil')) {
                                deptCode = 'CIVIL';
                                routeHod = true;
                              } else if (preset.startsWith('AI & ML')) {
                                deptCode = 'AIML';
                                routeHod = true;
                              }
                            }),
                          ),
                      ],
                    ),
                    SizedBox(height: s.sm),
                  ],
                  AppTextField(
                    controller: phoneCtrl,
                    label: 'Phone number (used for SMS alerts)',
                    hintText: '9845011100 or +919845011100',
                    prefixIcon: AppIcons.phone,
                    keyboardType: TextInputType.phone,
                    errorText: _validateOptionalPhone(phoneCtrl.text),
                    onChanged: (_) => setModalState(() => formError = null),
                  ),
                  SizedBox(height: s.sm),
                  AppTextField(
                    controller: emailCtrl,
                    label: 'Email address',
                    hintText: 'faculty@sjbit.edu.in',
                    prefixIcon: AppIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    errorText: _validateOptionalEmail(emailCtrl.text),
                    onChanged: (_) => setModalState(() => formError = null),
                  ),
                  if (isStaff) ...[
                    SizedBox(height: s.sm),
                    AppDropdown<String>(
                      label: 'Department',
                      items: _kDepartmentOptions.map((d) => d.$1).toList(),
                      value: _kDepartmentOptions.any((d) => d.$1 == deptCode)
                          ? deptCode
                          : 'ADMIN',
                      itemLabel: (code) {
                        final match = _kDepartmentOptions
                            .where((d) => d.$1 == code)
                            .firstOrNull;
                        return match != null
                            ? '${match.$2} (${match.$1})'
                            : code;
                      },
                      onChanged: (v) {
                        if (v != null) setModalState(() => deptCode = v);
                      },
                    ),
                    if (canChangeRole) ...[
                      SizedBox(height: s.sm),
                      AppDropdown<StaffRoleName>(
                        label: 'System access role',
                        items: StaffRoleName.values,
                        value: staffRole,
                        itemLabel: (r) =>
                            r.wireValue.replaceAll('_', ' ').toUpperCase(),
                        onChanged: (r) {
                          if (r != null) setModalState(() => staffRole = r);
                        },
                      ),
                    ],
                    SizedBox(height: s.md),
                    Divider(color: c.line, height: 1),
                    SizedBox(height: s.sm),
                    Text(
                      'SMS Notification Center routing',
                      style: t.bodyLarge.semibold,
                    ),
                    SizedBox(height: s.xxs),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: routePrincipal,
                      title: const Text('Principal SMS alerts'),
                      subtitle: const Text(
                        'Main Auditorium, CSE/ISE Seminar Halls, all venues & payment alerts.',
                      ),
                      onChanged: (v) =>
                          setModalState(() => routePrincipal = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: routeManagement,
                      title: const Text('College Management SMS alerts'),
                      subtitle: const Text(
                        'Main Auditorium, all campus venues & payment/refund alerts.',
                      ),
                      onChanged: (v) =>
                          setModalState(() => routeManagement = v ?? false),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: routeHod,
                      title: Text('Department HOD SMS alerts ($deptCode)'),
                      subtitle: Text(
                        'Only $deptCode Seminar Hall bookings (strictly excludes Main Auditorium & payments).',
                      ),
                      onChanged: (v) =>
                          setModalState(() => routeHod = v ?? false),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Save & sync SMS',
          leadingIcon: AppIcons.check,
          onPressed: () async {
            final cleanName = nameCtrl.text.trim();
            if (cleanName.isEmpty) {
              AppToast.show(
                context,
                message: 'Full name is required.',
                tone: AppToastTone.danger,
              );
              return;
            }
            final phoneErr = _validateOptionalPhone(phoneCtrl.text);
            if (phoneErr != null) {
              AppToast.show(
                context,
                message: phoneErr,
                tone: AppToastTone.danger,
              );
              return;
            }
            final emailErr = _validateOptionalEmail(emailCtrl.text);
            if (emailErr != null) {
              AppToast.show(
                context,
                message: emailErr,
                tone: AppToastTone.danger,
              );
              return;
            }
            if (isStaff &&
                (routePrincipal || routeManagement || routeHod) &&
                phoneCtrl.text.trim().isEmpty) {
              AppToast.show(
                context,
                message:
                    'Enter a phone number to enable automatic SMS notifications.',
                tone: AppToastTone.danger,
              );
              return;
            }
            final normPhone = phoneCtrl.text.trim().isEmpty
                ? ''
                : (_normalizePhoneInput(phoneCtrl.text) ??
                    phoneCtrl.text.trim());
            final smsRoles = <String>[
              if (routePrincipal) 'principal',
              if (routeManagement) 'management',
              if (routeHod) 'hod',
            ];
            final draft = user.copyWith(
              name: cleanName,
              designation: isStaff ? designationCtrl.text.trim() : null,
              clearDesignation: isStaff && designationCtrl.text.trim().isEmpty,
              phone: normPhone,
              email: emailCtrl.text.trim(),
              departmentCode: isStaff ? deptCode : null,
              staffRole: isStaff ? staffRole : null,
              smsRoutingRoles: isStaff ? smsRoles : const [],
            );
            final res =
                await ref.read(adminRepositoryProvider).updateUser(draft);
            if (!context.mounted) return;
            res.fold(
              ok: (updated) => Navigator.of(context).pop(updated),
              err: (f) => AppToast.show(
                context,
                message: f.message,
                tone: AppToastTone.danger,
              ),
            );
          },
        ),
      ],
    );
    } finally {
      nameCtrl.dispose();
      designationCtrl.dispose();
      phoneCtrl.dispose();
      emailCtrl.dispose();
    }

    if (saved != null && mounted) {
      setState(() => _selected = saved);
      _invalidateDirectoryAndSms();
      AppToast.show(
        this.context,
        message: isStaff
            ? '${saved.name} updated & synced to Notification Center.'
            : '${saved.name} updated.',
        tone: AppToastTone.success,
      );
    }
  }

  Future<void> _openAddFacultyDialog(
    BuildContext context, {
    required bool canChangeRole,
  }) async {
    final nameCtrl = TextEditingController();
    final designationCtrl = TextEditingController(text: 'CSE HOD');
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();

    var deptCode = 'CSE';
    var role = StaffRoleName.venueCoordinator;
    var routePrincipal = false;
    var routeManagement = false;
    var routeHod = true;

    AdminUserAccount? created;
    try {
      created = await AppDialog.show<AdminUserAccount>(
        context,
        title: 'Add new faculty / staff',
        icon: AppIcons.userPlus,
      body: StatefulBuilder(
        builder: (ctx, setModalState) {
          final s = ctx.space;
          final c = ctx.colors;
          final t = ctx.text;
          final roleOptions = canChangeRole
              ? StaffRoleName.values
              : StaffRoleName.values
                  .where(
                    (r) =>
                        r != StaffRoleName.superAdmin &&
                        r != StaffRoleName.principal,
                  )
                  .toList(growable: false);
          if (!roleOptions.contains(role)) role = roleOptions.first;

          return SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: nameCtrl,
                    label: 'Full name',
                    hintText: 'e.g. Dr. Ramesh Kumar',
                    requiredField: true,
                  ),
                  SizedBox(height: s.sm),
                  AppTextField(
                    controller: designationCtrl,
                    label: 'Designation',
                    hintText: 'e.g. Principal, Mechanical HOD, Dean',
                  ),
                  SizedBox(height: s.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in _kDesignationPresets)
                        AppChoiceChip(
                          label: preset,
                          selected: designationCtrl.text.trim() == preset,
                          onSelected: () => setModalState(() {
                            designationCtrl.text = preset;
                            routePrincipal = false;
                            routeManagement = false;
                            routeHod = false;
                            if (preset == 'Principal') {
                              deptCode = 'ADMIN';
                              if (canChangeRole) {
                                role = StaffRoleName.principal;
                              }
                              routePrincipal = true;
                            } else if (preset == 'College Management') {
                              deptCode = 'ADMIN';
                              role = StaffRoleName.administration;
                              routeManagement = true;
                            } else if (preset.startsWith('CSE')) {
                              deptCode = 'CSE';
                              routeHod = true;
                            } else if (preset.startsWith('ISE')) {
                              deptCode = 'ISE';
                              routeHod = true;
                            } else if (preset.startsWith('Mechanical')) {
                              deptCode = 'MECH';
                              routeHod = true;
                            } else if (preset.startsWith('ECE')) {
                              deptCode = 'ECE';
                              routeHod = true;
                            } else if (preset.startsWith('Civil')) {
                              deptCode = 'CIVIL';
                              routeHod = true;
                            } else if (preset.startsWith('AI & ML')) {
                              deptCode = 'AIML';
                              routeHod = true;
                            }
                          }),
                        ),
                    ],
                  ),
                  SizedBox(height: s.sm),
                  AppTextField(
                    controller: phoneCtrl,
                    label: 'Phone number (10-digit or +91)',
                    hintText: '9845011199',
                    prefixIcon: AppIcons.phone,
                    keyboardType: TextInputType.phone,
                    errorText: _validateOptionalPhone(phoneCtrl.text),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  SizedBox(height: s.sm),
                  AppTextField(
                    controller: emailCtrl,
                    label: 'Staff email (@sjbit.edu.in)',
                    hintText: 'hod.mech@sjbit.edu.in',
                    prefixIcon: AppIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    errorText: _validateOptionalEmail(emailCtrl.text),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  SizedBox(height: s.sm),
                  AppDropdown<String>(
                    label: 'Department',
                    items: _kDepartmentOptions.map((d) => d.$1).toList(),
                    value: deptCode,
                    itemLabel: (code) {
                      final match = _kDepartmentOptions
                          .where((d) => d.$1 == code)
                          .firstOrNull;
                      return match != null
                          ? '${match.$2} (${match.$1})'
                          : code;
                    },
                    onChanged: (v) {
                      if (v != null) setModalState(() => deptCode = v);
                    },
                  ),
                  SizedBox(height: s.sm),
                  AppDropdown<StaffRoleName>(
                    label: 'System access role',
                    items: roleOptions,
                    value: role,
                    itemLabel: (r) =>
                        r.wireValue.replaceAll('_', ' ').toUpperCase(),
                    onChanged: (r) {
                      if (r != null) setModalState(() => role = r);
                    },
                  ),
                  SizedBox(height: s.sm),
                  AppPasswordField(
                    controller: passwordCtrl,
                    label: 'Temporary console password (optional)',
                    hintText: 'Min 8 chars — leave blank for SMS-only contact',
                  ),
                  SizedBox(height: s.md),
                  Divider(color: c.line, height: 1),
                  SizedBox(height: s.sm),
                  Text(
                    'SMS Notification Center routing',
                    style: t.bodyLarge.semibold,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: routePrincipal,
                    title: const Text('Principal SMS alerts'),
                    subtitle: const Text(
                      'Main Auditorium, CSE/ISE Seminar Halls, all venues & payments.',
                    ),
                    onChanged: (v) =>
                        setModalState(() => routePrincipal = v ?? false),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: routeManagement,
                    title: const Text('College Management SMS alerts'),
                    subtitle: const Text(
                      'Main Auditorium, all campus venues & payment/refund alerts.',
                    ),
                    onChanged: (v) =>
                        setModalState(() => routeManagement = v ?? false),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: routeHod,
                    title: Text('Department HOD SMS alerts ($deptCode)'),
                    subtitle: Text(
                      'Only $deptCode Seminar Hall bookings (excludes Main Auditorium & payments).',
                    ),
                    onChanged: (v) =>
                        setModalState(() => routeHod = v ?? false),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Add faculty',
          leadingIcon: AppIcons.userPlus,
          onPressed: () async {
            final cleanName = nameCtrl.text.trim();
            final cleanEmail = emailCtrl.text.trim();
            final cleanPhone = phoneCtrl.text.trim();
            if (cleanName.isEmpty) {
              AppToast.show(
                context,
                message: 'Full name is required.',
                tone: AppToastTone.danger,
              );
              return;
            }
            if (cleanEmail.isEmpty && cleanPhone.isEmpty) {
              AppToast.show(
                context,
                message: 'Provide at least an email or phone number.',
                tone: AppToastTone.danger,
              );
              return;
            }
            final phoneErr = _validateOptionalPhone(cleanPhone);
            if (phoneErr != null) {
              AppToast.show(
                context,
                message: phoneErr,
                tone: AppToastTone.danger,
              );
              return;
            }
            final emailErr = _validateOptionalEmail(cleanEmail);
            if (emailErr != null) {
              AppToast.show(
                context,
                message: emailErr,
                tone: AppToastTone.danger,
              );
              return;
            }
            if ((routePrincipal || routeManagement || routeHod) &&
                cleanPhone.isEmpty) {
              AppToast.show(
                context,
                message:
                    'Enter a phone number to enable automatic SMS notifications.',
                tone: AppToastTone.danger,
              );
              return;
            }
            if (passwordCtrl.text.trim().isNotEmpty &&
                passwordCtrl.text.trim().length < 8) {
              AppToast.show(
                context,
                message: 'Temporary password must be at least 8 characters.',
                tone: AppToastTone.danger,
              );
              return;
            }
            final smsRoles = <String>[
              if (routePrincipal) 'principal',
              if (routeManagement) 'management',
              if (routeHod) 'hod',
            ];
            final res =
                await ref.read(adminRepositoryProvider).inviteStaffMember(
                      name: cleanName,
                      email: cleanEmail,
                      phone: cleanPhone.isEmpty
                          ? null
                          : (_normalizePhoneInput(cleanPhone) ?? cleanPhone),
                      designation: designationCtrl.text.trim(),
                      departmentCode: deptCode,
                      role: role,
                      smsRoutingRoles: smsRoles,
                      password: passwordCtrl.text.trim().isEmpty
                          ? null
                          : passwordCtrl.text.trim(),
                    );
            if (!context.mounted) return;
            res.fold(
              ok: (member) => Navigator.of(context).pop(member),
              err: (f) => AppToast.show(
                context,
                message: f.message,
                tone: AppToastTone.danger,
              ),
            );
          },
        ),
      ],
    );
    } finally {
      nameCtrl.dispose();
      designationCtrl.dispose();
      phoneCtrl.dispose();
      emailCtrl.dispose();
      passwordCtrl.dispose();
    }

    if (created != null && mounted) {
      setState(() {
        _filter = UserRoleType.staff;
        _selected = created;
      });
      _invalidateDirectoryAndSms();
      AppToast.show(
        this.context,
        message:
            'Added ${created.name} (${created.effectiveDesignationLabel}) & synced SMS routing.',
        tone: AppToastTone.success,
      );
    }
  }

  Future<void> _openKycDocModal(
    BuildContext context,
    UserDocumentItem doc, {
    required bool canEdit,
  }) async {
    final user = _selected;
    if (user == null) return;
    final staffDoc = StaffBookingDocument(
      id: doc.id,
      kind: doc.kind,
      filename: doc.fileName,
      mime: doc.fileName.toLowerCase().endsWith('.pdf')
          ? 'application/pdf'
          : 'image/webp',
      sizeBytes: 184320,
      status: doc.status,
      previewUrl: '',
      summaryNote:
          'Uploaded by ${user.name} (${user.organisationName ?? user.email}) for account verification.',
    );

    if (!canEdit) {
      await DocumentPreviewDialog.show(
        context,
        document: staffDoc,
        referenceCode: user.email,
        organiserName: user.name,
      );
      return;
    }

    await AppDialog.show<void>(
      context,
      icon: AppIcons.documentId,
      title: doc.fileName,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: context.space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: doc.status.wireValue,
                tone: doc.status == DocumentStatus.verified
                    ? StatusTone.success
                    : (doc.status == DocumentStatus.rejected
                        ? StatusTone.danger
                        : StatusTone.warning),
              ),
              Text(
                doc.kind.wireValue.replaceAll('_', ' '),
                style: context.text.caption.withColor(context.colors.inkMuted),
              ),
            ],
          ),
          SizedBox(height: context.space.md),
          LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, style: context.text.bodyLarge.semibold),
                Text(user.email, style: context.text.caption),
                if (user.organisationName != null)
                  Text(user.organisationName!, style: context.text.caption),
                SizedBox(height: context.space.sm),
                Text(
                  staffDoc.summaryNote ?? '',
                  style: context.text.body,
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Inspect file',
          leadingIcon: AppIcons.eye,
          onPressed: () {
            Navigator.of(context).pop();
            DocumentPreviewDialog.show(
              context,
              document: staffDoc,
              referenceCode: user.email,
              organiserName: user.name,
            );
          },
        ),
        if (doc.status != DocumentStatus.rejected)
          AppDestructiveButton(
            label: 'Reject',
            onPressed: () async {
              Navigator.of(context).pop();
              await _setDocStatus(doc, DocumentStatus.rejected);
            },
          ),
        if (doc.status != DocumentStatus.verified)
          AppPrimaryButton(
            label: 'Verify',
            leadingIcon: AppIcons.shieldCheck,
            onPressed: () async {
              Navigator.of(context).pop();
              await _setDocStatus(doc, DocumentStatus.verified);
            },
          ),
      ],
    );
  }

  Future<void> _setDocStatus(
    UserDocumentItem doc,
    DocumentStatus nextStatus,
  ) async {
    final user = _selected;
    if (user == null) return;
    final res = await ref.read(adminRepositoryProvider).verifyUserDocument(
          documentId: doc.id,
          verified: nextStatus == DocumentStatus.verified,
        );
    if (!mounted) return;
    res.fold(
      ok: (_) async {
        final updatedDocs = [
          for (final d in user.documents)
            if (d.id == doc.id) d.copyWith(status: nextStatus) else d,
        ];
        final nextUser = user.copyWith(
          documents: updatedDocs,
          isVerified: updatedDocs.any((d) => d.status == DocumentStatus.verified),
        );
        final updateRes =
            await ref.read(adminRepositoryProvider).updateUser(nextUser);
        if (!mounted) return;
        updateRes.fold(
          ok: (saved) {
            setState(() => _selected = saved);
            ref.invalidate(adminUsersProvider);
            AppToast.show(
              context,
              message: nextStatus == DocumentStatus.verified
                  ? '${doc.fileName} verified.'
                  : '${doc.fileName} rejected.',
              tone: nextStatus == DocumentStatus.verified
                  ? AppToastTone.success
                  : AppToastTone.warning,
            );
          },
          err: (f) => AppToast.show(
            context,
            message: f.message,
            tone: AppToastTone.danger,
          ),
        );
      },
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }
}

class _DetailInfoTile extends StatelessWidget {
  const _DetailInfoTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Container(
      padding: EdgeInsets.all(context.space.sm),
      decoration: BoxDecoration(
        color: c.ivory50,
        borderRadius: context.radii.smBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.caption.withColor(c.inkMuted)),
          const SizedBox(height: 2),
          Text(
            value,
            style: t.body.semibold.withColor(c.ink),
          ),
        ],
      ),
    );
  }
}
