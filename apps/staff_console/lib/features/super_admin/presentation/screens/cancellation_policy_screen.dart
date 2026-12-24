import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Cancellation Tiers & Rescheduling Policy (prompt 14 §3.3).
class CancellationPolicyScreen extends ConsumerStatefulWidget {
  const CancellationPolicyScreen({super.key});

  @override
  ConsumerState<CancellationPolicyScreen> createState() =>
      _CancellationPolicyScreenState();
}

class _CancellationPolicyScreenState
    extends ConsumerState<CancellationPolicyScreen> {
  CancellationPolicyConfig? _draft;
  List<CancellationPreviewRow> _previewRows = const [];

  Future<void> _updatePreview(CancellationPolicyConfig cfg) async {
    final res = await ref
        .read(superAdminRepositoryProvider)
        .previewCancellation(cfg);
    if (!mounted) return;
    setState(() => _previewRows = res.getOrNull ?? const []);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.configCancellation,
      editPermission: PermissionCode.configCancellation,
      builder: (context, {required canEdit}) {
        final asyncCfg = ref.watch(cancellationPolicyProvider);
        return StaffAsyncView<CancellationPolicyConfig>(
          value: asyncCfg,
          onRetry: () => ref.invalidate(cancellationPolicyProvider),
          data: (cfg) {
            if (_draft == null) {
              _draft = cfg;
              _updatePreview(cfg);
            }
            final d = _draft!;
            final hasZeroFloor = d.tiers.any((t) => t.minHoursBefore == 0);

            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                const PageHeader(
                  title: 'Cancellation Tiers & Rescheduling',
                  description:
                      'Configure automatic refund percentages, non-refundable fees, and self-service rescheduling windows.',
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final tiersCard = LinenCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Refund tiers',
                                  style: context.text.h3,
                                ),
                              ),
                              if (canEdit)
                                AppSecondaryButton(
                                  label: 'Add tier',
                                  leadingIcon: AppIcons.plus,
                                  onPressed: () {
                                    final next = [
                                      ...d.tiers,
                                      const CancellationTierItem(
                                        minHoursBefore: 72,
                                        refundPercent: 75,
                                      ),
                                    ]..sort(
                                        (a, b) => b.minHoursBefore
                                            .compareTo(a.minHoursBefore),
                                      );
                                    final nextCfg = d.copyWith(tiers: next);
                                    setState(() => _draft = nextCfg);
                                    _updatePreview(nextCfg);
                                  },
                                ),
                            ],
                          ),
                          SizedBox(height: s.sm),
                          for (var i = 0; i < d.tiers.length; i++)
                            Container(
                              margin: EdgeInsets.only(bottom: s.xs),
                              padding: EdgeInsets.all(s.sm),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: context.radii.smBorder,
                                border: Border.all(color: c.line),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: AppTextField(
                                      label: 'Min hours before',
                                      enabled: canEdit,
                                      keyboardType: TextInputType.number,
                                      controller: TextEditingController(
                                        text: '${d.tiers[i].minHoursBefore}',
                                      ),
                                      onChanged: (v) {
                                        final hrs = int.tryParse(v);
                                        if (hrs == null) return;
                                        final list = [...d.tiers];
                                        list[i] = CancellationTierItem(
                                          minHoursBefore: hrs,
                                          refundPercent:
                                              list[i].refundPercent,
                                        );
                                        final nextCfg = d.copyWith(tiers: list);
                                        _draft = nextCfg;
                                        _updatePreview(nextCfg);
                                      },
                                    ),
                                  ),
                                  SizedBox(width: s.sm),
                                  Expanded(
                                    child: AppDropdown<int>(
                                      label: 'Refund %',
                                      items: const [0, 25, 50, 75, 100],
                                      value: d.tiers[i].refundPercent,
                                      enabled: canEdit,
                                      itemLabel: (p) => '$p%',
                                      onChanged: (p) {
                                        if (p == null) return;
                                        final list = [...d.tiers];
                                        list[i] = CancellationTierItem(
                                          minHoursBefore:
                                              list[i].minHoursBefore,
                                          refundPercent: p,
                                        );
                                        final nextCfg = d.copyWith(tiers: list);
                                        setState(() => _draft = nextCfg);
                                        _updatePreview(nextCfg);
                                      },
                                    ),
                                  ),
                                  if (canEdit && d.tiers[i].minHoursBefore != 0)
                                    AppIconButton(
                                      icon: AppIcons.trash,
                                      tooltip: 'Remove tier',
                                      color: c.danger,
                                      onPressed: () {
                                        final list = [...d.tiers]..removeAt(i);
                                        final nextCfg = d.copyWith(tiers: list);
                                        setState(() => _draft = nextCfg);
                                        _updatePreview(nextCfg);
                                      },
                                    ),
                                ],
                              ),
                            ),
                          if (!hasZeroFloor)
                            Text(
                              'Validation: At least one tier must cover 0 hours before event.',
                              style: context.text.caption.withColor(c.danger),
                            ),
                          SizedBox(height: s.md),
                          Text('Applies to', style: context.text.caption.semibold),
                          SizedBox(height: s.xs),
                          Wrap(
                            spacing: s.xs,
                            children: [
                              for (final line in const [
                                'rental',
                                'addons',
                                'cleaning',
                              ])
                                AppFilterChip(
                                  label: line,
                                  selected: d.appliesTo.contains(line),
                                  onSelected: (sel) {
                                    if (!canEdit) return;
                                    final next = Set<String>.from(d.appliesTo);
                                    if (sel) {
                                      next.add(line);
                                    } else {
                                      next.remove(line);
                                    }
                                    setState(
                                      () => _draft =
                                          d.copyWith(appliesTo: next.toList()),
                                    );
                                  },
                                ),
                            ],
                          ),
                          SizedBox(height: s.md),
                          AppCurrencyField(
                            label: 'Non-refundable processing fee',
                            initialPaise: d.nonRefundableFeePaise,
                            enabled: canEdit,
                            onChangedPaise: (p) {
                              final next =
                                  d.copyWith(nonRefundableFeePaise: p);
                              _draft = next;
                              _updatePreview(next);
                            },
                          ),
                          SizedBox(height: s.md),
                          ToggleWithDescription(
                            title: 'Allow renter rescheduling',
                            description:
                                'Renters can move dates once with >= ${d.rescheduleMinHoursBefore} hours notice.',
                            value: d.rescheduleAllowed,
                            enabled: canEdit,
                            onChanged: (v) => setState(
                              () =>
                                  _draft = d.copyWith(rescheduleAllowed: v),
                            ),
                          ),
                          if (canEdit) ...[
                            SizedBox(height: s.md),
                            AppPrimaryButton(
                              label: 'Save cancellation policy',
                              leadingIcon: AppIcons.check,
                              onPressed: !hasZeroFloor
                                  ? null
                                  : () async {
                                      final res = await ref
                                          .read(superAdminRepositoryProvider)
                                          .saveCancellationPolicy(_draft!);
                                      if (!context.mounted) return;
                                      res.fold(
                                        ok: (saved) {
                                          setState(() => _draft = saved);
                                          ref.invalidate(
                                            cancellationPolicyProvider,
                                          );
                                          AppToast.show(
                                            context,
                                            message:
                                                'Cancellation policy saved.',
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
                        ],
                      ),
                    );
                    final previewCard = SummaryCard(
                      overline: 'Live example table',
                      title: 'For a ₹40,000 booking',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final row in _previewRows)
                            Container(
                              padding: EdgeInsets.symmetric(vertical: s.sm),
                              decoration: BoxDecoration(
                                border:
                                    Border(bottom: BorderSide(color: c.line)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      row.scenarioLabel,
                                      style: context.text.body,
                                    ),
                                  ),
                                  SizedBox(width: s.md),
                                  Flexible(
                                    child: Text(
                                      '${row.refundPercent}% (${formatInrFromPaise(row.refundPaise)})',
                                      textAlign: TextAlign.right,
                                      style:
                                          context.text.body.semibold.tabular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          SizedBox(height: s.md),
                          Text(
                            'Staff-initiated cancellations refund ${d.staffInitiatedRefundPercent}%. Institute priority overrides refund ${d.institutePriorityRefundPercent}%.',
                            style: context.text.caption,
                          ),
                        ],
                      ),
                    );
                    if (constraints.maxWidth >= 920) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: tiersCard),
                          SizedBox(width: s.lg),
                          Expanded(flex: 5, child: previewCard),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        tiersCard,
                        SizedBox(height: s.lg),
                        previewCard,
                      ],
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
