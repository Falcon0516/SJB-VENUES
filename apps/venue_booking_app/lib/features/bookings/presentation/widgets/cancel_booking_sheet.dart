import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/bookings/data/renter_bookings_service.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';

/// Cancel booking bottom sheet that loads `cancel-preview` refund estimate first
/// and restates the consequence clearly before confirming.
class CancelBookingSheet extends ConsumerStatefulWidget {
  const CancelBookingSheet({
    required this.booking,
    required this.onCancelled,
    super.key,
  });

  final BookingDetailDto booking;
  final ValueChanged<BookingDetailDto> onCancelled;

  static Future<void> show(
    BuildContext context, {
    required BookingDetailDto booking,
    required ValueChanged<BookingDetailDto> onCancelled,
  }) {
    return AppBottomSheet.show<void>(
      context,
      title: 'Cancel booking',
      subtitle:
          '${booking.summary.referenceCode} · ${booking.summary.venueName}',
      child: CancelBookingSheet(
        booking: booking,
        onCancelled: onCancelled,
      ),
    );
  }

  @override
  ConsumerState<CancelBookingSheet> createState() => _CancelBookingSheetState();
}

class _CancelBookingSheetState extends ConsumerState<CancelBookingSheet> {
  final TextEditingController _reasonCtrl = TextEditingController();
  CancelEstimateDto? _estimate;
  AppFailure? _error;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPreview() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await ref
        .read(renterBookingsServiceProvider)
        .previewCancellation(widget.booking.summary.id);
    if (!mounted) return;
    res.fold(
      ok: (est) => setState(() {
        _estimate = est;
        _loading = false;
      }),
      err: (f) => setState(() {
        _error = f;
        _loading = false;
      }),
    );
  }

  Future<void> _confirmCancel() async {
    final est = _estimate;
    final totalRefund = est == null
        ? 0
        : est.refundAmountPaise + est.depositRefundPaise;
    final consequence = est != null
        ? 'You will receive ${formatInrFromPaise(totalRefund)} back (${formatRefundEstimateSummary(est)}). The slot will be released immediately.'
        : 'This booking will be cancelled and the slot released immediately.';

    final ok = await ConfirmationSheet.show(
      context,
      title: 'Confirm cancellation',
      consequenceText: consequence,
      confirmLabel: 'Cancel booking',
      cancelLabel: 'Keep booking',
      destructive: true,
    );
    if (!ok || !mounted) return;

    setState(() => _submitting = true);
    final res = await ref.read(renterBookingsServiceProvider).cancelBooking(
          id: widget.booking.summary.id,
          reason: _reasonCtrl.text.trim().isEmpty
              ? 'Cancelled by renter'
              : _reasonCtrl.text.trim(),
        );
    if (!mounted) return;
    res.fold(
      ok: (updated) {
        Navigator.of(context).pop();
        widget.onCancelled(updated);
        AppToast.show(
          context,
          message: 'Booking ${updated.summary.referenceCode} cancelled.',
        );
      },
      err: (f) {
        setState(() {
          _submitting = false;
          _error = f;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (_loading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppSkeletonBox(height: 112),
          SizedBox(height: s.md),
          const AppSkeletonLine(widthFraction: 0.7),
        ],
      );
    }

    if (_error != null && _estimate == null) {
      return ErrorStateView(
        failure: _error,
        onRetry: _loadPreview,
      );
    }

    final est = _estimate;
    final totalBack =
        est == null ? 0 : est.refundAmountPaise + est.depositRefundPaise;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (est != null) ...[
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.brass100,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.brass500),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ESTIMATED REFUND', style: t.overline),
                SizedBox(height: s.xxs),
                Text(
                  formatInrFromPaise(totalBack),
                  style: t.h1.tabular.withColor(c.ink),
                ),
                SizedBox(height: s.xs),
                PriceRow(
                  label: 'Rental & fees (${est.refundPercent}%)',
                  amountPaise: est.refundAmountPaise,
                ),
                PriceRow(
                  label: 'Security deposit',
                  badge: '100% Refundable',
                  amountPaise: est.depositRefundPaise,
                ),
                SizedBox(height: s.xs),
                Text(est.explanation, style: t.caption),
              ],
            ),
          ),
          SizedBox(height: s.md),
        ],
        if (_error != null) ...[
          Text(_error!.message, style: t.caption.withColor(c.danger)),
          SizedBox(height: s.sm),
        ],
        AppTextArea(
          controller: _reasonCtrl,
          label: 'Reason for cancellation (optional)',
          hintText: 'Share why your plans changed so campus office can note it.',
          minLines: 2,
          maxLines: 3,
        ),
        SizedBox(height: s.lg),
        AppDestructiveButton(
          label: 'Review & cancel booking',
          leadingIcon: AppIcons.close,
          expanded: true,
          filled: true,
          isLoading: _submitting,
          onPressed: _submitting ? null : _confirmCancel,
        ),
      ],
    );
  }
}
