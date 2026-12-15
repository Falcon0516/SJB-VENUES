import 'dart:async';
import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';

const String kCachedBookingsKey = 'sjb_cached_bookings';
const String kCachedReviewsKey = 'sjb_cached_reviews';

String cachedBookingsStorageKeyForUser(String? userId) =>
    renterCacheKey(kCachedBookingsKey, userId);

String cachedReviewsStorageKeyForUser(String? userId) =>
    renterCacheKey(kCachedReviewsKey, userId);

@immutable
class CachedBookingReview {
  const CachedBookingReview({
    required this.rating,
    required this.comment,
    required this.submittedAtIso,
  });

  factory CachedBookingReview.fromJson(Map<String, dynamic> json) =>
      CachedBookingReview(
        rating: (json['rating'] as num?)?.toInt() ?? 5,
        comment: (json['comment'] as String?) ?? '',
        submittedAtIso: (json['submitted_at_iso'] as String?) ?? '',
      );

  final int rating;
  final String comment;
  final String submittedAtIso;

  Map<String, dynamic> toJson() => {
        'rating': rating,
        'comment': comment,
        'submitted_at_iso': submittedAtIso,
      };
}

/// Shared local state overlay & offline cache for renter bookings (`QR pass`,
/// payment confirmation updates, reschedules, condition acknowledgements, and reviews).
final bookingLocalOverlayProvider =
    NotifierProvider<BookingLocalOverlayNotifier, BookingLocalOverlayState>(
  BookingLocalOverlayNotifier.new,
);

@immutable
class BookingLocalOverlayState {
  const BookingLocalOverlayState({
    this.cachedById = const <String, BookingDetailDto>{},
    this.acknowledgedConditionBookingIds = const <String>{},
    this.reviewsByBookingId = const <String, CachedBookingReview>{},
  });

  final Map<String, BookingDetailDto> cachedById;
  final Set<String> acknowledgedConditionBookingIds;
  final Map<String, CachedBookingReview> reviewsByBookingId;

  BookingLocalOverlayState copyWith({
    Map<String, BookingDetailDto>? cachedById,
    Set<String>? acknowledgedConditionBookingIds,
    Map<String, CachedBookingReview>? reviewsByBookingId,
  }) {
    return BookingLocalOverlayState(
      cachedById: cachedById ?? this.cachedById,
      acknowledgedConditionBookingIds: acknowledgedConditionBookingIds ??
          this.acknowledgedConditionBookingIds,
      reviewsByBookingId: reviewsByBookingId ?? this.reviewsByBookingId,
    );
  }
}

class BookingLocalOverlayNotifier extends Notifier<BookingLocalOverlayState> {
  String? _lastSignedInUserId;

  String? get _currentUserId {
    try {
      final auth = ref.read(authControllerProvider);
      if (auth.isSignedIn && auth.user?.roleType == UserRoleType.renter) {
        return auth.user?.id;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  SharedPreferences? _tryPrefs() {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  @override
  BookingLocalOverlayState build() {
    final userId = ref.watch(
      authControllerProvider.select(
        (s) => s.isSignedIn && s.user?.roleType == UserRoleType.renter
            ? s.user?.id
            : null,
      ),
    );
    final prefs = _tryPrefs();
    final prevId = _lastSignedInUserId;
    if (prevId != null && userId == null && prefs != null) {
      unawaited(prefs.remove(cachedBookingsStorageKeyForUser(prevId)));
      unawaited(prefs.remove(cachedReviewsStorageKeyForUser(prevId)));
    }
    _lastSignedInUserId = userId;

    final cached = <String, BookingDetailDto>{};
    final reviews = <String, CachedBookingReview>{};

    final rawBookings = prefs?.getString(cachedBookingsStorageKeyForUser(userId));
    if (rawBookings != null && rawBookings.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBookings);
        if (decoded is Map<String, dynamic>) {
          for (final e in decoded.entries) {
            if (e.value is Map) {
              final detail = _decodeDetail(
                (e.value as Map).map((k, v) => MapEntry(k.toString(), v)),
              );
              if (detail != null) {
                cached[e.key] = detail;
              }
            }
          }
        }
      } catch (_) {}
    }

    final rawReviews = prefs?.getString(cachedReviewsStorageKeyForUser(userId));
    if (rawReviews != null && rawReviews.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawReviews);
        if (decoded is Map<String, dynamic>) {
          for (final e in decoded.entries) {
            if (e.value is Map) {
              reviews[e.key] = CachedBookingReview.fromJson(
                (e.value as Map).map((k, v) => MapEntry(k.toString(), v)),
              );
            }
          }
        }
      } catch (_) {}
    }

    return BookingLocalOverlayState(
      cachedById: cached,
      reviewsByBookingId: reviews,
    );
  }

