import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Integrations & Adapter Health Status (prompt 14 §3.7).
class IntegrationsStatusScreen extends ConsumerWidget {
  const IntegrationsStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.configIntegrations,
      editPermission: PermissionCode.configIntegrations,
      builder: (context, {required canEdit}) {
        final asyncItems = ref.watch(integrationsStatusProvider);
        return StaffAsyncView<List<IntegrationHealthItem>>(
          value: asyncItems,
          onRetry: () => ref.invalidate(integrationsStatusProvider),
          data: (items) => ListView(
            padding: EdgeInsets.all(s.lg),
            children: [
              PageHeader(
                title: 'Integrations Status',
                description:
                    'Read-only health checks and active adapter modes. Secrets are never displayed.',
                primaryAction: AppSecondaryButton(
                  label: 'Refresh checks',
                  leadingIcon: AppIcons.refresh,
                  onPressed: () => ref.invalidate(integrationsStatusProvider),
                ),
              ),
              ResponsiveGrid(
                children: [
                  for (final item in items)
                    SummaryCard(
                      overline: item.lastCheckedLabel,
                      title: item.name,
                      trailing: StatusPill(
                        label: item.healthy ? 'Healthy' : 'Attention',
                        tone: item.healthy
                            ? StatusTone.success
                            : StatusTone.danger,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.modeLabel,
                            style: context.text.body.semibold,
                          ),
                          SizedBox(height: s.xs),
                          Text(item.guidance, style: context.text.caption),
                          if (item.key == 'storage' ||
                              item.key == 'email' ||
                              item.key == 'postgres') ...[
                            SizedBox(height: s.md),
                            AppSecondaryButton(
                              label: 'Run live test',
                              leadingIcon: AppIcons.check,
                              onPressed: () async {
                                final res = await ref
                                    .read(superAdminRepositoryProvider)
                                    .runIntegrationCheck(item.key);
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (msg) => AppToast.show(
                                    context,
                                    message: msg,
                                    tone: AppToastTone.success,
                                  ),
                                  err: (f) => AppToast.show(
                                    context,
                                    message: f.message,
                                    tone: AppToastTone.danger,
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
