import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';
import 'package:staff_console/features/reports_executive/presentation/reports_providers.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Principal — Priority Reservation with Impact Preview & 30-Second Undo (prompt 14 §4).
class PriorityReservationScreen extends ConsumerStatefulWidget {
  const PriorityReservationScreen({
    this.onOpenBooking,
    super.key,
  });

  final ValueChanged<String>? onOpenBooking;

  @override
  ConsumerState<PriorityReservationScreen> createState() =>
      _PriorityReservationScreenState();
}

class _PriorityReservationScreenState
    extends ConsumerState<PriorityReservationScreen> {
  String _venueId = 'ven-main-auditorium';
  DateTime _date = DateTime.now().add(const Duration(days: 5));
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);
  BlockReason _reason = BlockReason.priorityReservation;
  final TextEditingController _titleCtrl =
      TextEditingController(text: 'VTU Convocation Rehearsal');

  List<PriorityImpactBooking>? _impacted;
  PriorityReservationReceipt? _receipt;
  bool _loadingImpact = false;
  bool _submitting = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  DateTime _toUtc(TimeOfDay t) {
    final ist = DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);
    return ist.subtract(const Duration(hours: 5, minutes: 30)).toUtc();
  }

  Future<void> _previewImpact() async {
    setState(() => _loadingImpact = true);
    final res = await ref
        .read(reportsExecutiveRepositoryProvider)
        .previewPriorityImpact(
          venueId: _venueId,
          startsAtUtc: _toUtc(_startTime),
          endsAtUtc: _toUtc(_endTime),
        );
    if (!mounted) return;
    setState(() {
      _loadingImpact = false;
      _impacted = res.getOrNull ?? const [];
    });
  }

  Future<void> _openImpactedBookingModal(PriorityImpactBooking b) {
    final s = context.space;
    final c = context.colors;
    return AppDialog.show<void>(
      context,
      icon: AppIcons.alert,
      title: '${b.referenceCode} — ${b.renterName}',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              BookingStatusPill(status: b.status),
              AppSecondaryButton(
                label: 'Copy ${b.referenceCode}',
                leadingIcon: AppIcons.copy,
                onPressed: () => copyWithFeedback(
                  context,
                  b.referenceCode,
                  label: 'Booking reference',
                ),
              ),
            ],
          ),
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.warningSoft,
              borderRadius: context.radii.mdBorder,
              border: Border.all(color: c.warningInk.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Scheduled slot: ${b.dateTimeLabel}',
                  style: context.text.body.semibold.withColor(c.warningInk),
                ),
                SizedBox(height: s.xs),
                Text(
                  'Affected renter is automatically offered a complimentary date change or a ${b.refundPercent}% refund.',
                  style: context.text.caption.withColor(c.warningInk),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (widget.onOpenBooking != null && b.bookingId.isNotEmpty)
          AppSecondaryButton(
            label: 'Open booking',
            leadingIcon: AppIcons.chevronRight,
            onPressed: () {
              Navigator.of(context).pop();
              widget.onOpenBooking!(b.bookingId);
            },
          ),
        AppPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const [];

    return AdminPermissionGate(
      viewPermission: PermissionCode.priorityReserve,
      editPermission: PermissionCode.priorityReserve,
      forbiddenMessage:
          'Only the Principal can create institute priority reservations.',
      builder: (context, {required canEdit}) => ListView(
        padding: EdgeInsets.all(s.lg),
        children: [
          const PageHeader(
            title: 'Institute Priority Reservation',
            description:
                'Reserve a hall for urgent college events, see impacted external bookings first, and notify renters automatically.',
          ),
          if (_receipt != null)
            Padding(
              padding: EdgeInsets.only(bottom: s.lg),
              child: PlasterCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Priority reservation confirmed — ${_receipt!.title}',
                      style: context.text.h3.withColor(c.onNavy),
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      '${_receipt!.venueName} blocked. ${_receipt!.affectedBookings.length} external booking(s) notified with 100% refund & reschedule options.',
                      style: context.text.body.withColor(c.onNavyMuted),
                    ),
                    SizedBox(height: s.md),
                    AppSecondaryButton(
                      label: 'Undo within ${_receipt!.undoDeadlineSeconds}s',
                      leadingIcon: AppIcons.undo,
                      onPressed: () async {
                        await ref
                            .read(reportsExecutiveRepositoryProvider)
                            .undoPriorityReservation(_receipt!.blockId);
                        if (!context.mounted) return;
                        setState(() => _receipt = null);
                        AppToast.show(
                          context,
                          message: 'Priority reservation undone.',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ResponsiveGrid(
            expandedColumns: 2,
            children: [
              LinenCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (venues.isNotEmpty)
                      AppDropdown<String>(
                        label: 'Campus venue',
                        items: [for (final v in venues) v.id],
                        value: venues.any((v) => v.id == _venueId)
                            ? _venueId
                            : venues.first.id,
                        enabled: canEdit,
                        itemLabel: (id) =>
                            venues.firstWhere((v) => v.id == id).name,
                        onChanged: (v) {
                          if (v != null) setState(() => _venueId = v);
                        },
                      ),
                    SizedBox(height: s.sm),
                    AppTextField(
                      controller: _titleCtrl,
                      label: 'Institute event title',
                      enabled: canEdit,
                      requiredField: true,
                    ),
                    SizedBox(height: s.sm),
                    AppDropdown<BlockReason>(
                      label: 'Reason',
                      items: const [
                        BlockReason.priorityReservation,
                        BlockReason.institute,
                        BlockReason.exam,
                      ],
                      value: _reason,
                      enabled: canEdit,
                      itemLabel: (r) => switch (r) {
                        BlockReason.priorityReservation =>
                          'Principal priority event',
                        BlockReason.institute => 'Official college function',
                        BlockReason.exam => 'University examination',
                        _ => r.wireValue,
                      },
                      onChanged: (r) {
                        if (r != null) setState(() => _reason = r);
                      },
                    ),
                    SizedBox(height: s.sm),
                    AppDateField(
                      label: 'Date (IST)',
                      value: _date,
                      enabled: canEdit,
                      onChanged: (d) => setState(() => _date = d),
                    ),
                    SizedBox(height: s.sm),
                    Row(
                      children: [
                        Expanded(
                          child: AppTimeField(
                            label: 'Start time',
                            value: _startTime,
                            enabled: canEdit,
                            onChanged: (t) => setState(() => _startTime = t),
                          ),
                        ),
                        SizedBox(width: s.sm),
                        Expanded(
                          child: AppTimeField(
                            label: 'End time',
                            value: _endTime,
                            enabled: canEdit,
                            onChanged: (t) => setState(() => _endTime = t),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: s.md),
                    Wrap(
                      spacing: s.sm,
                      children: [
                        AppSecondaryButton(
                          label: 'Check impact preview',
                          isLoading: _loadingImpact,
                          leadingIcon: AppIcons.eye,
                          onPressed: _previewImpact,
                        ),
                        if (canEdit)
                          AppPrimaryButton(
                            label: 'Confirm priority block',
                            isLoading: _submitting,
                            leadingIcon: AppIcons.shieldCheck,
                            onPressed: () async {
                              await _previewImpact();
                              if (!context.mounted) return;
                              final count = _impacted?.length ?? 0;
                              final ok = await ConfirmationSheet.show(
                                context,
                                title: 'Confirm priority reservation?',
                                consequenceText: count == 0
                                    ? 'No external bookings overlap this slot. The hall will be reserved for ${_titleCtrl.text.trim()}.'
                                    : '$count overlapping external booking(s) will be offered a free reschedule or 100% refund.',
                                confirmLabel: 'Reserve hall',
                                destructive: count > 0,
                              );
                              if (!ok || !context.mounted) return;
                              setState(() => _submitting = true);
                              final res = await ref
                                  .read(reportsExecutiveRepositoryProvider)
                                  .createPriorityReservation(
                                    venueId: _venueId,
                                    startsAtUtc: _toUtc(_startTime),
                                    endsAtUtc: _toUtc(_endTime),
                                    reason: _reason,
                                    title: _titleCtrl.text.trim(),
                                  );
                              if (!context.mounted) return;
                              setState(() => _submitting = false);
                              res.fold(
                                ok: (receipt) =>
                                    setState(() => _receipt = receipt),
                                err: (f) => AppToast.show(
                                  context,
                                  message: f.message,
                                  tone: AppToastTone.danger,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              SummaryCard(
                overline: 'Impact preview',
                title: 'Affected external bookings',
                child: _impacted == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image(
                            image: (c.isDark
                                    ? AppDecorAssets.diyaIllustrationDark128
                                    : AppDecorAssets.diyaIllustrationLight128)
                                .fullImage(),
                            width: 64,
                            height: 64,
                            errorBuilder: (_, __, ___) => AppIcon(
                              AppIcons.diya,
                              size: 32,
                              color: c.saffronInk,
                            ),
                          ),
                          SizedBox(height: s.xs),
                          const EmptyStateView(
                            title: 'Preview not run yet',
                            message:
                                'Select venue and time, then tap "Check impact preview".',
                          ),
                        ],
                      )
                    : _impacted!.isEmpty
                        ? const EmptyStateView(
                            title: 'No overlapping external bookings',
                            message:
                                'The selected time window is completely clear.',
                          )
                        : Column(
                            children: [
                              for (final b in _impacted!)
                                Padding(
                                  padding: EdgeInsets.only(bottom: s.sm),
                                  child: InkWell(
                                    onTap: () => _openImpactedBookingModal(b),
                                    borderRadius: context.radii.smBorder,
                                    child: Container(
                                      padding: EdgeInsets.all(s.sm),
                                      decoration: BoxDecoration(
                                        color: c.warningSoft,
                                        borderRadius: context.radii.smBorder,
                                        border: Border.all(
                                          color: c.warningInk
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${b.referenceCode} — ${b.renterName}',
                                                  style: context
                                                      .text.body.semibold
                                                      .withColor(c.warningInk),
                                                ),
                                              ),
                                              BookingStatusPill(
                                                status: b.status,
                                              ),
                                              SizedBox(width: s.xs),
                                              AppIcon(
                                                AppIcons.chevronRight,
                                                size: 16,
                                                color: c.warningInk,
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: s.xxs),
                                          Text(
                                            '${b.dateTimeLabel}\nRenter offered: Free reschedule or ${b.refundPercent}% refund.',
                                            style: context.text.caption
                                                .withColor(c.warningInk),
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
        ],
      ),
    );
  }
}
