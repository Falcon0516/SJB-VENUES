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

/// Admin Panel — Renters & Staff Accounts Management (prompt 14 §2.8).
class UsersAdminScreen extends ConsumerStatefulWidget {
  const UsersAdminScreen({super.key});

  @override
  ConsumerState<UsersAdminScreen> createState() => _UsersAdminScreenState();
}

class _UsersAdminScreenState extends ConsumerState<UsersAdminScreen> {
  UserRoleType _filter = UserRoleType.renter;
  AdminUserAccount? _selected;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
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
            final filtered =
                allUsers.where((u) => u.roleType == _filter).toList();
            if (_selected == null ||
                !filtered.any((u) => u.id == _selected!.id)) {
              _selected = filtered.isNotEmpty ? filtered.first : null;
            }

            return MasterDetail(
              master: ListView(
                padding: EdgeInsets.all(s.md),
                children: [
                  Text('Users & staff accounts', style: context.text.h2),
                  SizedBox(height: s.sm),
                  AppSegmentedControl<UserRoleType>(
                    segments: const {
                      UserRoleType.renter: 'Renters',
                      UserRoleType.staff: 'Staff',
                    },
                    selected: _filter,
                    onChanged: (v) => setState(() {
                      _filter = v;
                      _selected = null;
                    }),
                  ),
                  if (_filter == UserRoleType.staff && canEdit) ...[
                    SizedBox(height: s.sm),
                    AppPrimaryButton(
                      label: 'Invite staff member',
                      leadingIcon: AppIcons.userPlus,
                      onPressed: () => _inviteStaff(context),
                    ),
                  ],
                  SizedBox(height: s.md),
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
                                ? context.colors.brass100.withValues(alpha: 0.5)
                                : context.colors.surface,
                            borderRadius: context.radii.mdBorder,
                            border: Border.all(
                              color: _selected?.id == u.id
                                  ? context.colors.brass500
                                  : context.colors.line,
                            ),
                          ),
                          child: Row(
                            children: [
                              AppAvatar(
                                name: u.name,
                                verified: u.isVerified,
                                size: 36,
                              ),
                              SizedBox(width: s.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      u.name,
                                      style: context.text.body.semibold,
                                    ),
                                    Text(
                                      u.roleType == UserRoleType.staff
                                          ? (u.staffRole?.wireValue ?? 'staff')
                                          : (u.organisationName ?? u.email),
                                      style: context.text.caption,
                                    ),
                                  ],
                                ),
                              ),
                              if (u.isBlocked)
                                const StatusPill(
                                  label: 'Blocked',
                                  tone: StatusTone.danger,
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
                      title: 'Select a user',
                      message: 'Choose a user account to inspect or manage.',
                    )
                  : ListView(
                      padding: EdgeInsets.all(s.lg),
                      children: [
                        PageHeader(
                          title: _selected!.name,
                          description:
                              '${_selected!.email} · ${_selected!.phone}',
                          primaryAction: StatusPill(
                            label: _selected!.isBlocked
                                ? 'Blocked'
                                : (_selected!.isVerified
                                    ? 'Verified'
                                    : 'Unverified'),
                            tone: _selected!.isBlocked
                                ? StatusTone.danger
                                : StatusTone.success,
                          ),
                        ),
                        LinenCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_selected!.roleType == UserRoleType.staff) ...[
                                AppDropdown<StaffRoleName>(
                                  label: 'Assigned staff role',
                                  items: StaffRoleName.values,
                                  value: _selected!.staffRole,
                                  enabled: canEdit && canChangeRole,
                                  helperText: canChangeRole
                                      ? 'Role permissions are configured under Setup → Roles & permissions.'
                                      : 'Only Super Admin can change staff roles.',
                                  itemLabel: (r) =>
                                      r.wireValue.replaceAll('_', ' ').toUpperCase(),
                                  onChanged: (role) async {
                                    if (role == null) return;
                                    final updated =
                                        _selected!.copyWith(staffRole: role);
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .updateUser(updated);
                                    setState(() => _selected = updated);
                                    ref.invalidate(adminUsersProvider);
                                  },
                                ),
                                SizedBox(height: s.md),
                              ],
                                if (_selected!.documents.isNotEmpty) ...[
                                Text(
                                  'Verification documents',
                                  style: context.text.h3,
                                ),
                                SizedBox(height: s.xs),
                                for (final doc in _selected!.documents)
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
                                          color: context.colors.surface,
                                          borderRadius: context.radii.smBorder,
                                          border: Border.all(
                                            color: context.colors.line,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 36,
                                              height: 36,
                                              decoration: BoxDecoration(
                                                color: context.colors.ivory100,
                                                borderRadius:
                                                    context.radii.smBorder,
                                              ),
                                              child: Center(
                                                child: AppIcon(
                                                  AppIcons.file,
                                                  size: 18,
                                                  color:
                                                      context.colors.navy900,
                                                ),
                                              ),
                                            ),
                                            SizedBox(width: s.sm),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    doc.fileName,
                                                    style: context
                                                        .text.body.semibold,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  Text(
                                                    doc.kind.wireValue
                                                        .replaceAll('_', ' '),
                                                    style: context.text.caption
                                                        .withColor(
                                                      context.colors.inkMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            StatusPill(
                                              label: doc.status.wireValue,
                                              tone: doc.status ==
                                                      DocumentStatus.verified
                                                  ? StatusTone.success
                                                  : (doc.status ==
                                                          DocumentStatus.rejected
                                                      ? StatusTone.danger
                                                      : StatusTone.warning),
                                            ),
                                            SizedBox(width: s.xs),
                                            AppIcon(
                                              AppIcons.chevronRight,
                                              size: 16,
                                              color: context.colors.inkMuted,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                SizedBox(height: s.md),
                              ],
                              if (canEdit)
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
                                            .revokeUserSessions(_selected!.id);
                                        if (!context.mounted) return;
                                        res.fold(
                                          ok: (msg) => AppToast.show(
                                            context,
                                            message: msg,
                                          ),
                                          err: (f) => AppToast.show(
                                            context,
                                            message: f.message,
                                            tone: AppToastTone.danger,
                                          ),
                                        );
                                      },
                                    ),
                                    AppDestructiveButton(
                                      label: _selected!.isBlocked
                                          ? 'Unblock account'
                                          : 'Block account',
                                      leadingIcon: AppIcons.lock,
                                      onPressed: () =>
                                          _toggleBlock(context, _selected!),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
            );
          },
        );
      },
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
                ? 'Restores sign-in and booking access.'
                : 'Prevents signing in and creating new bookings. Reason is required for the audit log.',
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
    await ref.read(adminRepositoryProvider).updateUser(next);
    setState(() => _selected = next);
    ref.invalidate(adminUsersProvider);
  }

  Future<void> _inviteStaff(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    var role = StaffRoleName.venueCoordinator;

    final ok = await AppDialog.show<bool>(
      context,
      title: 'Invite staff account',
      icon: AppIcons.userPlus,
      body: StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(controller: nameCtrl, label: 'Full name'),
            SizedBox(height: ctx.space.sm),
            AppTextField(controller: emailCtrl, label: 'Staff email (@sjbit.edu.in)'),
            SizedBox(height: ctx.space.sm),
            AppDropdown<StaffRoleName>(
              label: 'Role',
              items: StaffRoleName.values
                  .where((r) => r != StaffRoleName.administration)
                  .toList(growable: false),
              value: role,
              itemLabel: (r) => r.wireValue,
              onChanged: (r) {
                if (r != null) setModalState(() => role = r);
              },
            ),
          ],
        ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppPrimaryButton(
          label: 'Send invite',
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );

    if ((ok ?? false) && nameCtrl.text.trim().isNotEmpty && context.mounted) {
      await ref.read(adminRepositoryProvider).inviteStaffMember(
            name: nameCtrl.text.trim(),
            email: emailCtrl.text.trim(),
            role: role,
          );
      ref.invalidate(adminUsersProvider);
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
        await ref.read(adminRepositoryProvider).updateUser(nextUser);
        if (!mounted) return;
        setState(() => _selected = nextUser);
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
  }
}
