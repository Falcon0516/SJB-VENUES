import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/bookings/data/booking_file_actions.dart';
import 'package:venue_booking_app/features/bookings/data/renter_bookings_service.dart';
import 'package:venue_booking_app/features/payments/controllers/payment_controller.dart';
import 'package:venue_booking_app/features/payments/data/gateway/razorpay_checkout_gateway.dart';
import 'package:venue_booking_app/features/payments/models/payment_models.dart';
import 'package:venue_booking_app/features/payments/presentation/widgets/mock_checkout_sheet.dart';
import 'package:venue_booking_app/features/payments/presentation/widgets/payment_result_views.dart';

/// Complete payment entry flow: conditions acknowledgement -> provider-aware checkout
/// (`mock` or `razorpay`) -> webhook confirmation polling -> animated QR pass result.
class PaymentFlowPage extends ConsumerStatefulWidget {
  const PaymentFlowPage({
    required this.bookingId,
    required this.onBack,
    required this.onViewBooking,
    this.onDownloadInvoice,
    this.onAddToCalendar,
    super.key,
  });

  final String bookingId;
  final VoidCallback onBack;
  final ValueChanged<String> onViewBooking;
  final ValueChanged<String>? onDownloadInvoice;
  final ValueChanged<String>? onAddToCalendar;

  @override
  ConsumerState<PaymentFlowPage> createState() => _PaymentFlowPageState();
}

