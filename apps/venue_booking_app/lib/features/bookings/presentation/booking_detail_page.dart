import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/bookings/controllers/bookings_controller.dart';
import 'package:venue_booking_app/features/bookings/data/booking_file_actions.dart';
import 'package:venue_booking_app/features/bookings/data/booking_local_overlay.dart';
import 'package:venue_booking_app/features/bookings/data/renter_bookings_service.dart';
import 'package:venue_booking_app/features/bookings/presentation/widgets/cancel_booking_sheet.dart';
import 'package:venue_booking_app/features/bookings/presentation/widgets/invoice_preview_dialog.dart';
import 'package:venue_booking_app/features/bookings/presentation/widgets/reschedule_sheet.dart';
import 'package:venue_booking_app/features/payments/models/payment_models.dart';

/// Complete booking detail page: animated vertical status timeline, offline QR pass,
/// invoice download, ICS calendar export, review prompt, reschedule & cancel.
class BookingDetailPage extends ConsumerStatefulWidget {
  const BookingDetailPage({
    required this.bookingId,
    required this.onBack,
    required this.onPayNow,
    required this.onEditAndResubmit,
    super.key,
  });

  final String bookingId;
  final VoidCallback onBack;
  final ValueChanged<String> onPayNow;
  final ValueChanged<BookingDetailDto> onEditAndResubmit;

  @override
  ConsumerState<BookingDetailPage> createState() => _BookingDetailPageState();
}

class _BookingDetailPageState extends ConsumerState<BookingDetailPage> {
  Timer? _countdownTicker;
  int _selectedRating = 5;
  final TextEditingController _reviewCtrl = TextEditingController();
  bool _submittingReview = false;

  @override
  void initState() {
    super.initState();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    _reviewCtrl.dispose();
    super.dispose();
  }