  /// Clears user-scoped cached bookings and reviews for [userId] (or current user).
  Future<void> clearLocalAccountData({String? userId}) async {
    final targetId = userId ?? _currentUserId;
    final prefs = _tryPrefs();
    if (prefs != null) {
      await prefs.remove(cachedBookingsStorageKeyForUser(targetId));
      await prefs.remove(cachedReviewsStorageKeyForUser(targetId));
    }
    if (targetId == _currentUserId) {
      state = const BookingLocalOverlayState();
    }
  }

  void cacheDetail(BookingDetailDto detail) {
    final next = Map<String, BookingDetailDto>.from(state.cachedById);
    next[detail.summary.id] = detail;
    state = state.copyWith(cachedById: next);
    _persistBookings(next);
  }

  void markConditionsAcknowledged(String bookingId) {
    final next = Set<String>.from(state.acknowledgedConditionBookingIds)
      ..add(bookingId);
    state = state.copyWith(acknowledgedConditionBookingIds: next);
  }

  void markConfirmedAfterPayment(BookingDetailDto existing) {
    final now = DateTime.now().toUtc();
    final refCode = existing.summary.referenceCode;
    final id = existing.summary.id;
    final confirmed = BookingDetailDto(
      summary: BookingSummaryDto(
        id: id,
        referenceCode: refCode,
        venueId: existing.summary.venueId,
        venueName: existing.summary.venueName,
        eventName: existing.summary.eventName,
        renterName: existing.summary.renterName,
        organisationName: existing.summary.organisationName,
        startsAtUtc: existing.summary.startsAtUtc,
        endsAtUtc: existing.summary.endsAtUtc,
        attendees: existing.summary.attendees,
        totalPayablePaise: existing.summary.totalPayablePaise,
        status: BookingStatus.confirmed,
        needsPrincipal: existing.summary.needsPrincipal,
        escalationReason: existing.summary.escalationReason,
        createdAtUtc: existing.summary.createdAtUtc,
        venueThumbUrl: existing.summary.venueThumbUrl,
      ),
      purpose: existing.purpose,
      quote: existing.quote,
      checks: existing.checks,
      events: [
        ...existing.events,
        BookingEventDto(
          id: '$id-ev-pay-${now.millisecondsSinceEpoch}',
          type: BookingEventType.paymentCaptured,
          title: 'Payment captured',
          note: 'Razorpay / mock webhook confirmed capture.',
          occurredAtUtc: now,
        ),
        BookingEventDto(
          id: '$id-ev-conf-${now.millisecondsSinceEpoch}',
          type: BookingEventType.confirmed,
          title: 'Booking confirmed & QR pass issued',
          occurredAtUtc: now,
        ),
      ],
      conditionsText: existing.conditionsText,
      qrPayload: existing.qrPayload ?? 'SJB-PASS:$refCode:$id',
    );
    cacheDetail(confirmed);
  }

