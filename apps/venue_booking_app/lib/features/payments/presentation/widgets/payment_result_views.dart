import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

/// Payment success view: Saffron blessing ripple rings (M13), check stroke,
/// lotus accent, INR amount settles, and the QR pass card rises cleanly.
class PaymentSuccessView extends StatelessWidget {
  const PaymentSuccessView({
    required this.booking,
    required this.onDownloadInvoice,
    required this.onAddToCalendar,
    required this.onViewBooking,
    super.key,
  });

  final BookingDetailDto booking;
  final VoidCallback onDownloadInvoice;
  final VoidCallback onAddToCalendar;
  final VoidCallback onViewBooking;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final summary = booking.summary;
    final qrPayload =
        booking.qrPayload ?? 'SJB-PASS:${summary.referenceCode}:${summary.id}';

    final passCard = PlasterCard(
      padding: EdgeInsets.all(s.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
              child: const Center(
                child: HeritageBanner(
                  variant: HeritageVariant.print,
                  showAddress: false,
                ),
              ),
            ),
          ),
          SizedBox(height: s.md),
          BookingPassQrCard(
            referenceCode: summary.referenceCode,
            qrPayload: qrPayload,
            venueName: summary.venueName,
            eventName: summary.eventName,
            dateRangeLabel: formatDateTimeRangeIst(
              summary.startsAtUtc,
              summary.endsAtUtc,
            ),
            guestsLabel: formatGuests(summary.attendees),
            status: summary.status,
            onShare: onAddToCalendar,
          ),
        ],
      ),
    );

    return Stack(
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.gradIndigoNight),
          ),
        ),
        const Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.35,
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.gradSunrise),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(s.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PaymentBlessing(
                      ringSize: 88,
                      passCard: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Booking confirmed',
                            textAlign: TextAlign.center,
                            style: t.h1.withColor(c.onNavy),
                          ),
                          SizedBox(height: s.xs),
                          Center(
                            child: CountUp(
                              value: summary.totalPayablePaise,
                              formatter: (v) =>
                                  '${formatInrFromPaise(v)} received',
                              style: t.h3.tabular.withColor(c.saffron300),
                            ),
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            'Reference ${summary.referenceCode} · Tax invoice issued',
                            textAlign: TextAlign.center,
                            style: t.caption.tabular.withColor(c.onNavyMuted),
                          ),
                          SizedBox(height: s.xl),
                          passCard,
                        ],
                      ),
                    ),
                    SizedBox(height: s.xl),
                    Wrap(
                      spacing: s.sm,
                      runSpacing: s.sm,
                      children: [
                        AppPrimaryButton(
                          label: 'View booking details',
                          leadingIcon: AppIcons.bookings,
                          inverted: true,
                          onPressed: onViewBooking,
                        ),
                        OutlinedButton.icon(
                          onPressed: onDownloadInvoice,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.onNavy,
                            side: BorderSide(
                              color: c.onNavy.withValues(alpha: 0.45),
                            ),
                            minimumSize: Size(s.minTouchTarget, s.buttonHeight),
                            shape: RoundedRectangleBorder(
                              borderRadius: r.mdBorder,
                            ),
                            textStyle: t.body.semibold,
                          ),
                          icon: AppIcon(
                            AppIcons.download,
                            size: 18,
                            color: c.onNavy,
                          ),
                          label: const Text('Download invoice'),
                        ),
                      ],
                    ),
                    SizedBox(height: s.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppTextButton(
                        label: 'Add event to calendar (.ics)',
                        leadingIcon: AppIcons.calendarAdd,
                        color: c.saffron400,
                        onPressed: onAddToCalendar,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Calm payment failure recovery view with exact reason, deadline reminder, and retry options.
class PaymentFailureView extends StatelessWidget {
  const PaymentFailureView({
    required this.reason,
    required this.deadlineLabel,
    required this.onRetry,
    required this.onChooseAnotherMethod,
    super.key,
  });

  final String reason;
  final String deadlineLabel;
  final VoidCallback onRetry;
  final VoidCallback onChooseAnotherMethod;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(s.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: LinenCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: c.dangerSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child:
                            AppIcon(AppIcons.alert, size: 26, color: c.danger),
                      ),
                    ),
                  ),
                  SizedBox(height: s.md),
                  Text('Payment could not be completed', style: t.h2),
                  SizedBox(height: s.xs),
                  Text(reason, style: t.body.withColor(c.inkMuted)),
                  SizedBox(height: s.md),
                  Container(
                    padding: EdgeInsets.all(s.sm),
                    decoration: BoxDecoration(
                      color: c.brass100,
                      borderRadius: r.smBorder,
                    ),
                    child: Row(
                      children: [
                        AppIcon(AppIcons.clock, size: 16, color: c.brass500),
                        SizedBox(width: s.xs),
                        Expanded(
                          child: Text(
                            'Your slot hold remains active — $deadlineLabel.',
                            style: t.caption.semibold.tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: s.lg),
                  AppPrimaryButton(
                    label: 'Try again',
                    leadingIcon: AppIcons.refresh,
                    expanded: true,
                    onPressed: onRetry,
                  ),
                  SizedBox(height: s.sm),
                  AppSecondaryButton(
                    label: 'Choose another method',
                    leadingIcon: AppIcons.wallet,
                    expanded: true,
                    onPressed: onChooseAnotherMethod,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calm confirmation-in-progress view shown when webhook delivery takes longer than polling.
class PaymentPendingConfirmationView extends StatelessWidget {
  const PaymentPendingConfirmationView({
    required this.referenceCode,
    required this.onRefreshStatus,
    required this.onViewBooking,
    super.key,
  });

  final String referenceCode;
  final VoidCallback onRefreshStatus;
  final VoidCallback onViewBooking;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(s.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: LinenCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: c.brass100,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: AppIcon(
                          AppIcons.clock,
                          size: 26,
                          color: c.brass500,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: s.md),
                  Text('Confirmation in progress', style: t.h2),
                  SizedBox(height: s.xs),
                  Text(
                    "Payment received. We're confirming your booking. You'll be notified.",
                    style: t.body.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.md),
                  Container(
                    padding: EdgeInsets.all(s.sm),
                    decoration: BoxDecoration(
                      color: c.infoSoft,
                      borderRadius: r.smBorder,
                    ),
                    child: Row(
                      children: [
                        AppIcon(AppIcons.shieldCheck, size: 16, color: c.info),
                        SizedBox(width: s.xs),
                        Expanded(
                          child: Text(
                            'Booking $referenceCode will unlock its QR pass and GST invoice automatically once gateway verification finishes.',
                            style: t.caption.tabular,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: s.lg),
                  AppPrimaryButton(
                    label: 'Check confirmation status',
                    leadingIcon: AppIcons.refresh,
                    expanded: true,
                    onPressed: onRefreshStatus,
                  ),
                  SizedBox(height: s.sm),
                  AppSecondaryButton(
                    label: 'View booking',
                    leadingIcon: AppIcons.bookings,
                    expanded: true,
                    onPressed: onViewBooking,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
