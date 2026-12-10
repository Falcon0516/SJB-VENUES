import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/admin/presentation/widgets/venue_booking_mode_panel.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Approval Flows & Policies Wizard (prompt 14 §3.2).
class ApprovalPoliciesScreen extends ConsumerStatefulWidget {
  const ApprovalPoliciesScreen({super.key});

  @override
  ConsumerState<ApprovalPoliciesScreen> createState() =>
      _ApprovalPoliciesScreenState();
}

class _ApprovalPoliciesScreenState
    extends ConsumerState<ApprovalPoliciesScreen> {
  ApprovalPolicySummary? _selected;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.configApprovalWorkflows,
      editPermission: PermissionCode.configApprovalWorkflows,
      builder: (context, {required canEdit}) {
        final asyncPolicies = ref.watch(superAdminPoliciesProvider);
        return StaffAsyncView<List<ApprovalPolicySummary>>(
          value: asyncPolicies,
          onRetry: () => ref.invalidate(superAdminPoliciesProvider),
          data: (policies) {
            _selected ??= policies.isNotEmpty ? policies.first : null;
            return MasterDetail(
              master: ListView(
                padding: EdgeInsets.all(s.md),
                children: [
                  Text('Approval flows', style: context.text.h2),
                  SizedBox(height: s.xs),
                  Text(
                    'Reusable approval workflows attached per venue.',
                    style: context.text.caption.withColor(c.inkMuted),
                  ),
                  if (canEdit) ...[
                    SizedBox(height: s.md),
                    AppPrimaryButton(
                      label: 'Create approval flow',
                      leadingIcon: AppIcons.plus,
                      onPressed: () async {
                        final created =
                            await showCreateApprovalFlowWizard(context);
                        if (created == null || !context.mounted) return;
                        final res = await ref
                            .read(superAdminRepositoryProvider)
                            .saveApprovalPolicy(
                              created.copyWith(
                                id: 'new-${DateTime.now().microsecondsSinceEpoch}',
                              ),
                            );
                        if (!context.mounted) return;
                        res.fold(
                          ok: (saved) {
                            setState(() => _selected = saved);
                            ref.invalidate(superAdminPoliciesProvider);
                          },
                          err: (_) {},
                        );
                      },
                    ),
                  ],
                  SizedBox(height: s.md),
                  for (final p in policies)
                    Padding(
                      padding: EdgeInsets.only(bottom: s.xs),
                      child: InkWell(
                        onTap: () => setState(() => _selected = p),
                        borderRadius: context.radii.mdBorder,
                        child: Container(
                          padding: EdgeInsets.all(s.md),
                          decoration: BoxDecoration(
                            color: _selected?.id == p.id
                                ? c.brass100.withValues(alpha: 0.5)
                                : c.surface,
                            borderRadius: context.radii.mdBorder,
                            border: Border.all(
                              color:
                                  _selected?.id == p.id ? c.brass500 : c.line,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.name,
                                      style: context.text.body.semibold,
                                    ),
                                  ),
                                  if (p.isDefault)
                                    const StatusPill(
                                      label: 'Default',
                                      tone: StatusTone.brass,
                                    ),
                                ],
                              ),
                              SizedBox(height: s.xxs),
                              Text(
                                'Used by ${formatPlural(p.usedByVenueCount, 'venue')} · Pay ${p.paymentDeadlineHours}h · SLA ${p.slaHours}h',
                                style: context.text.caption.tabular,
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
                      title: 'Select an approval flow',
                      message: 'Choose a policy to view or adjust its steps.',
                    )
                  : ListView(
                      padding: EdgeInsets.all(s.lg),
                      children: [
                        PageHeader(
                          title: _selected!.name,
                          description: _selected!.modeShortDescription,
                        ),
                        LinenCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Visual step flow',
                                style: context.text.overline,
                              ),
                              SizedBox(height: s.xs),
                              Wrap(
                                spacing: s.xs,
                                runSpacing: s.xs,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  for (var i = 0;
                                      i < _selected!.flowStepsDiagram.length;
                                      i++) ...[
                                    StatusPill(
                                      label: _selected!.flowStepsDiagram[i],
                                      tone: StatusTone.info,
                                    ),
                                    if (i <
                                        _selected!.flowStepsDiagram.length - 1)
                                      AppIcon(
                                        AppIcons.chevronRight,
                                        size: 16,
                                        color: c.inkMuted,
                                      ),
                                  ],
                                ],
                              ),
                              SizedBox(height: s.md),
                              Text(
                                _selected!.plainSummaryForVenue('assigned venues'),
                                style: context.text.body.semibold,
                              ),
                              SizedBox(height: s.md),
                              ResponsiveGrid(
                                children: [
                                  AppDropdown<int>(
                                    label: 'Review SLA target',
                                    items: const [24, 48, 72],
                                    value: _selected!.slaHours,
                                    enabled: canEdit,
                                    itemLabel: (h) => '$h hours',
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(
                                          () => _selected =
                                              _selected!.copyWith(slaHours: v),
                                        );
                                      }
                                    },
                                  ),
                                  AppDropdown<int>(
                                    label: 'Auto-expire if unanswered',
                                    items: const [48, 72, 120, 168],
                                    value: _selected!.autoExpireHours,
                                    enabled: canEdit,
                                    itemLabel: (h) => '$h hours',
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(
                                          () => _selected = _selected!
                                              .copyWith(autoExpireHours: v),
                                        );
                                      }
                                    },
                                  ),
                                  AppDropdown<int>(
                                    label: 'Payment deadline',
                                    items: const [12, 24, 48, 72],
                                    value: _selected!.paymentDeadlineHours,
                                    enabled: canEdit,
                                    itemLabel: (h) => '$h hours',
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(
                                          () => _selected = _selected!.copyWith(
                                            paymentDeadlineHours: v,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                              SizedBox(height: s.sm),
                              ToggleWithDescription(
                                title: 'Any approver can reject outright',
                                description:
                                    'When enabled, a rejection ends the request immediately.',
                                value: _selected!.rejectByAny,
                                enabled: canEdit,
                                onChanged: (v) => setState(
                                  () => _selected =
                                      _selected!.copyWith(rejectByAny: v),
                                ),
                              ),
                              ToggleWithDescription(
                                title: 'Default approval flow',
                                description:
                                    'Pre-selected when creating new venues.',
                                value: _selected!.isDefault,
                                enabled: canEdit,
                                onChanged: (v) => setState(
                                  () => _selected =
                                      _selected!.copyWith(isDefault: v),
                                ),
                              ),
                              if (canEdit) ...[
                                SizedBox(height: s.md),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: AppPrimaryButton(
                                    label: 'Save approval flow',
                                    leadingIcon: AppIcons.check,
                                    onPressed: () async {
                                      final res = await ref
                                          .read(superAdminRepositoryProvider)
                                          .saveApprovalPolicy(_selected!);
                                      if (!context.mounted) return;
                                      res.fold(
                                        ok: (saved) {
                                          setState(() => _selected = saved);
                                          ref.invalidate(
                                            superAdminPoliciesProvider,
                                          );
                                          AppToast.show(
                                            context,
                                            message:
                                                'Saved "${saved.name}".',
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
                                ),
                              ],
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
}
