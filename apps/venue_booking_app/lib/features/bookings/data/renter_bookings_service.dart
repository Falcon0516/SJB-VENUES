import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/bookings/data/booking_local_overlay.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';

final renterBookingsServiceProvider = Provider<RenterBookingsService>((ref) {
  return RenterBookingsService(ref);
});

/// Handles renter bookings list, offline QR pass caching, invoice fetching,
/// reschedule quote + commit, cancellation preview + commit, and post-event reviews.
class RenterBookingsService {
  RenterBookingsService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;

  Future<Result<List<BookingSummaryDto>, AppFailure>> listBookings() async {
    final res = await _ref.read(bookingsRepositoryProvider).listMyBookings();
    final overlay = _ref.read(bookingLocalOverlayProvider.notifier);
    return res.fold(
      ok: (page) {
        final merged = page.items.map(overlay.resolveSummary).toList();
        return Result.ok(merged);
      },
      err: (failure) {
        final cached = _ref.read(bookingLocalOverlayProvider).cachedById.values;
        if (cached.isNotEmpty) {
          return Result.ok(cached.map((e) => e.summary).toList());
        }
        return Result.err(failure);
      },
    );
  }

  Future<Result<(BookingDetailDto, bool isOfflineFallback), AppFailure>>
      getBookingDetail(String id) async {
    final res = await _ref.read(bookingsRepositoryProvider).getBookingDetail(id);
    final overlay = _ref.read(bookingLocalOverlayProvider.notifier);
    return res.fold(
      ok: (detail) {
        final resolved = overlay.resolveDetail(detail, id) ?? detail;
        overlay.cacheDetail(resolved);
        return Result.ok((resolved, false));
      },
      err: (failure) {
        final cached = overlay.resolveDetail(null, id);
        if (cached != null) {
          return Result.ok((cached, true));
        }
        return Result.err(failure);
      },
    );
  }

  Future<Result<CancelEstimateDto, AppFailure>> previewCancellation(String id) =>
      _ref.read(bookingsRepositoryProvider).estimateCancellation(id);

  Future<Result<BookingDetailDto, AppFailure>> cancelBooking({
    required String id,
    required String reason,
  }) async {
    final res = await _ref
        .read(bookingsRepositoryProvider)
        .cancelBooking(id: id, reason: reason);
    final overlay = _ref.read(bookingLocalOverlayProvider.notifier);
    return res.fold(
      ok: (updated) {
        overlay.cacheDetail(updated);
        return Result.ok(updated);
      },
      err: Result.err,
    );
  }

  Future<Result<List<DayAvailabilityDto>, AppFailure>> loadAvailabilityForVenue(
    String venueId,
  ) {
    final now = DateTime.now().toUtc();
    return _ref.read(availabilityRepositoryProvider).getAvailability(
          venueId: venueId,
          fromUtc: now,
          toUtc: now.add(const Duration(days: 35)),
        );
  }

  Future<Result<RescheduleQuotePreview, AppFailure>> previewReschedule({
    required BookingDetailDto booking,
    required DateTime newStartsAtUtc,
    required DateTime newEndsAtUtc,
  }) async {
    final quoteRes = await _ref.read(pricingRepositoryProvider).quote(
          PriceQuoteRequestDto(
            venueId: booking.summary.venueId,
            renterCategory: RenterCategory.externalOrganisation,
            startsAtUtc: newStartsAtUtc,
            endsAtUtc: newEndsAtUtc,
          ),
        );
    return quoteRes.fold(
      err: Result.err,
      ok: (q) => Result.ok(
        RescheduleQuotePreview(
          startsAtUtc: newStartsAtUtc,
          endsAtUtc: newEndsAtUtc,
          oldTotalPaise: booking.summary.totalPayablePaise,
          newTotalPaise: q.totalPayablePaise,
          rescheduleFeePaise: 0,
        ),
      ),
    );
  }

