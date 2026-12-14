import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/data/booking_flow_service.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

/// Step 4 — Editorial price review with CGST/SGST vs IGST split, refundable deposit,
/// cancellation policy summary, approval mode explanation, and idempotent submit.
class ReviewStepView extends ConsumerStatefulWidget {
  const ReviewStepView({
    required this.onBookingSubmitted,
    super.key,
  });

  final Future<void> Function(
    BookingDetailDto booking, {
    required bool isInstant,
  }) onBookingSubmitted;

  @override
  ConsumerState<ReviewStepView> createState() => _ReviewStepViewState();
}

class _ReviewStepViewState extends ConsumerState<ReviewStepView> {
  Timer? _countdownTimer;
  Duration _holdRemaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  void _syncTimer() {
    _countdownTimer?.cancel();
    _updateHoldRemaining();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        _updateHoldRemaining();
      }
    });
  }

  void _updateHoldRemaining() {
    final expires =
        ref.read(bookingDraftControllerProvider).draft?.holdExpiresAtUtc;
    if (expires == null) {
      if (_holdRemaining != Duration.zero) {
        setState(() => _holdRemaining = Duration.zero);
      }
      return;
    }
    final diff = expires.difference(DateTime.now().toUtc());
    setState(() => _holdRemaining = diff.isNegative ? Duration.zero : diff);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _formatCountdown(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingDraftControllerProvider);
    final controller = ref.read(bookingDraftControllerProvider.notifier);
    final draft = state.draft;
    if (draft == null) return const SizedBox.shrink();

    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final quote = state.quote;
    final settingsTiers = (state.settings?.cancellationTiers.isNotEmpty ??
            false)
        ? state.settings!.cancellationTiers
        : (ref.watch(publicSettingsProvider).valueOrNull?.cancellationTiers ??
            const <Map<String, dynamic>>[]);
    final tierRows = formatCancellationTierRows(settingsTiers);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.error != null) ...[
          _ReviewErrorBanner(
            failure: state.error!,
            priceChangedMessage: state.priceChangedMessage,
            alternatives: state.slotAlternatives,
            onPickAlternative: controller.applyAlternativeSlot,
            onDismiss: controller.refreshQuote,
          ),
          SizedBox(height: s.lg),
        ],

        OpenSection(
          title: 'Booking summary',
          showTopRule: false,
          child: LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(draft.venueName, style: t.h3),
                if (draft.campusLocation.isNotEmpty) ...[
                  SizedBox(height: s.xxs),
                  Text(
                    draft.campusLocation,
                    style: t.caption.withColor(c.inkMuted),
                  ),
                ],
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                _SummaryDetailRow(
                  icon: AppIcons.calendar,
                  label: 'Schedule',
                  value: formatDateTimeRangeIst(
                    draft.startsAtUtc,
                    draft.endsAtUtc,
                  ),
                ),
                SizedBox(height: s.sm),
                _SummaryDetailRow(
                  icon: draft.layout.icon,
                  label: 'Event & layout',
                  value:
                      '${draft.eventName.isEmpty ? draft.eventType.label : draft.eventName} · ${draft.layout.label} (${formatGuests(draft.attendees)})',
                ),
                SizedBox(height: s.sm),
                _SummaryDetailRow(
                  icon: AppIcons.file,
                  label: 'Supporting documents',
                  value: draft.documents.isEmpty
                      ? 'None attached yet'
                      : '${draft.documents.length} file(s) attached',
                ),
                SizedBox(height: s.sm),
                _SummaryDetailRow(
                  icon: AppIcons.receipt,
                  label: 'Billing',
                  value:
                      '${draft.billingName} · ${IndianBillingState.byCode(draft.billingStateCode).name}${draft.billingGstin.isNotEmpty ? ' · GSTIN ${draft.billingGstin.toUpperCase()}' : ''}',
                ),
              ],
            ),
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Price breakdown',
          subtitle: draft.isIntraState
              ? 'Intra-state supply (Karnataka) — GST split into CGST 9% + SGST 9%.'
              : 'Inter-state supply — IGST 18% applied.',
          child: state.isQuoting && quote == null
              ? const AppSkeletonBox(height: 180)
              : quote == null
                  ? ErrorStateView(
                      title: 'Unable to calculate price',
                      message: 'Check your selected slot and try again.',
                      onRetry: controller.refreshQuote,
                    )
                  : LinenCard(
                      child: PriceBreakdown(
                        items: buildPriceBreakdownLines(
                          quote,
                          isIntraState: draft.isIntraState,
                        ),
                        depositPaise: quote.depositPaise,
                        totalPaise: quote.totalPayablePaise,
                        taxNote: quote.taxSummaryNote,
                      ),
                    ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Cancellation policy',
          subtitle:
              'Refund tiers apply to venue rental, add-ons, and cleaning.',
          child: Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              children: [
                if (tierRows.isNotEmpty) ...[
                  for (var i = 0; i < tierRows.length; i++) ...[
                    _PolicyTierRow(
                      window: tierRows[i].window,
                      refund: tierRows[i].refund,
                      isTop: i == 0,
                    ),
                    Divider(color: c.line, height: 1),
                  ],
                ] else ...[
                  const _PolicyTierRow(
                    window: 'More than 7 days before start',
                    refund: '100% refund',
                    isTop: true,
                  ),
                  Divider(color: c.line, height: 1),
                  const _PolicyTierRow(
                    window: '48 hours to 7 days before start',
                    refund: '50% refund',
                  ),
                  Divider(color: c.line, height: 1),
                  const _PolicyTierRow(
                    window: 'Under 48 hours before start',
                    refund: 'No rental refund',
                  ),
                  Divider(color: c.line, height: 1),
                ],
                const _PolicyTierRow(
                  window: 'Security deposit',
                  refund: '100% refundable after event',
                  highlight: true,
                ),
              ],
            ),
          ),
        ),

        SizedBox(height: s.xl),

        // Approval / instant hold notice
        ClipRRect(
          borderRadius: r.mdBorder,
          child: Stack(
            children: [
              PlasterCard(
                showWindowLight: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppIcon(
                      draft.isInstantBooking
                          ? AppIcons.wallet
                          : AppIcons.shieldCheck,
                      size: 22,
                      color: c.saffron400,
                    ),
                    SizedBox(width: s.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.isInstantBooking
                                ? 'Instant confirmation'
                                : 'Administration review',
                            style: t.h3.withColor(c.onNavy),
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            draft.isInstantBooking
                                ? (draft.holdId != null &&
                                        _holdRemaining > Duration.zero
                                    ? 'Held for you for ${_formatCountdown(_holdRemaining)}. Complete payment to confirm immediately.'
                                    : 'This space confirms immediately once payment completes. Selecting Pay now places a ${state.holdMinutes}-minute hold.')
                                : 'The administration office will review your request. You pay only after approval.',
                            style: t.body.withColor(c.onNavyMuted),
                          ),
                          if (!draft.isInstantBooking) ...[
                            SizedBox(height: s.xs),
                            Text(
                              draft.needsPrincipalAlways ||
                                      draft.attendees > 500
                                  ? 'Expected review time: within 48 hours (includes Principal review).'
                                  : 'Expected review time: within 48 hours.',
                              style: t.caption.withColor(c.saffron300),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0.22,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppColors.gradSunrise,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        SizedBox(height: s.lg),

        AppPrimaryButton(
          label: draft.isEditingExisting
              ? 'Resubmit changes'
              : (draft.isInstantBooking ? 'Pay now' : 'Submit request'),
          leadingIcon: draft.isInstantBooking ? AppIcons.wallet : AppIcons.send,
          expanded: true,
          isLoading: state.isSubmitting || state.isHolding,
          onPressed: state.isSubmitting || quote == null
              ? null
              : () async {
                  final created = await controller.submitBooking();
                  if (created != null && context.mounted) {
                    await widget.onBookingSubmitted(
                      created,
                      isInstant: draft.isInstantBooking,
                    );
                  }
                },
        ),
      ],
    );
  }
}

class _SummaryDetailRow extends StatelessWidget {
  const _SummaryDetailRow({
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
    final t = context.text;
    final s = context.space;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(icon, size: 16, color: c.brass500),
        SizedBox(width: s.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.caption),
              Text(value, style: t.body.semibold.tabular),
            ],
          ),
        ),
      ],
    );
  }
}

