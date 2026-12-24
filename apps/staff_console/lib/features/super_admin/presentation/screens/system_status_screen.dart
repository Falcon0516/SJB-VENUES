import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Background Jobs, Dead Letters & Backup Status (prompt 14 §3.10).
class SystemStatusScreen extends ConsumerWidget {
  const SystemStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.configIntegrations,
      editPermission: PermissionCode.configIntegrations,
      builder: (context, {required canEdit}) {
        final asyncSys = ref.watch(systemStatusProvider);
        return StaffAsyncView<SystemStatusSnapshot>(
          value: asyncSys,
          onRetry: () => ref.invalidate(systemStatusProvider),
          data: (sys) => ListView(
            padding: EdgeInsets.all(s.lg),
            children: [
              PageHeader(
                title: 'System & Background Jobs',
                description:
                    'Environment: ${sys.environment} · Version: ${sys.appVersion}',
                primaryAction: AppSecondaryButton(
                  label: 'Refresh',
                  leadingIcon: AppIcons.refresh,
                  onPressed: () => ref.invalidate(systemStatusProvider),
                ),
              ),
              ResponsiveGrid(
                expandedColumns: 4,
                children: [
                  KpiTile(
                    label: 'Queued jobs',
                    value: '${sys.queuedJobs}',
                    icon: AppIcons.clock,
                  ),
                  KpiTile(
                    label: 'Completed jobs',
                    value: '${sys.completedJobs}',
                    icon: AppIcons.checkCircle,
                  ),
                  KpiTile(
                    label: 'Failed / DLQ',
                    value: '${sys.failedJobs}',
                    icon: AppIcons.alert,
                  ),
                  KpiTile(
                    label: 'Last verified backup',
                    value: 'Healthy',
                    deltaLabel: sys.lastBackupLabel,
                    icon: AppIcons.shieldCheck,
                  ),
                ],
              ),
              SizedBox(height: s.lg),
              SummaryCard(
                overline: 'Scheduled automation',
                title: 'Background cron workers',
                child: Column(
                  children: [
                    for (final cron in sys.cronSchedules)
                      Container(
                        padding: EdgeInsets.symmetric(vertical: s.sm),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: c.line)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cron.name,
                                    style: context.text.body.semibold,
                                  ),
                                  Text(
                                    cron.description,
                                    style: context.text.caption,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: s.md),
                            StatusPill(
                              label: cron.schedule,
                              tone: StatusTone.info,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: s.lg),
              SummaryCard(
                overline: 'Dead-letter queue',
                title: 'Failed jobs requiring attention',
                child: sys.deadLetters.isEmpty
                    ? const EmptyStateView(
                        title: 'Dead-letter queue is empty',
                        message:
                            'All reminders, invoice PDFs, and webhook retries succeeded.',
                      )
                    : Column(
                        children: [
                          for (final d in sys.deadLetters)
                            Padding(
                              padding: EdgeInsets.only(bottom: s.xs),
                              child: InkWell(
                                onTap: () => AppDialog.show<void>(
                                  context,
                                  icon: AppIcons.alert,
                                  title: d.jobName,
                                  body: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppChoiceChip(
                                        label: 'Job ${d.jobId} · Copy',
                                        selected: false,
                                        onSelected: () => copyWithFeedback(
                                          context,
                                          d.jobId,
                                          label: 'Job ID copied',
                                        ),
                                      ),
                                      SizedBox(height: s.sm),
                                      Text(
                                        'Failed at: ${d.failedAt}',
                                        style: context.text.caption.tabular,
                                      ),
                                      SizedBox(height: s.xs),
                                      Container(
                                        width: double.infinity,
                                        padding: EdgeInsets.all(s.sm),
                                        decoration: BoxDecoration(
                                          color: c.dangerSoft,
                                          borderRadius: context.radii.smBorder,
                                        ),
                                        child: Text(
                                          d.error,
                                          style: context.text.caption
                                              .withColor(c.dangerInk),
                                        ),
                                      ),
                                    ],
                                  ),
                                  actions: [
                                    AppPrimaryButton(
                                      label: 'Close',
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                    ),
                                  ],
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
                                      AppIcon(
                                        AppIcons.alert,
                                        size: 18,
                                        color: c.dangerInk,
                                      ),
                                      SizedBox(width: s.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              d.jobName,
                                              style: context.text.body.semibold,
                                            ),
                                            Text(
                                              '${d.error} · ${d.failedAt}',
                                              style: context.text.caption,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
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
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
