import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

enum BookingTab {
  upcoming('upcoming', 'Upcoming'),
  pending('pending', 'Pending'),
  past('past', 'Past'),
  cancelled('cancelled', 'Cancelled');

  const BookingTab(this.wireValue, this.label);
  final String wireValue;
  final String label;

  bool matches(BookingStatus status) => switch (this) {
        BookingTab.upcoming => const {
            BookingStatus.confirmed,
            BookingStatus.approved,
            BookingStatus.paymentPending,
          }.contains(status),
        BookingTab.pending => const {
            BookingStatus.requested,
            BookingStatus.underReview,
            BookingStatus.needsChanges,
            BookingStatus.draft,
          }.contains(status),
        BookingTab.past => const {
            BookingStatus.completed,
            BookingStatus.expired,
          }.contains(status),
        BookingTab.cancelled => const {
            BookingStatus.cancelled,
            BookingStatus.rejected,
          }.contains(status),
      };
}

enum BookingViewMode { list, calendar }

@immutable
class InvoiceCreditNoteSummary {
  const InvoiceCreditNoteSummary({
    required this.invoiceNumber,
    required this.amountPaise,
    required this.issuedAtIso,
    this.downloadUrl,
  });

  final String invoiceNumber;
  final int amountPaise;
  final String issuedAtIso;
  final String? downloadUrl;
}

@immutable
class BookingInvoiceBundle {
  const BookingInvoiceBundle({
    required this.invoiceNumber,
    required this.issuedAtIso,
    required this.taxableSubtotalPaise,
    required this.gstPaise,
    required this.depositPaise,
    required this.totalPaise,
    required this.isIntraState,
    this.downloadUrl,
    this.verificationUrl,
    this.creditNotes = const <InvoiceCreditNoteSummary>[],
  });

  final String invoiceNumber;
  final String issuedAtIso;
  final int taxableSubtotalPaise;
  final int gstPaise;
  final int depositPaise;
  final int totalPaise;
  final bool isIntraState;
  final String? downloadUrl;
  final String? verificationUrl;
  final List<InvoiceCreditNoteSummary> creditNotes;
}

@immutable
class RescheduleQuotePreview {
  const RescheduleQuotePreview({
    required this.startsAtUtc,
    required this.endsAtUtc,
    required this.oldTotalPaise,
    required this.newTotalPaise,
    required this.rescheduleFeePaise,
  });

  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
  final int oldTotalPaise;
  final int newTotalPaise;
  final int rescheduleFeePaise;

  int get netDifferencePaise => (newTotalPaise + rescheduleFeePaise) - oldTotalPaise;
}

/// Builds a pure RFC 5545 `.ics` calendar entry for a booking in UTC with IST summary.
String buildBookingIcsContent(BookingDetailDto detail) {
  final s = detail.summary;
  String fmtUtc(DateTime dt) {
    final u = dt.toUtc();
    return '${u.year.toString().padLeft(4, '0')}'
        '${u.month.toString().padLeft(2, '0')}'
        '${u.day.toString().padLeft(2, '0')}T'
        '${u.hour.toString().padLeft(2, '0')}'
        '${u.minute.toString().padLeft(2, '0')}'
        '${u.second.toString().padLeft(2, '0')}Z';
  }

  String esc(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('\n', r'\n')
      .replaceAll(',', r'\,')
      .replaceAll(';', r'\;');

  final now = fmtUtc(DateTime.now().toUtc());
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//SJB Institute of Technology//SJB Venue Hub//EN',
    'BEGIN:VEVENT',
    'UID:${s.referenceCode}@sjbit.edu.in',
    'DTSTAMP:$now',
    'DTSTART:${fmtUtc(s.startsAtUtc)}',
    'DTEND:${fmtUtc(s.endsAtUtc)}',
    'SUMMARY:${esc('${s.eventName} (${s.venueName})')}',
    'LOCATION:${esc('${s.venueName}, SJB Institute of Technology, Kengeri, Bengaluru')}',
    'DESCRIPTION:${esc('Booking ${s.referenceCode} · ${formatGuests(s.attendees)} · ${detail.purpose}')}',
    'END:VEVENT',
    'END:VCALENDAR',
  ].join('\r\n');
}

/// Renders a human-friendly refund estimate line from [CancelEstimateDto].
String formatRefundEstimateSummary(CancelEstimateDto estimate) {
  final totalBack = estimate.refundAmountPaise + estimate.depositRefundPaise;
  return '${estimate.refundPercent}% rental refund (${formatInrFromPaise(estimate.refundAmountPaise)}) '
      '+ ${formatInrFromPaise(estimate.depositRefundPaise)} security deposit = '
      '${formatInrFromPaise(totalBack)} total refund';
}