class _PolicyTierRow extends StatelessWidget {
  const _PolicyTierRow({
    required this.window,
    required this.refund,
    this.isTop = false,
    this.highlight = false,
  });

  final String window;
  final String refund;
  final bool isTop;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              window,
              style: isTop ? t.body.semibold : t.body,
            ),
          ),
          SizedBox(width: s.sm),
          Text(
            refund,
            style: t.body.semibold.tabular.withColor(
              highlight ? c.success : (c.isDark ? c.brass500 : c.navy900),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewErrorBanner extends StatelessWidget {
  const _ReviewErrorBanner({
    required this.failure,
    required this.alternatives,
    required this.onPickAlternative,
    required this.onDismiss,
    this.priceChangedMessage,
  });

  final AppFailure failure;
  final String? priceChangedMessage;
  final List<SlotAlternativeDto> alternatives;
  final ValueChanged<SlotAlternativeDto> onPickAlternative;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final isPriceChanged = failure is PriceChangedFailure;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: isPriceChanged ? c.warningSoft : c.dangerSoft,
        borderRadius: r.mdBorder,
        border: Border.all(color: isPriceChanged ? c.warning : c.danger),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(
                AppIcons.alert,
                size: 18,
                color: isPriceChanged ? c.warning : c.danger,
              ),
              SizedBox(width: s.sm),
              Expanded(
                child: Text(
                  priceChangedMessage ?? failure.message,
                  style: t.body.semibold,
                ),
              ),
            ],
          ),
          if (alternatives.isNotEmpty) ...[
            SizedBox(height: s.sm),
            Text(
              'Nearest available slots — tap one to switch:',
              style: t.caption,
            ),
            SizedBox(height: s.xs),
            Wrap(
              spacing: s.xs,
              runSpacing: s.xs,
              children: [
                for (final alt in alternatives)
                  AppFilterChip(
                    label: alt.label,
                    leadingIcon: AppIcons.calendarAdd,
                    selected: false,
                    onSelected: (_) => onPickAlternative(alt),
                  ),
              ],
            ),
          ] else if (isPriceChanged) ...[
            SizedBox(height: s.sm),
            AppSecondaryButton(
              label: 'Refresh quote',
              leadingIcon: AppIcons.refresh,
              onPressed: onDismiss,
            ),
          ],
        ],
      ),
    );
  }
}