  Future<Result<BookingDetailDto, AppFailure>> confirmReschedule({
    required BookingDetailDto booking,
    required DateTime newStartsAtUtc,
    required DateTime newEndsAtUtc,
    required int newTotalPaise,
    String? reason,
  }) async {
    if (_useFake) {
      _ref.read(bookingLocalOverlayProvider.notifier).recordReschedule(
            booking,
            newStartsAtUtc: newStartsAtUtc,
            newEndsAtUtc: newEndsAtUtc,
            newTotalPaise: newTotalPaise,
          );
      final updated = _ref
          .read(bookingLocalOverlayProvider)
          .cachedById[booking.summary.id];
      return Result.ok(updated ?? booking);
    }

    try {
      final dio = _ref.read(dioProvider);
      await dio.post<Map<String, dynamic>>(
        '/bookings/${booking.summary.id}/reschedule',
        data: {
          'starts_at': newStartsAtUtc.toIso8601String(),
          'ends_at': newEndsAtUtc.toIso8601String(),
          if (reason != null && reason.isNotEmpty) 'reason': reason,
        },
      );
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
    final refreshed = await getBookingDetail(booking.summary.id);
    return refreshed.fold(
      ok: (pair) => Result.ok(pair.$1),
      err: Result.err,
    );
  }

  Future<Result<BookingInvoiceBundle, AppFailure>> fetchInvoiceBundle(
    BookingDetailDto booking,
  ) async {
    if (_useFake) {
      final s = booking.summary;
      final q = booking.quote;
      final gst = q.gstPaise > 0
          ? q.gstPaise
          : ((q.taxableSubtotalPaise * 18) ~/ 100);
      final seq = s.referenceCode.split('-').last.padLeft(5, '0');
      return Result.ok(
        BookingInvoiceBundle(
          invoiceNumber: 'SJB/25-26/$seq',
          issuedAtIso: s.createdAtUtc.toIso8601String(),
          taxableSubtotalPaise: q.taxableSubtotalPaise,
          gstPaise: gst,
          depositPaise: q.depositPaise,
          totalPaise: s.totalPayablePaise,
          isIntraState: true,
          downloadUrl: _ref.read(profileRepositoryProvider).bookingInvoicePdfUrl(s.id),
          verificationUrl: 'https://venues.sjbit.edu.in/verify/${s.referenceCode}',
          creditNotes: s.status == BookingStatus.cancelled
              ? [
                  InvoiceCreditNoteSummary(
                    invoiceNumber: 'SJB/CN/25-26/$seq',
                    amountPaise: s.totalPayablePaise ~/ 2,
                    issuedAtIso: DateTime.now().toUtc().toIso8601String(),
                  ),
                ]
              : const [],
        ),
      );
    }

    try {
      final dio = _ref.read(dioProvider);
      final env = _ref.read(appEnvProvider);
      final resp = await dio.get<Map<String, dynamic>>(
        '/bookings/${booking.summary.id}/invoice',
      );
      final data = resp.data ?? const <String, dynamic>{};
      final rawInvoice = data['invoice'];
      final invMap = rawInvoice is Map
          ? rawInvoice.map((k, v) => MapEntry(k.toString(), v))
          : data;
      final rawTotals = invMap['totals'] ?? data['totals'];
      final totalsMap = rawTotals is Map
          ? rawTotals.map((k, v) => MapEntry(k.toString(), v))
          : const <String, dynamic>{};
      final rawCreditNotes =
          (data['credit_notes'] as List?) ??
          (invMap['credit_notes'] as List?) ??
          const [];

      final rawPdfUrl =
          (invMap['pdf_url'] ??
                  invMap['download_url'] ??
                  data['pdf_url'] ??
                  data['download_url'])
              ?.toString();
      final resolvedPdfUrl = (rawPdfUrl != null && rawPdfUrl.trim().isNotEmpty)
          ? normalizeRemoteUrl(rawPdfUrl, originBaseUrl: env.originBaseUrl)
          : _ref
              .read(profileRepositoryProvider)
              .bookingInvoicePdfUrl(booking.summary.id);
      final rawVerifyUrl =
          (invMap['verification_url'] ?? data['verification_url'])?.toString();
      final resolvedVerifyUrl =
          (rawVerifyUrl != null && rawVerifyUrl.trim().isNotEmpty)
              ? normalizeRemoteUrl(
                  rawVerifyUrl,
                  originBaseUrl: env.originBaseUrl,
                )
              : null;

      return Result.ok(
        BookingInvoiceBundle(
          invoiceNumber:
              (invMap['number'] ?? invMap['invoice_number'])?.toString() ??
                  'SJB-${booking.summary.referenceCode}',
          issuedAtIso: invMap['issued_at']?.toString() ??
              booking.summary.createdAtUtc.toIso8601String(),
          taxableSubtotalPaise:
              (totalsMap['taxable_subtotal_paise'] as num?)?.toInt() ??
                  booking.quote.taxableSubtotalPaise,
          gstPaise: (totalsMap['gst_paise'] as num?)?.toInt() ??
              booking.quote.gstPaise,
          depositPaise: (totalsMap['deposit_paise'] as num?)?.toInt() ??
              booking.quote.depositPaise,
          totalPaise: (totalsMap['total_paise'] as num?)?.toInt() ??
              booking.summary.totalPayablePaise,
          isIntraState: (totalsMap['is_intra_state'] as bool?) ?? true,
          downloadUrl: resolvedPdfUrl,
          verificationUrl: resolvedVerifyUrl,
          creditNotes: [
            for (final cn in rawCreditNotes.whereType<Map<dynamic, dynamic>>())
              InvoiceCreditNoteSummary(
                invoiceNumber:
                    (cn['number'] ?? cn['invoice_number'] ?? '').toString(),
                amountPaise:
                    ((cn['total_paise'] ?? cn['amount_paise']) as num?)
                            ?.toInt() ??
                        0,
                issuedAtIso: (cn['issued_at'] ?? '').toString(),
                downloadUrl: (cn['pdf_url'] ?? cn['download_url']) == null
                    ? null
                    : normalizeRemoteUrl(
                        (cn['pdf_url'] ?? cn['download_url']).toString(),
                        originBaseUrl: env.originBaseUrl,
                      ),
              ),
          ],
        ),
      );
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<Result<void, AppFailure>> submitReview({
    required String bookingId,
    required int rating,
    required String comment,
  }) async {
    if (_useFake) {
      _ref
          .read(bookingLocalOverlayProvider.notifier)
          .recordReview(bookingId, rating, comment);
      return const Result.ok(null);
    }

    try {
      final dio = _ref.read(dioProvider);
      await dio.post<Map<String, dynamic>>(
        '/bookings/$bookingId/review',
        data: {
          'rating': rating,
          'comment': comment,
        },
      );
      _ref
          .read(bookingLocalOverlayProvider.notifier)
          .recordReview(bookingId, rating, comment);
      return const Result.ok(null);
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }
}
