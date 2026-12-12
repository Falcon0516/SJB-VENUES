import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/atrium_asset_video.dart';

/// Payment success view: brass ring draws (500 ms), check strokes in,
/// INR amount settles, and the QR pass card rises with a gentle spring.
class PaymentSuccessView extends StatefulWidget {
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
  State<PaymentSuccessView> createState() => _PaymentSuccessViewState();
}

class _PaymentSuccessViewState extends State<PaymentSuccessView> {
  bool _passRevealed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _passRevealed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduce = context.motionPrefs.reduceMotion;
    final summary = widget.booking.summary;
    final qrPayload =
        widget.booking.qrPayload ?? 'SJB-PASS:${summary.referenceCode}:${summary.id}';

    return Stack(
      children: [
        // Architectural navy plaster backdrop + glowing atrium confirmation loop
        Positioned.fill(
          child: ColoredBox(
            color: c.navy900,
            child: WindowLightOverlay(
              child: Opacity(
                opacity: 0.45,
                child: AtriumAssetVideoPlayer(
                  assetPath: 'assets/videos/confirmation_atrium_glow.mp4',
                  poster: Image(
                    image: AppDecorAssets.navyPlaster.fullImage(),
                    fit: BoxFit.cover,
                  ),
                ),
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
                    Center(
                      child: SizedBox(
                        width: 112,
                        height: 92,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              right: 0,
                              bottom: 0,
                              width: 52,
                              height: 52,
                              child: Opacity(
                                opacity: 0.85,
                                child: A08DecorAssetImage(
                                  assetPath:
                                      A08Assets.objectCard('wax_brass_seal'),
                                  fallbackIcon: AppIcons.stampApproved,
                                  darkSurface: true,
                                ),
                              ),
                            ),
                            AnimatedCheck(
                              size: 88,
                              ringColor: c.brass500,
                              checkColor: c.onNavy,
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: s.lg),
                    Text(
                      'Booking confirmed',
                      textAlign: TextAlign.center,
                      style: t.h1.withColor(c.onNavy),
                    ),
                    SizedBox(height: s.xs),
                    Center(
                      child: CountUp(
                        value: summary.totalPayablePaise,
                        formatter: (v) => '${formatInrFromPaise(v)} received',
                        style: t.h3.tabular.withColor(c.brass500),
                      ),
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      'Reference ${summary.referenceCode} · Tax invoice issued',
                      textAlign: TextAlign.center,
                      style: t.caption.tabular.withColor(c.onNavyMuted),
                    ),
                    SizedBox(height: s.xl),
                    AnimatedOpacity(
                      opacity: _passRevealed ? 1 : 0,
                      duration: reduce ? Duration.zero : context.motion.hero,
                      curve: context.motion.curveDecelerate,
                      child: AnimatedSlide(
                        offset: _passRevealed || reduce
                            ? Offset.zero
                            : const Offset(0, 0.08),
                        duration: reduce ? Duration.zero : context.motion.hero,
                        curve: context.motion.curveStandard,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: Opacity(
                                opacity: 0.08,
                                child: A08DecorAssetImage(
                                  assetPath: A08Assets.objectCard('pass_card'),
                                  fallbackIcon: AppIcons.ticketPass,
                                  darkSurface: true,
                                ),
                              ),
                            ),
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
                              onShare: widget.onAddToCalendar,
                            ),
                          ],
                        ),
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
                          onPressed: widget.onViewBooking,
                        ),
                        AppSecondaryButton(
                          label: 'Download invoice',
                          leadingIcon: AppIcons.download,
                          onPressed: widget.onDownloadInvoice,
                        ),
                      ],
                    ),
                    SizedBox(height: s.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppTextButton(
                        label: 'Add event to calendar (.ics)',
                        leadingIcon: AppIcons.calendarAdd,
                        color: c.brass500,
                        onPressed: widget.onAddToCalendar,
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
                        child: AppIcon(AppIcons.alert, size: 26, color: c.danger),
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
