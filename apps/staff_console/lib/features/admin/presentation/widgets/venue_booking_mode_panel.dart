import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';

/// Venue "Booking & approval" panel (owner's #1 stated requirement).
///
/// Features the per-venue Instant Booking toggle, consequence confirmation
/// when switching modes, approval policy radio picker, visual flow diagram,
/// deadlines display, plain-language summary, and "Create a new flow" wizard.
class VenueBookingModePanel extends ConsumerWidget {
  const VenueBookingModePanel({
    required this.venue,
    required this.policies,
    required this.canEditVenue,
    required this.onModeChanged,
    required this.onCreatePolicy,
    this.confirmModeChanges = true,
    super.key,
  });

  final AdminVenueItem venue;
  final List<ApprovalPolicySummary> policies;
  final bool canEditVenue;
  final bool confirmModeChanges;
  final Future<void> Function({
    required BookingMode mode,
    String? approvalPolicyId,
  }) onModeChanged;
  final Future<ApprovalPolicySummary?> Function(ApprovalPolicySummary policy)
      onCreatePolicy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final auth = ref.watch(authControllerProvider);
    final canChangeMode =
        canEditVenue && auth.hasPermission(PermissionCode.venuesBookingMode);

    final isInstant = venue.bookingMode == BookingMode.instant;
    final activePolicy = policies.isEmpty
        ? null
        : policies.firstWhere(
            (p) => p.id == venue.approvalPolicyId,
            orElse: () => policies.firstWhere(
              (p) => p.isDefault,
              orElse: () => policies.first,
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToggleWithDescription(
                title: 'Instant booking',
                description:
                    'Renters can book and pay straight away. No review needed. Best for smaller venues.',
                value: isInstant,
                enabled: canChangeMode,
                onChanged: (nextInstant) async {
                  final nextMode =
                      nextInstant ? BookingMode.instant : BookingMode.request;
                  final displayName = venue.name.trim().isEmpty
                      ? 'this venue'
                      : venue.name.trim();
                  if (!confirmModeChanges) {
                    await onModeChanged(
                      mode: nextMode,
                      approvalPolicyId:
                          nextInstant ? null : activePolicy?.id,
                    );
                    return;
                  }
                  final inFlight = venue.inFlightRequestsCount;
                  final inFlightText = inFlight == 1
                      ? '1 request already in review will continue as before.'
                      : '$inFlight requests already in review will continue as before.';
                  final confirmed = await ConfirmationSheet.show(
                    context,
                    title: nextInstant
                        ? 'Switch $displayName to Instant booking?'
                        : 'Switch $displayName to Request & approval mode?',
                    consequenceText:
                        'This affects new bookings only. $inFlightText',
                    confirmLabel: nextInstant
                        ? 'Enable instant'
                        : 'Require approval',
                  );
                  if (confirmed) {
                    await onModeChanged(
                      mode: nextMode,
                      approvalPolicyId:
                          nextInstant ? null : activePolicy?.id,
                    );
                  }
                },
              ),
              if (!auth.hasPermission(PermissionCode.venuesBookingMode)) ...[
                SizedBox(height: s.xs),
                Text(
                  'Requires the venues.booking_mode permission to switch modes.',
                  style: t.caption.withColor(c.inkMuted),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: s.lg),
        if (isInstant)
          PlasterCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppIcon(AppIcons.checkCircle, size: 18, color: c.brass500),
                    SizedBox(width: s.xs),
                    Text(
                      'Instant booking flow',
                      style: t.h3.withColor(c.onNavy),
                    ),
                  ],
                ),
                SizedBox(height: s.sm),
                const _VisualFlowDiagram(
                  steps: [
                    'Renter picks slot',
                    'Slot held 15 mins',
                    'Renter pays',
                    'Confirmed',
                  ],
                  onDark: true,
                ),
                SizedBox(height: s.md),
                Text(
                  'Requests for ${venue.name.trim().isEmpty ? 'New venue' : venue.name.trim()} skip staff review and confirm immediately once payment succeeds. Escalation rules do not apply; operating hours, capacity, and blackout dates are always enforced.',
                  style: t.body.withColor(c.onNavyMuted),
                ),
              ],
            ),
          )
        else ...[
          SummaryCard(
            overline: 'Request mode workflow',
            title: 'Who needs to approve?',
            trailing: canChangeMode
                ? AppSecondaryButton(
                    label: 'Create a new flow',
                    leadingIcon: AppIcons.plus,
                    onPressed: () async {
                      final created =
                          await showCreateApprovalFlowWizard(context);
                      if (created != null) {
                        final saved = await onCreatePolicy(created);
                        if (saved != null) {
                          await onModeChanged(
                            mode: BookingMode.request,
                            approvalPolicyId: saved.id,
                          );
                        }
                      }
                    },
                  )
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final policy in policies)
                  _PolicyRadioCard(
                    policy: policy,
                    selected: policy.id == activePolicy?.id,
                    enabled: canChangeMode,
                    onSelect: () async {
                      if (policy.id == activePolicy?.id) return;
                      if (!confirmModeChanges) {
                        await onModeChanged(
                          mode: BookingMode.request,
                          approvalPolicyId: policy.id,
                        );
                        return;
                      }
                      final confirmed = await ConfirmationSheet.show(
                        context,
                        title: 'Change approval flow for ${venue.name}?',
                        consequenceText:
                            'This affects new bookings only. ${venue.inFlightRequestsCount} requests already in review will continue as before.',
                        confirmLabel: 'Use "${policy.name}"',
                      );
                      if (confirmed) {
                        await onModeChanged(
                          mode: BookingMode.request,
                          approvalPolicyId: policy.id,
                        );
                      }
                    },
                  ),
                if (activePolicy != null) ...[
                  SizedBox(height: s.md),
                  Divider(color: c.line, height: 1),
                  SizedBox(height: s.md),
                  ResponsiveGrid(
                    children: [
                      _DeadlineFact(
                        icon: AppIcons.wallet,
                        label: 'Payment deadline after approval',
                        value: '${activePolicy.paymentDeadlineHours} hours',
                      ),
                      _DeadlineFact(
                        icon: AppIcons.hourglass,
                        label: 'Auto-expire if nobody responds',
                        value: '${activePolicy.autoExpireHours} hours',
                      ),
                      _DeadlineFact(
                        icon: AppIcons.clock,
                        label: 'Staff review target',
                        value: '${activePolicy.slaHours} hours',
                      ),
                    ],
                  ),
                  SizedBox(height: s.lg),
                  Text(
                    'Visual flow preview',
                    style: t.overline,
                  ),
                  SizedBox(height: s.sm),
                  _VisualFlowDiagram(steps: activePolicy.flowStepsDiagram),
                  SizedBox(height: s.md),
                  Container(
                    padding: EdgeInsets.all(s.md),
                    decoration: BoxDecoration(
                      color: c.brass100,
                      borderRadius: context.radii.smBorder,
                      border: Border.all(color: c.brass500),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppIcon(AppIcons.info, size: 18, color: c.ink),
                        SizedBox(width: s.sm),
                        Expanded(
                          child: Text(
                            activePolicy.plainSummaryForVenue(
                              venue.name.trim().isEmpty
                                  ? 'New venue'
                                  : venue.name.trim(),
                            ),
                            style: t.body.semibold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PolicyRadioCard extends StatelessWidget {
  const _PolicyRadioCard({
    required this.policy,
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });

  final ApprovalPolicySummary policy;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Padding(
      padding: EdgeInsets.only(bottom: s.sm),
      child: InkWell(
        onTap: enabled ? onSelect : null,
        borderRadius: context.radii.mdBorder,
        child: Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            color: selected ? c.brass100.withValues(alpha: 0.55) : c.surface,
            borderRadius: context.radii.mdBorder,
            border: Border.all(
              color: selected ? c.brass500 : c.line,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: s.xxs),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? c.navy900 : c.inkMuted,
                      width: selected ? 6 : 1.5,
                    ),
                  ),
                ),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(policy.name, style: t.bodyLarge.semibold),
                        ),
                        if (policy.isDefault)
                          const StatusPill(
                            label: 'Default',
                            tone: StatusTone.neutral,
                          ),
                      ],
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      policy.description.isNotEmpty
                          ? policy.description
                          : policy.modeShortDescription,
                      style: t.caption.withColor(c.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeadlineFact extends StatelessWidget {
  const _DeadlineFact({
    required this.icon,
    required this.label,
    required this.value,
  });

  final AppIcons icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: context.radii.smBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 15, color: c.inkMuted),
              SizedBox(width: s.xs),
              Expanded(
                child: Text(label, style: t.caption),
              ),
            ],
          ),
          SizedBox(height: s.xs),
          Text(value, style: t.h3.tabular),
        ],
      ),
    );
  }
}

