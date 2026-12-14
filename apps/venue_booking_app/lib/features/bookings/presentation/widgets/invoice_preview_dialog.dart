import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/bookings/data/booking_file_actions.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';

/// Displays an issued GST tax invoice bundle (plus any credit notes) with
/// direct PDF download into the phone's Downloads/Files app (+ Open & Share).
class InvoicePreviewDialog extends ConsumerStatefulWidget {
  const InvoicePreviewDialog({
    required this.booking,
    required this.bundle,
    super.key,
  });

  final BookingDetailDto booking;
  final BookingInvoiceBundle bundle;

  static Future<void> show(
    BuildContext context, {
    required BookingDetailDto booking,
    required BookingInvoiceBundle bundle,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => InvoicePreviewDialog(
        booking: booking,
        bundle: bundle,
      ),
    );
  }

  @override
  ConsumerState<InvoicePreviewDialog> createState() =>
      _InvoicePreviewDialogState();
}

class _InvoicePreviewDialogState extends ConsumerState<InvoicePreviewDialog> {
  bool _saving = false;

  Future<void> _downloadAndSavePdf() async {
    setState(() => _saving = true);
    final saver = ref.read(deviceFileSaverProvider);
    final result = await BookingFileActions.saveInvoicePdfToDevice(
      ref,
      bookingId: widget.booking.summary.id,
      invoiceNumber: widget.bundle.invoiceNumber,
      fallbackPdfUrl: widget.bundle.downloadUrl,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isOk) {
      final nav = Navigator.of(context);
      final rootCtx = nav.context;
      if (nav.canPop()) {
        nav.pop();
      }
      if (rootCtx.mounted) {
        await BookingFileActions.presentSavedOutcome(
          rootCtx,
          saver: saver,
          result: result,
          successHeading: 'Invoice saved to Files',
          emptyFailureMessage: 'Could not save invoice PDF.',
        );
      }
      return;
    }
    await BookingFileActions.presentSavedOutcome(
      context,
      saver: saver,
      result: result,
      successHeading: 'Invoice saved to Files',
      emptyFailureMessage: 'Could not save invoice PDF.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final bundle = widget.bundle;
    final booking = widget.booking;
    final cgst = bundle.gstPaise ~/ 2;
    final sgst = bundle.gstPaise - cgst;

    return AppDialog(
      title: 'Tax Invoice ${bundle.invoiceNumber}',
      icon: AppIcons.receipt,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${booking.summary.venueName} · ${booking.summary.referenceCode}',
            style: t.caption.tabular,
          ),
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.ivory100,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              children: [
                PriceRow(
                  label: 'Taxable subtotal',
                  amountPaise: bundle.taxableSubtotalPaise,
                ),
                if (bundle.isIntraState) ...[
                  PriceRow(label: 'CGST (9%)', amountPaise: cgst),
                  PriceRow(label: 'SGST (9%)', amountPaise: sgst),
                ] else
                  PriceRow(label: 'IGST (18%)', amountPaise: bundle.gstPaise),
                if (bundle.depositPaise > 0)
                  PriceRow(
                    label: 'Security deposit',
                    badge: 'Refundable',
                    amountPaise: bundle.depositPaise,
                  ),
                Divider(color: c.line, height: 1),
                PriceRow(
                  label: 'Invoice total',
                  amountPaise: bundle.totalPaise,
                  emphasize: true,
                ),
              ],
            ),
          ),
          if (bundle.creditNotes.isNotEmpty) ...[
            SizedBox(height: s.md),
            Text('Credit notes', style: t.caption.semibold),
            SizedBox(height: s.xs),
            for (final cn in bundle.creditNotes)
              PriceRow(
                label: cn.invoiceNumber,
                amountPaise: cn.amountPaise,
                isDeduction: true,
              ),
          ],
          SizedBox(height: s.md),
          Text(
            'Saves directly into Downloads/SJB Venue Hub as a PDF document.',
            style: t.caption.withColor(c.inkMuted),
          ),
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: _saving ? 'Saving PDF…' : 'Save PDF to Files',
          leadingIcon: AppIcons.download,
          isLoading: _saving,
          onPressed: _saving ? null : _downloadAndSavePdf,
        ),
      ],
    );
  }
}
