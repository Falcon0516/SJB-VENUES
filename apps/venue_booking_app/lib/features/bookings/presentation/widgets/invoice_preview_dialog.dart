import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';

/// Displays an issued GST tax invoice bundle (plus any credit notes)
/// with one-tap download URL / reference copy.
class InvoicePreviewDialog extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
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
          if (bundle.downloadUrl != null) ...[
            SizedBox(height: s.md),
            Text(
              'PDF URL: ${bundle.downloadUrl}',
              style: t.caption.withColor(c.inkMuted),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Copy PDF link',
          leadingIcon: AppIcons.download,
          onPressed: () {
            Clipboard.setData(
              ClipboardData(
                text: bundle.downloadUrl ?? bundle.invoiceNumber,
              ),
            );
            Navigator.of(context).pop();
            AppToast.show(
              context,
              message: 'Invoice ${bundle.invoiceNumber} link ready.',
              tone: AppToastTone.success,
            );
          },
        ),
      ],
    );
  }
}