class _VisualFlowDiagram extends StatelessWidget {
  const _VisualFlowDiagram({
    required this.steps,
    this.onDark = false,
  });

  final List<String> steps;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Wrap(
      spacing: s.xs,
      runSpacing: s.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          Container(
            padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
            decoration: BoxDecoration(
              color: onDark ? c.navy700 : c.navy900,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.brass500),
            ),
            child: Text(
              steps[i],
              style: t.caption.semibold.withColor(c.onNavy),
            ),
          ),
          if (i < steps.length - 1)
            AppIcon(
              AppIcons.chevronRight,
              size: 16,
              color: onDark ? c.brass500 : c.inkMuted,
            ),
        ],
      ],
    );
  }
}

/// Guided wizard dialog for creating a new reusable approval flow without JSON.
Future<ApprovalPolicySummary?> showCreateApprovalFlowWizard(
  BuildContext context,
) {
  final nameCtrl = TextEditingController(text: 'Both must approve');
  var mode = ApprovalPolicyMode.allRequired;
  var includeAdmin = true;
  var includePrincipal = true;
  var adminFirst = true;
  var paymentHours = 24;
  var expireHours = 120;
  var slaHours = 48;

  return showDialog<ApprovalPolicySummary>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final s = ctx.space;
        final t = ctx.text;
        final steps = <ApprovalPolicyStep>[
          if (mode == ApprovalPolicyMode.sequential) ...[
            if (adminFirst && includeAdmin)
              const ApprovalPolicyStep(order: 1, role: 'administration'),
            if (!adminFirst && includePrincipal)
              const ApprovalPolicyStep(order: 1, role: 'principal'),
            if (adminFirst && includePrincipal)
              const ApprovalPolicyStep(order: 2, role: 'principal'),
            if (!adminFirst && includeAdmin)
              const ApprovalPolicyStep(order: 2, role: 'administration'),
          ] else ...[
            if (includeAdmin)
              const ApprovalPolicyStep(order: 1, role: 'administration'),
            if (includePrincipal)
              const ApprovalPolicyStep(order: 1, role: 'principal'),
          ],
        ];
        final preview = ApprovalPolicySummary(
          id: 'new',
          name: nameCtrl.text.trim().isEmpty
              ? 'Custom approval flow'
              : nameCtrl.text.trim(),
          description: '',
          mode: mode,
          steps: steps.isEmpty
              ? const [ApprovalPolicyStep(order: 1, role: 'principal')]
              : steps,
          rejectByAny: true,
          slaHours: slaHours,
          autoExpireHours: expireHours,
          paymentDeadlineHours: paymentHours,
        );

        return AppDialog(
          title: 'Create a new approval flow',
          icon: AppIcons.workflow,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTextField(
                  controller: nameCtrl,
                  label: 'Flow name',
                  hintText: 'e.g. Both must approve',
                  onChanged: (_) => setState(() {}),
                ),
                SizedBox(height: s.md),
                Text('Who approves?', style: t.caption.semibold),
                SizedBox(height: s.xs),
                Wrap(
                  spacing: s.xs,
                  children: [
                    AppFilterChip(
                      label: 'Administration',
                      selected: includeAdmin,
                      onSelected: (v) => setState(() {
                        if (v || includePrincipal) includeAdmin = v;
                      }),
                    ),
                    AppFilterChip(
                      label: 'Principal',
                      selected: includePrincipal,
                      onSelected: (v) => setState(() {
                        if (v || includeAdmin) includePrincipal = v;
                      }),
                    ),
                  ],
                ),
                SizedBox(height: s.md),
                AppDropdown<ApprovalPolicyMode>(
                  label: 'Decision rule',
                  items: ApprovalPolicyMode.values,
                  value: mode,
                  itemLabel: (m) => switch (m) {
                    ApprovalPolicyMode.anyOne =>
                      'Either can decide (first action wins)',
                    ApprovalPolicyMode.sequential => 'In sequence (step by step)',
                    ApprovalPolicyMode.allRequired =>
                      'Both must approve (in any order)',
                  },
                  onChanged: (next) {
                    if (next != null) setState(() => mode = next);
                  },
                ),
                if (mode == ApprovalPolicyMode.sequential &&
                    includeAdmin &&
                    includePrincipal) ...[
                  SizedBox(height: s.sm),
                  AppDropdown<bool>(
                    label: 'Order',
                    items: const [true, false],
                    value: adminFirst,
                    itemLabel: (v) => v
                        ? 'Administration first, then Principal'
                        : 'Principal first, then Administration',
                    onChanged: (v) {
                      if (v != null) setState(() => adminFirst = v);
                    },
                  ),
                ],
                SizedBox(height: s.md),
                Row(
                  children: [
                    Expanded(
                      child: AppDropdown<int>(
                        label: 'Pay deadline',
                        items: const [12, 24, 48, 72],
                        value: paymentHours,
                        itemLabel: (h) => '$h hours',
                        onChanged: (v) {
                          if (v != null) setState(() => paymentHours = v);
                        },
                      ),
                    ),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: AppDropdown<int>(
                        label: 'Auto-expire',
                        items: const [48, 72, 120, 168],
                        value: expireHours,
                        itemLabel: (h) => '$h hours',
                        onChanged: (v) {
                          if (v != null) setState(() => expireHours = v);
                        },
                      ),
                    ),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: AppDropdown<int>(
                        label: 'Review SLA',
                        items: const [24, 48, 72],
                        value: slaHours,
                        itemLabel: (h) => '$h hours',
                        onChanged: (v) {
                          if (v != null) setState(() => slaHours = v);
                        },
                      ),
                    ),
                  ],
                ),
                SizedBox(height: s.md),
                _VisualFlowDiagram(steps: preview.flowStepsDiagram),
                SizedBox(height: s.sm),
                Text(
                  preview.plainSummaryForVenue('this venue'),
                  style: t.caption,
                ),
              ],
            ),
          ),
          actions: [
            AppSecondaryButton(
              label: 'Cancel',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AppPrimaryButton(
              label: 'Save flow',
              onPressed: () => Navigator.of(ctx).pop(
                preview.copyWith(description: preview.modeShortDescription),
              ),
            ),
          ],
        );
      },
    ),
  );
}