class _PaymentFlowPageState extends ConsumerState<PaymentFlowPage> {
  Timer? _deadlineTimer;
  bool _conditionsAgreed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(paymentControllerProvider.notifier)
            .initialize(widget.bookingId);
      }
    });
    _deadlineTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _deadlineTimer?.cancel();
    super.dispose();
  }

  String _colorHex(Color color) {
    final rgb = color.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  Future<void> _launchCheckout() async {
    final themeHex = _colorHex(AppColors.light.navy900);
    final ctrl = ref.read(paymentControllerProvider.notifier);
    final order = await ctrl.createOrder();
    if (order == null || !mounted) return;

    if (order.provider == CheckoutProviderKind.mock) {
      final outcome = await MockCheckoutSheet.show(context, order: order);
      if (!mounted) return;
      if (outcome == null) {
        ctrl.cancelCheckoutModal();
      } else {
        await ctrl.handleMockOutcome(outcome);
      }
      return;
    }

    final gateway = ref.read(razorpayCheckoutGatewayProvider);
    final result = await gateway.openCheckout(
      RazorpayCheckoutRequest(
        keyId: order.keyId,
        orderId: order.orderId,
        amountPaise: order.amountPaise,
        currency: order.currency,
        receipt: order.receipt,
        description: 'Booking ${order.receipt}',
        themeColorHex: themeHex,
        prefillName: order.prefillName,
        prefillEmail: order.prefillEmail,
        prefillPhone: order.prefillPhone,
      ),
    );
    if (!mounted) return;
    await ctrl.handleGatewayResult(result);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paymentControllerProvider);
    final ctrl = ref.read(paymentControllerProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (state.phase == PaymentFlowPhase.succeeded && state.booking != null) {
      final b = state.booking!;
      return Scaffold(
        backgroundColor: c.navy900,
        body: PaymentSuccessView(
          booking: b,
          onDownloadInvoice: () async {
            if (widget.onDownloadInvoice != null) {
              widget.onDownloadInvoice!(b.summary.id);
              return;
            }
            final bundleRes = await ref
                .read(renterBookingsServiceProvider)
                .fetchInvoiceBundle(b);
            if (!context.mounted) return;
            final bundle = bundleRes.getOrNull;
            await BookingFileActions.downloadAndSaveInvoicePdf(
              context,
              ref,
              bookingId: b.summary.id,
              invoiceNumber:
                  bundle?.invoiceNumber ?? 'SJB-${b.summary.referenceCode}',
              fallbackPdfUrl: bundle?.downloadUrl,
            );
          },
          onAddToCalendar: () {
            if (widget.onAddToCalendar != null) {
              widget.onAddToCalendar!(b.summary.id);
              return;
            }
            BookingFileActions.saveAndExportBookingIcs(
              context,
              ref,
              referenceCode: b.summary.referenceCode,
              title: b.summary.eventName,
              venueName: b.summary.venueName,
              startsAtUtc: b.summary.startsAtUtc,
              endsAtUtc: b.summary.endsAtUtc,
              description: b.purpose.isNotEmpty ? b.purpose : null,
            );
          },
          onViewBooking: () => widget.onViewBooking(b.summary.id),
        ),
      );
    }

    if (state.phase == PaymentFlowPhase.loading) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(s.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSkeletonLine(widthFraction: 0.4, height: 28),
                SizedBox(height: s.lg),
                const AppSkeletonBox(height: 180),
                SizedBox(height: s.md),
                const AppSkeletonBox(height: 120),
              ],
            ),
          ),
        ),
      );
    }

    if (state.phase == PaymentFlowPhase.verifying ||
        state.phase == PaymentFlowPhase.confirmingWebhook) {
      final isVerifying = state.phase == PaymentFlowPhase.verifying;
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(s.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: LinenCard(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.isTestModeKey) ...[
                        const StatusPill(
                          label: 'Test Mode · No real money is charged',
                          tone: StatusTone.brass,
                          icon: AppIcons.shieldCheck,
                        ),
                        SizedBox(height: s.md),
                      ],
                      const BrassArcIndicator(size: 40),
                      SizedBox(height: s.lg),
                      Text(
                        isVerifying
                            ? 'Verifying payment'
                            : 'Confirming your payment',
                        style: t.h2,
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: s.xs),
                      Text(
                        isVerifying
                            ? 'Checking the payment gateway signature before confirming your booking.'
                            : 'Waiting for payment gateway verification before issuing your QR pass and GST invoice.',
                        style: t.body.withColor(c.inkMuted),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (state.phase == PaymentFlowPhase.pendingConfirmation &&
        state.booking != null) {
      final b = state.booking!;
      return Scaffold(
        backgroundColor: c.ivory50,
        body: PaymentPendingConfirmationView(
          referenceCode: b.summary.referenceCode,
          onRefreshStatus: ctrl.refreshPendingStatus,
          onViewBooking: () => widget.onViewBooking(b.summary.id),
        ),
      );
    }

    if (state.phase == PaymentFlowPhase.failed) {
      final deadlineLabel = formatPaymentDeadlineCountdown(
        state.booking?.paymentDeadlineUtc ??
            DateTime.now().toUtc().add(const Duration(minutes: 15)),
      );
      return Scaffold(
        backgroundColor: c.ivory50,
        body: PaymentFailureView(
          reason: state.failureReason ?? 'Unable to complete payment.',
          deadlineLabel: deadlineLabel,
          onRetry: () {
            ctrl.retryPayment();
            _launchCheckout();
          },
          onChooseAnotherMethod: () {
            ctrl.retryPayment();
            _launchCheckout();
          },
        ),
      );
    }

    final booking = state.booking;
    if (booking == null) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Center(
            child: ErrorStateView(
              failure: state.error,
              onRetry: () => ctrl.initialize(widget.bookingId),
            ),
          ),
        ),
      );
    }

    final deadlineUtc = booking.paymentDeadlineUtc ??
        booking.summary.createdAtUtc.add(const Duration(hours: 24));
    final deadlineText = formatPaymentDeadlineCountdown(deadlineUtc);

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.sm),
                  child: Row(
                    children: [
                      AppIconButton(
                        icon: AppIcons.back,
                        tooltip: 'Back',
                        onPressed: widget.onBack,
                      ),
                      SizedBox(width: s.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              state.phase == PaymentFlowPhase.needsConditions
                                  ? 'Approval conditions'
                                  : 'Complete payment',
                              style: t.h2,
                            ),
                            Text(
                              '${booking.summary.referenceCode} · ${booking.summary.venueName}',
                              style: t.caption.tabular,
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: deadlineText,
                        tone: StatusTone.brass,
                        icon: AppIcons.clock,
                      ),
                    ],
                  ),
                ),
                Divider(color: c.line, height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(s.lg),
                    child: state.phase == PaymentFlowPhase.needsConditions
                        ? _ConditionsStep(
                            conditionsText: booking.conditionsText ?? '',
                            agreed: _conditionsAgreed,
                            onAgreedChanged: (v) =>
                                setState(() => _conditionsAgreed = v),
                            onContinue: () async {
                              await ctrl.confirmConditions();
                            },
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (state.isTestModeKey) ...[
                                Container(
                                  padding: EdgeInsets.all(s.sm),
                                  decoration: BoxDecoration(
                                    color: c.brass100,
                                    borderRadius: r.mdBorder,
                                    border: Border.all(color: c.brass500),
                                  ),
                                  child: Row(
                                    children: [
                                      AppIcon(
                                        AppIcons.shieldCheck,
                                        size: 16,
                                        color: c.brass500,
                                      ),
                                      SizedBox(width: s.xs),
                                      Expanded(
                                        child: Text(
                                          'Test Mode · No real money is charged',
                                          style: t.caption.semibold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(height: s.md),
                              ],
                              if (state.phase ==
                                  PaymentFlowPhase.dismissed) ...[
                                Container(
                                  padding: EdgeInsets.all(s.md),
                                  decoration: BoxDecoration(
                                    color: c.warningSoft,
                                    borderRadius: r.mdBorder,
                                  ),
                                  child: Row(
                                    children: [
                                      AppIcon(
                                        AppIcons.alert,
                                        size: 18,
                                        color: c.warning,
                                      ),
                                      SizedBox(width: s.sm),
                                      Expanded(
                                        child: Text(
                                          'Checkout was closed before payment completed. Your hold is still active — tap Pay to resume.',
                                          style: t.body,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(height: s.md),
                              ],
                              if (state.resumedFromInterruptedPayment) ...[
                                Container(
                                  padding: EdgeInsets.all(s.md),
                                  decoration: BoxDecoration(
                                    color: c.infoSoft,
                                    borderRadius: r.mdBorder,
                                  ),
                                  child: Row(
                                    children: [
                                      AppIcon(
                                        AppIcons.info,
                                        size: 18,
                                        color: c.info,
                                      ),
                                      SizedBox(width: s.sm),
                                      Expanded(
                                        child: Text(
                                          'We resumed your pending payment session. Review the amount and complete checkout.',
                                          style: t.body,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(height: s.md),
                              ],
                              ClipRRect(
                                borderRadius: r.mdBorder,
                                child: Stack(
                                  children: [
                                    PlasterCard(
                                      showWindowLight: true,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'TOTAL PAYABLE',
                                            style: t.overline
                                                .withColor(c.saffron400),
                                          ),
                                          SizedBox(height: s.xxs),
                                          Text(
                                            formatInrFromPaise(
                                              booking.summary.totalPayablePaise,
                                            ),
                                            style: t.display.tabular
                                                .withColor(c.saffron300),
                                          ),
                                          SizedBox(height: s.xs),
                                          Text(
                                            '${booking.summary.eventName} · ${formatDateTimeRangeIst(booking.summary.startsAtUtc, booking.summary.endsAtUtc)}',
                                            style:
                                                t.body.withColor(c.onNavyMuted),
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
                              OpenSection(
                                title: 'Server-verified breakdown',
                                showTopRule: false,
                                child: LinenCard(
                                  child: PriceBreakdown(
                                    items: buildPriceBreakdownLines(
                                      booking.quote,
                                      isIntraState: true,
                                    ),
                                    depositPaise: booking.quote.depositPaise,
                                    totalPaise: booking.quote.totalPayablePaise,
                                    taxNote: booking.quote.taxSummaryNote,
                                    animateTotal: false,
                                  ),
                                ),
                              ),
                              SizedBox(height: s.lg),
                              AppPrimaryButton(
                                label:
                                    'Pay ${formatInrFromPaise(booking.summary.totalPayablePaise)}',
                                leadingIcon: AppIcons.wallet,
                                expanded: true,
                                isLoading: state.phase ==
                                    PaymentFlowPhase.creatingOrder,
                                onPressed: _launchCheckout,
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConditionsStep extends StatelessWidget {
  const _ConditionsStep({
    required this.conditionsText,
    required this.agreed,
    required this.onAgreedChanged,
    required this.onContinue,
  });

  final String conditionsText;
  final bool agreed;
  final ValueChanged<bool> onAgreedChanged;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            color: c.brass100,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.brass500),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(AppIcons.shieldCheck, size: 20, color: c.brass500),
              SizedBox(width: s.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Approved with conditions', style: t.h3),
                    SizedBox(height: s.xxs),
                    Text(
                      'Please review and acknowledge the office conditions below before paying.',
                      style: t.body,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: s.lg),
        LinenCard(
          child: Text(conditionsText, style: t.bodyLarge),
        ),
        SizedBox(height: s.md),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: agreed,
          onChanged: (v) => onAgreedChanged(v ?? false),
          title: Text(
            'I acknowledge and agree to comply with these approval conditions.',
            style: t.body.semibold,
          ),
        ),
        SizedBox(height: s.lg),
        AppPrimaryButton(
          label: 'Acknowledge & proceed to payment',
          leadingIcon: AppIcons.check,
          expanded: true,
          onPressed: agreed ? onContinue : null,
        ),
      ],
    );
  }
}
