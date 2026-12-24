import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Guided Escalation Rules Builder & Live Rule Tester (prompt 14 §3.1).
class EscalationRulesScreen extends ConsumerStatefulWidget {
  const EscalationRulesScreen({super.key});

  @override
  ConsumerState<EscalationRulesScreen> createState() =>
      _EscalationRulesScreenState();
}

class _EscalationRulesScreenState extends ConsumerState<EscalationRulesScreen> {
  EscalationRuleItem? _editing;

  // Rule tester state
  String _testVenueId = 'ven-main-auditorium';
  RenterCategory _testRenterType = RenterCategory.externalOrganisation;
  int _testAttendees = 600;
  double _testHours = 6;
  int _testTotalPaise = 4880800;
  int _testDaysAhead = 5;
  bool _testWeekend = true;
  EscalationTestResult? _testResult;

  Future<void> _runTest() async {
    final res = await ref.read(superAdminRepositoryProvider).testEscalation(
          venueId: _testVenueId,
          renterType: _testRenterType,
          attendees: _testAttendees,
          durationHours: _testHours,
          totalPaise: _testTotalPaise,
          daysAhead: _testDaysAhead,
          isWeekend: _testWeekend,
        );
    if (!mounted) return;
    setState(() => _testResult = res.getOrNull);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.configEscalation,
      editPermission: PermissionCode.configEscalation,
      builder: (context, {required canEdit}) {
        final asyncRules = ref.watch(escalationRulesProvider);
        final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const [];
        final policies =
            ref.watch(superAdminPoliciesProvider).valueOrNull ?? const [];

        return StaffAsyncView<List<EscalationRuleItem>>(
          value: asyncRules,
          onRetry: () => ref.invalidate(escalationRulesProvider),
          data: (rules) {
            _editing ??= rules.isNotEmpty ? rules.first : null;
            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                PageHeader(
                  title: 'Escalation Rules',
                  description:
                      'Decide automatically when a venue request must be flagged "Needs Principal".',
                  primaryAction: canEdit
                      ? AppPrimaryButton(
                          label: 'New rule',
                          leadingIcon: AppIcons.plus,
                          onPressed: () => setState(() {
                            _editing = EscalationRuleItem(
                              id: 'new-${DateTime.now().microsecondsSinceEpoch}',
                              name: 'Attendance above 300',
                              match: EscalationMatchMode.all,
                              conditions: const [
                                EscalationConditionItem(
                                  field: EscalationField.attendees,
                                  op: EscalationOperator.gt,
                                  value: 300,
                                ),
                              ],
                              requiresRole: 'principal',
                              blockAdminOnly: true,
                              priority: (rules.length + 1) * 10,
                              isActive: true,
                            );
                          }),
                        )
                      : null,
                ),
                Container(
                  padding: EdgeInsets.all(s.sm),
                  decoration: BoxDecoration(
                    color: c.ivory100,
                    borderRadius: context.radii.smBorder,
                    border: Border.all(color: c.line),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.info, size: 16, color: c.inkMuted),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(
                          'Changes apply to new requests only and never affect already-submitted bookings.',
                          style: context.text.caption,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: s.lg),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final leftColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SummaryCard(
                          overline: 'Active rules',
                          title: 'Priority order',
                          child: ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            itemCount: rules.length,
                            onReorderItem: (oldIdx, newIdx) async {
                              if (!canEdit) return;
                              final next = List<EscalationRuleItem>.from(rules);
                              final moved = next.removeAt(oldIdx);
                              next.insert(newIdx, moved);
                              await ref
                                  .read(superAdminRepositoryProvider)
                                  .saveEscalationRule(
                                    moved.copyWith(priority: (newIdx + 1) * 10),
                                  );
                              ref.invalidate(escalationRulesProvider);
                            },
                            itemBuilder: (context, idx) {
                              final r = rules[idx];
                              final selected = _editing?.id == r.id;
                              return InkWell(
                                key: ValueKey(r.id),
                                onTap: () => setState(() => _editing = r),
                                child: Container(
                                  margin: EdgeInsets.only(bottom: s.xs),
                                  padding: EdgeInsets.all(s.sm),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? c.brass100.withValues(alpha: 0.5)
                                        : c.surface,
                                    borderRadius: context.radii.smBorder,
                                    border: Border.all(
                                      color: selected ? c.brass500 : c.line,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      if (canEdit) ...[
                                        ReorderableDragStartListener(
                                          index: idx,
                                          child: Padding(
                                            padding: EdgeInsets.only(
                                              right: s.xs,
                                              top: s.xxs,
                                              bottom: s.xxs,
                                            ),
                                            child: AppIcon(
                                              AppIcons.dragHandle,
                                              size: 16,
                                              color: c.inkMuted,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: s.xxs),
                                      ],
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              r.name,
                                              style: context.text.body.semibold,
                                            ),
                                            Text(
                                              r.plainSummary,
                                              style: context.text.caption,
                                            ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(width: s.sm),
                                      StatusPill(
                                        label: r.isActive ? 'On' : 'Paused',
                                        tone: r.isActive
                                            ? StatusTone.success
                                            : StatusTone.neutral,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        if (_editing != null) ...[
                          SizedBox(height: s.md),
                          _buildRuleEditor(
                            context,
                            _editing!,
                            policies: policies,
                            canEdit: canEdit,
                          ),
                        ],
                      ],
                    );
                    final testerCard = _buildRuleTester(context, venues);

                    if (constraints.maxWidth >= 920) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: leftColumn),
                          SizedBox(width: s.lg),
                          Expanded(flex: 5, child: testerCard),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        leftColumn,
                        SizedBox(height: s.lg),
                        testerCard,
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

  Widget _buildRuleEditor(
    BuildContext context,
    EscalationRuleItem rule, {
    required List<ApprovalPolicySummary> policies,
    required bool canEdit,
  }) {
    final s = context.space;
    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Guided rule editor', style: context.text.h3),
          SizedBox(height: s.sm),
          AppTextField(
            label: 'Rule name',
            enabled: canEdit,
            controller: TextEditingController(text: rule.name),
            onChanged: (v) => _editing = rule.copyWith(name: v),
          ),
          SizedBox(height: s.sm),
          AppDropdown<EscalationMatchMode>(
            label: 'Condition matching',
            items: EscalationMatchMode.values,
            value: rule.match,
            enabled: canEdit,
            itemLabel: (m) => m == EscalationMatchMode.all
                ? 'Match ALL conditions below'
                : 'Match ANY condition below',
            onChanged: (m) {
              if (m != null) setState(() => _editing = rule.copyWith(match: m));
            },
          ),
          SizedBox(height: s.sm),
          for (var i = 0; i < rule.conditions.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: s.xs),
              child: RuleBuilderRow(
                fieldLabel: rule.conditions[i].fieldLabel,
                operatorLabel: rule.conditions[i].opLabel,
                valueLabel: rule.conditions[i].formattedValue,
                onTapEdit: canEdit
                    ? () => _editConditionDialog(context, rule, i)
                    : null,
                onRemove: () {
                  if (!canEdit || rule.conditions.length <= 1) return;
                  final next = [...rule.conditions]..removeAt(i);
                  setState(() => _editing = rule.copyWith(conditions: next));
                },
              ),
            ),
          if (canEdit)
            Align(
              alignment: Alignment.centerLeft,
              child: AppTextButton(
                label: 'Add condition',
                leadingIcon: AppIcons.plus,
                onPressed: () {
                  final next = [
                    ...rule.conditions,
                    const EscalationConditionItem(
                      field: EscalationField.attendees,
                      op: EscalationOperator.gt,
                      value: 300,
                    ),
                  ];
                  setState(() => _editing = rule.copyWith(conditions: next));
                },
              ),
            ),
          SizedBox(height: s.sm),
          ToggleWithDescription(
            title: 'Administration alone cannot approve',
            description:
                'Requires Principal sign-off even if the venue uses an "either" policy.',
            value: rule.blockAdminOnly,
            enabled: canEdit,
            onChanged: (v) =>
                setState(() => _editing = rule.copyWith(blockAdminOnly: v)),
          ),
          if (policies.isNotEmpty) ...[
            SizedBox(height: s.xs),
            AppDropdown<String>(
              label: 'Override approval flow (optional)',
              items: ['none', for (final p in policies) p.id],
              value: rule.forcePolicyId ?? 'none',
              enabled: canEdit,
              itemLabel: (id) => id == 'none'
                  ? 'Keep venue’s default flow'
                  : policies.firstWhere((p) => p.id == id).name,
              onChanged: (v) {
                if (v == null) return;
                setState(
                  () => _editing = v == 'none'
                      ? rule.copyWith(clearForcePolicy: true)
                      : rule.copyWith(forcePolicyId: v),
                );
              },
            ),
          ],
          SizedBox(height: s.md),
          if (canEdit)
            Wrap(
              spacing: s.sm,
              children: [
                AppPrimaryButton(
                  label: 'Save rule',
                  leadingIcon: AppIcons.check,
                  onPressed: () async {
                    final res = await ref
                        .read(superAdminRepositoryProvider)
                        .saveEscalationRule(_editing!);
                    if (!context.mounted) return;
                    res.fold(
                      ok: (saved) {
                        setState(() => _editing = saved);
                        ref.invalidate(escalationRulesProvider);
                        AppToast.show(
                          context,
                          message: 'Saved rule "${saved.name}".',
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
                if (!rule.id.startsWith('new-'))
                  AppDestructiveButton(
                    label: 'Delete rule',
                    leadingIcon: AppIcons.trash,
                    onPressed: () async {
                      await ref
                          .read(superAdminRepositoryProvider)
                          .deleteEscalationRule(rule.id);
                      if (!context.mounted) return;
                      setState(() => _editing = null);
                      ref.invalidate(escalationRulesProvider);
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _editConditionDialog(
    BuildContext context,
    EscalationRuleItem rule,
    int index,
  ) async {
    var cond = rule.conditions[index];
    final valCtrl = TextEditingController(text: '${cond.value ?? ''}');

    final updated = await AppDialog.show<EscalationConditionItem>(
      context,
      title: 'Edit condition',
      icon: AppIcons.rules,
      body: StatefulBuilder(
        builder: (ctx, setModalState) {
          final s = ctx.space;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDropdown<EscalationField>(
                label: 'When field',
                items: EscalationField.values,
                value: cond.field,
                itemLabel: (f) => EscalationConditionItem(
                  field: f,
                  op: cond.op,
                  value: cond.value,
                ).fieldLabel,
                onChanged: (f) {
                  if (f != null) {
                    setModalState(
                      () => cond = EscalationConditionItem(
                        field: f,
                        op: cond.op,
                        value: cond.value,
                      ),
                    );
                  }
                },
              ),
              SizedBox(height: s.sm),
              AppDropdown<EscalationOperator>(
                label: 'Operator',
                items: EscalationOperator.values,
                value: cond.op,
                itemLabel: (op) => EscalationConditionItem(
                  field: cond.field,
                  op: op,
                  value: cond.value,
                ).opLabel,
                onChanged: (op) {
                  if (op != null) {
                    setModalState(
                      () => cond = EscalationConditionItem(
                        field: cond.field,
                        op: op,
                        value: cond.value,
                      ),
                    );
                  }
                },
              ),
              SizedBox(height: s.sm),
              AppTextField(
                controller: valCtrl,
                label: 'Comparison value',
              ),
            ],
          );
        },
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Apply',
          onPressed: () {
            final raw = valCtrl.text.trim();
            final parsed = int.tryParse(raw) ??
                (raw.toLowerCase() == 'true'
                    ? true
                    : (raw.toLowerCase() == 'false' ? false : raw));
            Navigator.of(context).pop(
              EscalationConditionItem(
                field: cond.field,
                op: cond.op,
                value: parsed,
              ),
            );
          },
        ),
      ],
    );

    if (updated != null) {
      final list = [...rule.conditions];
      list[index] = updated;
      setState(() => _editing = rule.copyWith(conditions: list));
    }
  }

  Widget _buildRuleTester(BuildContext context, List<AdminVenueItem> venues) {
    final s = context.space;
    final c = context.colors;

    return SummaryCard(
      overline: 'Live Rule Tester',
      title: 'If a request looks like this, what happens?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (venues.isNotEmpty)
            AppDropdown<String>(
              label: 'Venue',
              items: [for (final v in venues) v.id],
              value: venues.any((v) => v.id == _testVenueId)
                  ? _testVenueId
                  : venues.first.id,
              itemLabel: (id) => venues.firstWhere((v) => v.id == id).name,
              onChanged: (v) {
                if (v != null) setState(() => _testVenueId = v);
              },
            ),
          SizedBox(height: s.sm),
          AppDropdown<RenterCategory>(
            label: 'Renter type',
            items: const [
              RenterCategory.externalOrganisation,
              RenterCategory.externalIndividual,
            ],
            value: _testRenterType,
            itemLabel: (r) => r == RenterCategory.externalOrganisation
                ? 'External organisation'
                : 'External individual',
            onChanged: (v) {
              if (v != null) setState(() => _testRenterType = v);
            },
          ),
          SizedBox(height: s.sm),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Guests',
                  keyboardType: TextInputType.number,
                  controller: TextEditingController(text: '$_testAttendees'),
                  onChanged: (v) =>
                      _testAttendees = int.tryParse(v) ?? _testAttendees,
                ),
              ),
              SizedBox(width: s.sm),
              Expanded(
                child: AppCurrencyField(
                  label: 'Total amount',
                  initialPaise: _testTotalPaise,
                  onChangedPaise: (p) => _testTotalPaise = p,
                ),
              ),
            ],
          ),
          SizedBox(height: s.sm),
          Row(
            children: [
              Expanded(
                child: AppDropdown<double>(
                  label: 'Duration',
                  items: const [2, 4, 6, 8, 24, 72],
                  value: _testHours,
                  itemLabel: (h) => '${h.toInt()} hours',
                  onChanged: (v) {
                    if (v != null) setState(() => _testHours = v);
                  },
                ),
              ),
              SizedBox(width: s.sm),
              Expanded(
                child: AppDropdown<int>(
                  label: 'Booked ahead',
                  items: const [1, 2, 5, 14, 28],
                  value: _testDaysAhead,
                  itemLabel: (d) => '$d days',
                  onChanged: (v) {
                    if (v != null) setState(() => _testDaysAhead = v);
                  },
                ),
              ),
            ],
          ),
          SizedBox(height: s.xs),
          ToggleWithDescription(
            title: 'Weekend date',
            description: 'Falls on Saturday or Sunday.',
            value: _testWeekend,
            onChanged: (v) => setState(() => _testWeekend = v),
          ),
          SizedBox(height: s.md),
          AppPrimaryButton(
            label: 'Test escalation outcome',
            leadingIcon: AppIcons.shieldCheck,
            onPressed: _runTest,
          ),
          if (_testResult != null) ...[
            SizedBox(height: s.md),
            Container(
              padding: EdgeInsets.all(s.md),
              decoration: BoxDecoration(
                color: _testResult!.needsPrincipal ? c.brass100 : c.successSoft,
                borderRadius: context.radii.mdBorder,
                border: Border.all(
                  color: _testResult!.needsPrincipal ? c.brass500 : c.success,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusPill(
                    label: _testResult!.needsPrincipal
                        ? 'Needs Principal'
                        : 'Standard approval',
                    tone: _testResult!.needsPrincipal
                        ? StatusTone.brass
                        : StatusTone.success,
                  ),
                  SizedBox(height: s.xs),
                  Text(
                    _testResult!.resultingOutcome,
                    style: context.text.body.semibold,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