  void recordReschedule(
    BookingDetailDto existing, {
    required DateTime newStartsAtUtc,
    required DateTime newEndsAtUtc,
    required int newTotalPaise,
  }) {
    final now = DateTime.now().toUtc();
    final updated = BookingDetailDto(
      summary: BookingSummaryDto(
        id: existing.summary.id,
        referenceCode: existing.summary.referenceCode,
        venueId: existing.summary.venueId,
        venueName: existing.summary.venueName,
        eventName: existing.summary.eventName,
        renterName: existing.summary.renterName,
        organisationName: existing.summary.organisationName,
        startsAtUtc: newStartsAtUtc,
        endsAtUtc: newEndsAtUtc,
        attendees: existing.summary.attendees,
        totalPayablePaise: newTotalPaise,
        status: existing.summary.status,
        needsPrincipal: existing.summary.needsPrincipal,
        escalationReason: existing.summary.escalationReason,
        createdAtUtc: existing.summary.createdAtUtc,
        venueThumbUrl: existing.summary.venueThumbUrl,
      ),
      purpose: existing.purpose,
      quote: PriceQuoteDto(
        lines: existing.quote.lines,
        taxableSubtotalPaise: existing.quote.taxableSubtotalPaise,
        gstPaise: existing.quote.gstPaise,
        depositPaise: existing.quote.depositPaise,
        totalPayablePaise: newTotalPaise,
        taxSummaryNote: existing.quote.taxSummaryNote,
      ),
      checks: existing.checks,
      events: [
        ...existing.events,
        BookingEventDto(
          id: '${existing.summary.id}-ev-resch-${now.millisecondsSinceEpoch}',
          type: BookingEventType.rescheduled,
          title: 'Slot rescheduled',
          note: 'Updated to ${formatDateTimeRangeIst(newStartsAtUtc, newEndsAtUtc)}',
          occurredAtUtc: now,
        ),
      ],
      conditionsText: existing.conditionsText,
      rejectionReason: existing.rejectionReason,
      qrPayload: existing.qrPayload,
      paymentDeadlineUtc: existing.paymentDeadlineUtc,
    );
    cacheDetail(updated);
  }

