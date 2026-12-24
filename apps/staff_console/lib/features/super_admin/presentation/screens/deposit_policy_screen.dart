import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Security Deposit Policy Wizard (prompt 14 §3.4).
class DepositPolicyScreen extends ConsumerStatefulWidget {
  const DepositPolicyScreen({super.key});

  @override
  ConsumerState<DepositPolicyScreen> createState() =>
      _DepositPolicyScreenState();
}

class _DepositPolicyScreenState extends ConsumerState<DepositPolicyScreen> {
  DepositPolicyConfig? _draft;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.configDeposit,
      editPermission: PermissionCode.configDeposit,
      builder: (context, {required canEdit}) {
        final asyncCfg = ref.watch(depositPolicyProvider);
        return StaffAsyncView<DepositPolicyConfig>(
          value: asyncCfg,
          onRetry: () => ref.invalidate(depositPolicyProvider),
          data: (cfg) {
            _draft ??= cfg;
            final d = _draft!;
            final exampleOrg = d.estimateDepositPaise(
              rentalPaise: 3712500,
              isOrganisation: true,
            );

            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                const PageHeader(
                  title: 'Security Deposit Policy',
                  description:
                      'Refundable deposit rules held untaxed until post-event inspection.',
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final formCard = LinenCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ToggleWithDescription(
                            title: 'Collect refundable security deposit',
                            description:
                                'Shown as a separate untaxed line on the price breakdown and invoice.',
                            value: d.enabled,
                            enabled: canEdit,
                            onChanged: (v) =>
                                setState(() => _draft = d.copyWith(enabled: v)),
                          ),
                          SizedBox(height: s.sm),
                          AppDropdown<DepositMode>(
                            label: 'Calculation mode',
                            items: DepositMode.values,
                            value: d.mode,
                            enabled: canEdit && d.enabled,
                            itemLabel: (m) => switch (m) {
                              DepositMode.fixed => 'Fixed amount',
                              DepositMode.percentOfRental =>
                                'Percentage of rental',
                              DepositMode.perVenue => 'Per-venue override',
                            },
                            onChanged: (m) {
                              if (m != null) {
                                setState(() => _draft = d.copyWith(mode: m));
                              }
                            },
                          ),
                          SizedBox(height: s.sm),
                          if (d.mode == DepositMode.fixed ||
                              d.mode == DepositMode.perVenue)
                            AppCurrencyField(
                              label: 'Default deposit amount',
                              initialPaise: d.fixedPaise,
                              enabled: canEdit && d.enabled,
                              onChangedPaise: (p) => setState(
                                () => _draft = d.copyWith(fixedPaise: p),
                              ),
                            )
                          else ...[
                            AppDropdown<int>(
                              label: 'Deposit percentage',
                              items: const [5, 10, 15, 20, 25],
                              value: d.percent,
                              enabled: canEdit && d.enabled,
                              itemLabel: (p) => '$p% of rental',
                              onChanged: (p) {
                                if (p != null) {
                                  setState(
                                    () => _draft = d.copyWith(percent: p),
                                  );
                                }
                              },
                            ),
                            SizedBox(height: s.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: AppCurrencyField(
                                    label: 'Minimum deposit',
                                    initialPaise: d.minPaise,
                                    enabled: canEdit && d.enabled,
                                    onChangedPaise: (p) => setState(
                                      () => _draft = d.copyWith(minPaise: p),
                                    ),
                                  ),
                                ),
                                SizedBox(width: s.sm),
                                Expanded(
                                  child: AppCurrencyField(
                                    label: 'Maximum deposit',
                                    initialPaise: d.maxPaise,
                                    enabled: canEdit && d.enabled,
                                    onChangedPaise: (p) => setState(
                                      () => _draft = d.copyWith(maxPaise: p),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          SizedBox(height: s.sm),
                          AppDropdown<int>(
                            label: 'Eligible for release after event ends',
                            items: const [24, 48, 72, 120],
                            value: d.releaseAfterHours,
                            enabled: canEdit && d.enabled,
                            itemLabel: (h) => '$h hours',
                            onChanged: (h) {
                              if (h != null) {
                                setState(
                                  () => _draft =
                                      d.copyWith(releaseAfterHours: h),
                                );
                              }
                            },
                          ),
                          SizedBox(height: s.sm),
                          ToggleWithDescription(
                            title: 'Allow itemised deductions on release',
                            description:
                                'Finance can record damages/overtime deductions with mandatory reason.',
                            value: d.allowDeductions,
                            enabled: canEdit && d.enabled,
                            onChanged: (v) => setState(
                              () => _draft = d.copyWith(allowDeductions: v),
                            ),
                          ),
                          if (canEdit) ...[
                            SizedBox(height: s.md),
                            AppPrimaryButton(
                              label: 'Save deposit policy',
                              leadingIcon: AppIcons.check,
                              onPressed: () async {
                                final res = await ref
                                    .read(superAdminRepositoryProvider)
                                    .saveDepositPolicy(_draft!);
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (saved) {
                                    setState(() => _draft = saved);
                                    ref.invalidate(depositPolicyProvider);
                                    AppToast.show(
                                      context,
                                      message: 'Deposit policy updated.',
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
                    final previewCard = PlasterCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LIVE EXAMPLE',
                            style: context.text.overline
                                .withColor(context.colors.brass500),
                          ),
                          SizedBox(height: s.xs),
                          Text(
                            'For a ₹37,125 booking the deposit is ${formatInrFromPaise(exampleOrg)}',
                            style: context.text.h2
                                .withColor(context.colors.onNavy),
                          ),
                          SizedBox(height: s.md),
                          Text(
                            'Released by Finance ${d.releaseAfterHours} hours after event completion. Not subject to GST.',
                            style: context.text.body
                                .withColor(context.colors.onNavyMuted),
                          ),
                        ],
                      ),
                    );
                    if (constraints.maxWidth >= 880) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: formCard),
                          SizedBox(width: s.lg),
                          Expanded(flex: 5, child: previewCard),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        formCard,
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
