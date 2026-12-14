import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin & Principal — Append-Only Audit Log with Diff Drawer & CSV Export (prompt 14 §3.9).
class AuditLogScreen extends ConsumerStatefulWidget {
  const AuditLogScreen({super.key});

  @override
  ConsumerState<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends ConsumerState<AuditLogScreen> {
  String _entityFilter = '';
  final TextEditingController _actionCtrl = TextEditingController();

  @override
  void dispose() {
    _actionCtrl.dispose();
    super.dispose();
  }

  void _openDiffDrawer(BuildContext context, AuditLogItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AppBottomSheet(
        title: item.action,
        subtitle:
            '${item.actorLabel} (${item.actorRole}) · ${item.createdAtLabel}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.summary, style: context.text.bodyLarge),
            SizedBox(height: context.space.md),
            Text(
              'Entity: ${item.entity} (${item.entityId})',
              style: context.text.caption.tabular,
            ),
            SizedBox(height: context.space.md),
            if (item.diffs.isEmpty)
              const EmptyStateView(
                title: 'No field-level diff recorded',
                message: 'This audit event recorded a state milestone.',
              )
            else
              DiffViewer(
                entries: [
                  for (final d in item.diffs)
                    DiffEntry(
                      field: d.field,
                      before: d.before,
                      after: d.after,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final filter = (
      entity: _entityFilter.isEmpty ? null : _entityFilter,
      action: _actionCtrl.text.trim().isEmpty ? null : _actionCtrl.text.trim(),
    );

    return AdminPermissionGate(
      viewPermission: PermissionCode.auditView,
      editPermission: PermissionCode.auditView,
      builder: (context, {required canEdit}) {
        final asyncLogs = ref.watch(auditLogsProvider(filter));
        return ListView(
          padding: EdgeInsets.all(s.lg),
          children: [
            PageHeader(
              title: 'Audit Log',
              description:
                  'Immutable chronological ledger of approvals, rule edits, pricing updates, and template publishes.',
              primaryAction: AppSecondaryButton(
                label: 'Export CSV',
                leadingIcon: AppIcons.download,
                onPressed: () async {
                  final res = await ref
                      .read(superAdminRepositoryProvider)
                      .exportAuditCsv();
                  if (!context.mounted) return;
                  await res.fold(
                    ok: (csv) async {
                      final saver = ref.read(deviceFileSaverProvider);
                      await saveBytesWithFilesToast(
                        context,
                        saver,
                        bytes: Uint8List.fromList(csv.codeUnits),
                        fileName: 'sjb_audit_log.csv',
                        mimeType: 'text/csv',
                        successLabel: 'Audit log CSV',
                      );
                    },
                    err: (f) async {
                      if (!context.mounted) return;
                      AppToast.show(
                        context,
                        message: f.message,
                        tone: AppToastTone.danger,
                      );
                    },
                  );
                },
              ),
            ),
            LinenCard(
              padding: EdgeInsets.all(s.md),
              child: Wrap(
                spacing: s.md,
                runSpacing: s.sm,
                children: [
                  SizedBox(
                    width: 240,
                    child: AppDropdown<String>(
                      label: 'Filter by area',
                      items: const [
                        '',
                        'booking',
                        'venue',
                        'invoice_template',
                        'setting',
                        'escalation_rule',
                      ],
                      value: _entityFilter,
                      itemLabel: (v) =>
                          v.isEmpty ? 'All entities' : v.replaceAll('_', ' '),
                      onChanged: (v) => setState(() => _entityFilter = v ?? ''),
                    ),
                  ),
                  SizedBox(
                    width: 280,
                    child: AppSearchField(
                      controller: _actionCtrl,
                      hintText: 'Filter by action...',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: s.md),
            StaffAsyncView<List<AuditLogItem>>(
              value: asyncLogs,
              onRetry: () => ref.invalidate(auditLogsProvider(filter)),
              data: (logs) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (logs.isNotEmpty) ...[
                    SummaryCard(
                      overline: 'Recent trail',
                      title: 'Latest governance milestones',
                      child: TimelineProgress(
                        steps: [
                          for (var i = 0; i < logs.take(4).length; i++)
                            TimelineStepData(
                              title: logs[i].summary,
                              subtitle:
                                  '${logs[i].actorLabel} (${logs[i].actorRole}) · ${logs[i].entity}',
                              timestamp: logs[i].createdAtLabel,
                              status: TimelineStepStatus.completed,
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: s.md),
                  ],
                  StaffDataTable<AuditLogItem>(
                    rows: logs,
                    onRowOpen: (item) => _openDiffDrawer(context, item),
                    columns: [
                      StaffTableColumn<AuditLogItem>(
                        label: 'When',
                        cellBuilder: (_, r) =>
                            Text(r.createdAtLabel, style: context.text.caption),
                      ),
                      StaffTableColumn<AuditLogItem>(
                        label: 'Who',
                        cellBuilder: (_, r) => Text(
                          '${r.actorLabel} (${r.actorRole})',
                          style: context.text.body.semibold,
                        ),
                      ),
                      StaffTableColumn<AuditLogItem>(
                        label: 'What happened',
                        flex: 2,
                        cellBuilder: (_, r) =>
                            Text(r.summary, style: context.text.body),
                      ),
                      StaffTableColumn<AuditLogItem>(
                        label: 'Entity',
                        cellBuilder: (_, r) => StatusPill(
                          label: r.entity,
                          tone: StatusTone.neutral,
                        ),
                      ),
                    ],
                    footer: PaginationFooter(
                      showingLabel: '${logs.length} entries shown',
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