  void recordReview(String bookingId, int rating, String comment) {
    final next = Map<String, CachedBookingReview>.from(state.reviewsByBookingId);
    next[bookingId] = CachedBookingReview(
      rating: rating,
      comment: comment,
      submittedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    state = state.copyWith(reviewsByBookingId: next);
    final prefs = _tryPrefs();
    if (prefs != null) {
      unawaited(
        prefs.setString(
          cachedReviewsStorageKeyForUser(_currentUserId),
          jsonEncode(next.map((k, v) => MapEntry(k, v.toJson()))),
        ),
      );
    }
  }

  BookingDetailDto? resolveDetail(BookingDetailDto? serverDetail, String id) {
    final cached = state.cachedById[id];
    if (serverDetail == null) return cached;
    if (cached == null) return serverDetail;
    // Prefer local confirmed/rescheduled override if it advanced further in FakeApi session
    if (cached.summary.status == BookingStatus.confirmed &&
        serverDetail.summary.status == BookingStatus.paymentPending) {
      return cached;
    }
    if (cached.summary.status == BookingStatus.confirmed &&
        serverDetail.summary.status == BookingStatus.approved) {
      return cached;
    }
    if (cached.events.length > serverDetail.events.length) {
      return cached;
    }
    return serverDetail;
  }

  BookingSummaryDto resolveSummary(BookingSummaryDto serverSummary) {
    final cached = state.cachedById[serverSummary.id];
    if (cached == null) return serverSummary;
    if (cached.summary.status == BookingStatus.confirmed &&
        (serverSummary.status == BookingStatus.paymentPending ||
            serverSummary.status == BookingStatus.approved)) {
      return cached.summary;
    }
    if (cached.events.length > 1 &&
        cached.summary.startsAtUtc != serverSummary.startsAtUtc) {
      return cached.summary;
    }
    return serverSummary;
  }

  void _persistBookings(Map<String, BookingDetailDto> map) {
    final prefs = _tryPrefs();
    if (prefs == null) return;
    unawaited(
      prefs.setString(
        cachedBookingsStorageKeyForUser(_currentUserId),
        jsonEncode(map.map((k, v) => MapEntry(k, _encodeDetail(v)))),
      ),
    );
  }

  Map<String, dynamic> _encodeDetail(BookingDetailDto d) => {
        'summary': {
          'id': d.summary.id,
          'reference_code': d.summary.referenceCode,
          'venue_id': d.summary.venueId,
          'venue_name': d.summary.venueName,
          'event_name': d.summary.eventName,
          'renter_name': d.summary.renterName,
          'organisation_name': d.summary.organisationName,
          'starts_at_utc': d.summary.startsAtUtc.toIso8601String(),
          'ends_at_utc': d.summary.endsAtUtc.toIso8601String(),
          'attendees': d.summary.attendees,
          'total_payable_paise': d.summary.totalPayablePaise,
          'status': d.summary.status.wireValue,
          'needs_principal': d.summary.needsPrincipal,
          'escalation_reason': d.summary.escalationReason,
          'created_at_utc': d.summary.createdAtUtc.toIso8601String(),
          'venue_thumb_url': d.summary.venueThumbUrl,
        },
        'purpose': d.purpose,
        'quote': {
          'lines': [
            for (final l in d.quote.lines)
              {
                'key': l.key,
                'label': l.label,
                'amount_paise': l.amountPaise,
                'subtitle': l.subtitle,
              },
          ],
          'taxable_subtotal_paise': d.quote.taxableSubtotalPaise,
          'gst_paise': d.quote.gstPaise,
          'deposit_paise': d.quote.depositPaise,
          'total_payable_paise': d.quote.totalPayablePaise,
          'tax_summary_note': d.quote.taxSummaryNote,
        },
        'conditions_text': d.conditionsText,
        'rejection_reason': d.rejectionReason,
        'qr_payload': d.qrPayload,
        'payment_deadline_utc': d.paymentDeadlineUtc?.toIso8601String(),
        'events': [
          for (final ev in d.events)
            {
              'id': ev.id,
              'type': ev.type.wireValue,
              'title': ev.title,
              'occurred_at_utc': ev.occurredAtUtc.toIso8601String(),
              'actor_name': ev.actorName,
              'note': ev.note,
            },
        ],
      };

  BookingDetailDto? _decodeDetail(Map<String, dynamic> json) {
    try {
      final s = json['summary'] as Map<String, dynamic>;
      final q = json['quote'] as Map<String, dynamic>;
      final rawLines = (q['lines'] as List?) ?? const [];
      final rawEvents = (json['events'] as List?) ?? const [];
      return BookingDetailDto(
        summary: BookingSummaryDto(
          id: (s['id'] ?? '').toString(),
          referenceCode: (s['reference_code'] ?? '').toString(),
          venueId: (s['venue_id'] ?? '').toString(),
          venueName: (s['venue_name'] ?? '').toString(),
          eventName: (s['event_name'] ?? '').toString(),
          renterName: (s['renter_name'] ?? '').toString(),
          organisationName: (s['organisation_name'] ?? '').toString(),
          startsAtUtc: DateTime.parse(s['starts_at_utc'] as String),
          endsAtUtc: DateTime.parse(s['ends_at_utc'] as String),
          attendees: (s['attendees'] as num).toInt(),
          totalPayablePaise: (s['total_payable_paise'] as num).toInt(),
          status: BookingStatus.fromWire(s['status'] as String),
          needsPrincipal: (s['needs_principal'] as bool?) ?? false,
          escalationReason: s['escalation_reason'] as String?,
          createdAtUtc: DateTime.parse(s['created_at_utc'] as String),
          venueThumbUrl: s['venue_thumb_url'] as String?,
        ),
        purpose: (json['purpose'] as String?) ?? '',
        quote: PriceQuoteDto(
          lines: [
            for (final item in rawLines.whereType<Map<dynamic, dynamic>>())
              PriceQuoteLineDto(
                key: (item['key'] ?? '').toString(),
                label: (item['label'] ?? '').toString(),
                amountPaise: (item['amount_paise'] as num).toInt(),
                subtitle: item['subtitle'] as String?,
              ),
          ],
          taxableSubtotalPaise:
              (q['taxable_subtotal_paise'] as num).toInt(),
          gstPaise: (q['gst_paise'] as num).toInt(),
          depositPaise: (q['deposit_paise'] as num).toInt(),
          totalPayablePaise: (q['total_payable_paise'] as num).toInt(),
          taxSummaryNote: (q['tax_summary_note'] as String?) ?? '',
        ),
        checks: const [],
        events: [
          for (final item in rawEvents.whereType<Map<dynamic, dynamic>>())
            BookingEventDto(
              id: (item['id'] ?? '').toString(),
              type: BookingEventType.fromWire(
                (item['type'] as String?) ?? 'created',
              ),
              title: (item['title'] as String?) ?? '',
              occurredAtUtc: DateTime.parse(item['occurred_at_utc'] as String),
              actorName: item['actor_name'] as String?,
              note: item['note'] as String?,
            ),
        ],
        conditionsText: json['conditions_text'] as String?,
        rejectionReason: json['rejection_reason'] as String?,
        qrPayload: json['qr_payload'] as String?,
        paymentDeadlineUtc: json['payment_deadline_utc'] == null
            ? null
            : DateTime.tryParse(json['payment_deadline_utc'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}