  Future<void> _openInvoice(BookingDetailDto detail) async {
    final res = await ref
        .read(renterBookingsServiceProvider)
        .fetchInvoiceBundle(detail);
    if (!mounted) return;
    res.fold(
      ok: (bundle) => InvoicePreviewDialog.show(
        context,
        booking: detail,
        bundle: bundle,
      ),
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _exportCalendar(BookingDetailDto detail) async {
    await BookingFileActions.saveAndExportBookingIcs(
      context,
      ref,
      referenceCode: detail.summary.referenceCode,
      title: detail.summary.eventName,
      venueName: detail.summary.venueName,
      startsAtUtc: detail.summary.startsAtUtc,
      endsAtUtc: detail.summary.endsAtUtc,
      description: detail.purpose.isNotEmpty
          ? detail.purpose
          : 'Campus venue booking reference ${detail.summary.referenceCode}.',
    );
  }

  Future<void> _submitReview(BookingDetailDto detail) async {
    setState(() => _submittingReview = true);
    final res = await ref.read(renterBookingsServiceProvider).submitReview(
          bookingId: detail.summary.id,
          rating: _selectedRating,
          comment: _reviewCtrl.text.trim(),
        );
    if (!mounted) return;
    setState(() => _submittingReview = false);
    res.fold(
      ok: (_) => AppToast.show(
        context,
        message:
            'Thank you for sharing feedback on ${detail.summary.venueName}.',
        tone: AppToastTone.success,
      ),
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingDetailControllerProvider(widget.bookingId));
    final controller =
        ref.read(bookingDetailControllerProvider(widget.bookingId).notifier);
    final overlay = ref.watch(bookingLocalOverlayProvider);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (state.isLoading && state.detail == null) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(s.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSkeletonLine(widthFraction: 0.5, height: 28),
                SizedBox(height: s.lg),
                const AppSkeletonBox(height: 160),
                SizedBox(height: s.md),
                const AppSkeletonBox(height: 220),
              ],
            ),
          ),
        ),
      );
    }

    final detail = state.detail;
    if (detail == null) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Center(
            child: state.error is ForbiddenFailure
                ? ForbiddenStateView(onBack: widget.onBack)
                : ErrorStateView(
                    failure: state.error,
                    onRetry: controller.load,
                  ),
          ),
        ),
      );
    }

    final summary = detail.summary;
    final status = summary.status;
    final canPay = status == BookingStatus.approved ||
        status == BookingStatus.paymentPending;
    final canEdit = status == BookingStatus.needsChanges;
    final canModify = !status.isTerminal;
    final isConfirmed = status == BookingStatus.confirmed;
    final isCompleted = status == BookingStatus.completed;
    final existingReview = overlay.reviewsByBookingId[summary.id];
    final deadlineUtc = detail.paymentDeadlineUtc ??
        (status == BookingStatus.paymentPending
            ? summary.createdAtUtc.add(const Duration(minutes: 15))
            : summary.createdAtUtc.add(const Duration(hours: 24)));

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Column(
        children: [
          if (state.isOffline) OfflineBanner(onRetry: controller.load),
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: s.renterContentMaxWidth),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.huge),
                    children: [
                      Row(
                        children: [
                          AppIconButton(
                            icon: AppIcons.back,
                            tooltip: 'Back to bookings',
                            onPressed: widget.onBack,
                          ),
                          SizedBox(width: s.xs),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      summary.referenceCode,
                                      style: t.caption.semibold.tabular,
                                    ),
                                    SizedBox(width: s.xs),
                                    BookingStatusPill(status: status),
                                  ],
                                ),
                                Text(summary.eventName, style: t.h1),
                              ],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: s.lg),

                      // Action callout for payment
                      if (canPay) ...[
                        PlasterCard(
                          showWindowLight: true,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      status == BookingStatus.approved
                                          ? 'APPROVED — READY TO PAY'
                                          : 'SLOT HELD — AWAITING PAYMENT',
                                      style: t.overline.withColor(c.brass500),
                                    ),
                                    SizedBox(height: s.xxs),
                                    Text(
                                      formatPaymentDeadlineCountdown(
                                        deadlineUtc,
                                      ),
                                      style: t.h3.tabular.withColor(c.onNavy),
                                    ),
                                    SizedBox(height: s.xxs),
                                    Text(
                                      'Total payable: ${formatInrFromPaise(summary.totalPayablePaise)}',
                                      style: t.body.tabular
                                          .withColor(c.onNavyMuted),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: s.md),
                              AppPrimaryButton(
                                label: 'Pay now',
                                leadingIcon: AppIcons.wallet,
                                inverted: true,
                                onPressed: () => widget.onPayNow(summary.id),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.lg),
                      ],

                      // Changes requested callout
                      if (canEdit) ...[
                        Container(
                          padding: EdgeInsets.all(s.md),
                          decoration: BoxDecoration(
                            color: c.warningSoft,
                            borderRadius: r.mdBorder,
                            border: Border.all(color: c.warning),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  AppIcon(
                                    AppIcons.requestChanges,
                                    size: 18,
                                    color: c.warning,
                                  ),
                                  SizedBox(width: s.xs),
                                  Text(
                                    'Changes requested by administration',
                                    style: t.bodyLarge.semibold,
                                  ),
                                ],
                              ),
                              SizedBox(height: s.xs),
                              Text(
                                detail.conditionsText ??
                                    'Please update expected seating layout or attach an updated authorisation letter and resubmit.',
                                style: t.body,
                              ),
                              SizedBox(height: s.md),
                              AppPrimaryButton(
                                label: 'Edit and resubmit',
                                leadingIcon: AppIcons.edit,
                                onPressed: () =>
                                    widget.onEditAndResubmit(detail),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.lg),
                      ],

                      // Offline-ready QR Pass card for confirmed / completed events
                      if (isConfirmed || detail.qrPayload != null) ...[
                        PlasterCard(
                          padding: EdgeInsets.all(s.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Theme(
                                data: AppTheme.light(),
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: s.sm,
                                    vertical: s.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.heritageSurfaceLight,
                                    borderRadius: r.smBorder,
                                  ),
                                  child: Center(
                                    child: HeritageBanner(
                                      variant: HeritageVariant.print,
                                      showAddress: false,
                                      showKannada: ref.watch(
                                        kannadaEnabledProvider,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: s.md),
                              BookingPassQrCard(
                                referenceCode: summary.referenceCode,
                                qrPayload: detail.qrPayload ??
                                    'SJB-PASS:${summary.referenceCode}:${summary.id}',
                                venueName: summary.venueName,
                                eventName: summary.eventName,
                                dateRangeLabel: formatDateTimeRangeIst(
                                  summary.startsAtUtc,
                                  summary.endsAtUtc,
                                ),
                                guestsLabel: formatGuests(summary.attendees),
                                status: status,
                                onShare: () => _exportCalendar(detail),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.md),
                        Wrap(
                          spacing: s.sm,
                          runSpacing: s.sm,
                          children: [
                            AppSecondaryButton(
                              label: 'Download invoice PDF',
                              leadingIcon: AppIcons.receipt,
                              onPressed: () => _openInvoice(detail),
                            ),
                            AppSecondaryButton(
                              label: 'Add to calendar',
                              leadingIcon: AppIcons.calendarAdd,
                              onPressed: () => _exportCalendar(detail),
                            ),
                          ],
                        ),
                        SizedBox(height: s.xl),
                      ],

                      // Vertical animated status timeline
                      OpenSection(
                        title: 'Status timeline',
                        showTopRule: false,
                        child: Container(
                          padding: EdgeInsets.all(s.lg),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: r.mdBorder,
                            border: Border.all(color: c.line),
                          ),
                          child: TimelineProgress(
                            steps: buildTimelineStepsForBooking(detail),
                          ),
                        ),
                      ),

                      SizedBox(height: s.xl),

                      // Venue & event schedule
                      OpenSection(
                        title: 'Venue and schedule',
                        child: LinenCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(summary.venueName, style: t.h3),
                              SizedBox(height: s.xs),
                              Text(
                                formatDateTimeRangeIst(
                                  summary.startsAtUtc,
                                  summary.endsAtUtc,
                                ),
                                style: t.body.tabular,
                              ),
                              SizedBox(height: s.xs),
                              Text(
                                '${formatGuests(summary.attendees)} · ${summary.organisationName}',
                                style: t.caption,
                              ),
                              if (detail.purpose.isNotEmpty) ...[
                                SizedBox(height: s.sm),
                                Divider(color: c.line, height: 1),
                                SizedBox(height: s.sm),
                                Text(detail.purpose, style: t.body),
                              ],
                              if (detail.conditionsText != null &&
                                  detail.conditionsText!.isNotEmpty) ...[
                                SizedBox(height: s.sm),
                                Divider(color: c.line, height: 1),
                                SizedBox(height: s.sm),
                                Text(
                                  'Approval conditions',
                                  style: t.caption.semibold,
                                ),
                                Text(detail.conditionsText!, style: t.body),
                              ],
                            ],
                          ),
                        ),
                      ),

                      SizedBox(height: s.xl),

                      // Price breakdown & deposit status
                      OpenSection(
                        title: 'Payments and deposit',
                        child: LinenCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              PriceBreakdown(
                                items: buildPriceBreakdownLines(
                                  detail.quote,
                                  isIntraState: true,
                                ),
                                depositPaise: detail.quote.depositPaise,
                                totalPaise: detail.quote.totalPayablePaise,
                                taxNote: detail.quote.taxSummaryNote,
                                animateTotal: false,
                              ),
                              if (detail.quote.depositPaise > 0) ...[
                                SizedBox(height: s.md),
                                Divider(color: c.line, height: 1),
                                SizedBox(height: s.sm),
                                Row(
                                  children: [
                                    AppIcon(
                                      AppIcons.deposit,
                                      size: 16,
                                      color: c.brass500,
                                    ),
                                    SizedBox(width: s.xs),
                                    Expanded(
                                      child: Text(
                                        isCompleted
                                            ? 'Security deposit eligible for release (72h post-event inspection).'
                                            : isConfirmed
                                                ? 'Security deposit held — released after post-event inspection.'
                                                : 'Security deposit collected on confirmation (100% refundable).',
                                        style: t.caption,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // Post-event review prompt for completed bookings
                      if (isCompleted) ...[
                        SizedBox(height: s.xl),
                        OpenSection(
                          title: 'Share your experience',
                          child: existingReview != null
                              ? LinenCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppRating(
                                        score: existingReview.rating.toDouble(),
                                      ),
                                      SizedBox(height: s.xs),
                                      Text(
                                        existingReview.comment.isEmpty
                                            ? 'Thank you for rating ${summary.venueName}.'
                                            : existingReview.comment,
                                        style: t.body,
                                      ),
                                    ],
                                  ),
                                )
                              : LinenCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'How was ${summary.venueName} for your event?',
                                        style: t.bodyLarge.semibold,
                                      ),
                                      SizedBox(height: s.sm),
                                      Row(
                                        children: [
                                          for (var star = 1; star <= 5; star++)
                                            AppIconButton(
                                              icon: AppIcons.star,
                                              tooltip: '$star stars',
                                              color: star <= _selectedRating
                                                  ? c.brass500
                                                  : c.line,
                                              onPressed: () => setState(
                                                () => _selectedRating = star,
                                              ),
                                            ),
                                        ],
                                      ),
                                      SizedBox(height: s.sm),
                                      AppTextArea(
                                        controller: _reviewCtrl,
                                        label: 'Your review (optional)',
                                        hintText:
                                            'Acoustics, cleanliness, and campus coordination...',
                                        minLines: 2,
                                        maxLines: 3,
                                      ),
                                      SizedBox(height: s.md),
                                      AppPrimaryButton(
                                        label: 'Submit review',
                                        isLoading: _submittingReview,
                                        onPressed: () => _submitReview(detail),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ],

                      // Secondary actions at bottom (Reschedule & Cancel)
                      if (canModify) ...[
                        SizedBox(height: s.xl),
                        Divider(color: c.line, height: 1),
                        SizedBox(height: s.lg),
                        Wrap(
                          spacing: s.sm,
                          runSpacing: s.sm,
                          children: [
                            AppSecondaryButton(
                              label: 'Reschedule',
                              leadingIcon: AppIcons.calendar,
                              onPressed: () => RescheduleBookingSheet.show(
                                context,
                                booking: detail,
                                onRescheduled: (_) => controller.load(),
                              ),
                            ),
                            AppDestructiveButton(
                              label: 'Cancel booking',
                              leadingIcon: AppIcons.close,
                              onPressed: () => CancelBookingSheet.show(
                                context,
                                booking: detail,
                                onCancelled: (_) => controller.load(),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
