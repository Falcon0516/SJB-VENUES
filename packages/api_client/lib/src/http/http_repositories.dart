import 'package:api_client/src/http/http_common.dart';
import 'package:api_client/src/models/models.dart';
import 'package:api_client/src/repositories/repositories.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';

class HttpSettingsRepository implements SettingsRepository {
  HttpSettingsRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<PublicSettingsDto, AppFailure>> getPublicSettings() =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/settings/public'),
        );
        return mapPublicSettings(asJsonMap(res.data));
      });
}

class HttpVenuesRepository implements VenuesRepository {
  HttpVenuesRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<CursorPage<VenueSummaryDto>, AppFailure>> listVenues({
    String? query,
    String? category,
    int? minCapacity,
    DateTime? date,
    bool instantOnly = false,
  }) =>
      guardHttpCall(() async {
        final params = <String, dynamic>{};
        if (query != null && query.trim().isNotEmpty) {
          params['q'] = query.trim();
        }
        if (category != null &&
            category.trim().isNotEmpty &&
            category.trim().toLowerCase() != 'all') {
          params['category'] = category.trim();
        }
        if (minCapacity != null) {
          params['capacity'] = minCapacity;
        }
        if (date != null) {
          final ist = toIstWallClock(date);
          final y = ist.year.toString().padLeft(4, '0');
          final m = ist.month.toString().padLeft(2, '0');
          final d = ist.day.toString().padLeft(2, '0');
          params['date'] = '$y-$m-$d';
        }
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/venues'),
          queryParameters: params,
        );
        final data = asJsonMap(res.data);
        var items = asJsonMapList(data['items']).map(mapVenueSummary).toList();
        if (instantOnly) {
          items = items
              .where((v) => v.bookingMode == BookingMode.instant)
              .toList();
        }
        return CursorPage(
          items: items,
          nextCursor: data['next_cursor'] as String?,
          totalCount: (data['total_count'] as num?)?.toInt() ?? items.length,
        );
      });

  @override
  Future<Result<VenueDetailDto, AppFailure>> getVenueBySlug(String slug) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/venues/${Uri.encodeComponent(slug)}'),
        );
        return mapVenueDetail(asJsonMap(res.data));
      });
}

class HttpAvailabilityRepository implements AvailabilityRepository {
  HttpAvailabilityRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<List<DayAvailabilityDto>, AppFailure>> getAvailability({
    required String venueId,
    required DateTime fromUtc,
    required DateTime toUtc,
  }) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(
            _dio,
            '/venues/${Uri.encodeComponent(venueId)}/availability',
          ),
          queryParameters: {
            'from': fromUtc.toUtc().toIso8601String(),
            'to': toUtc.toUtc().toIso8601String(),
            'granularity': 'hour',
          },
        );
        final data = asJsonMap(res.data);
        return asJsonMapList(data['days']).map(mapDayAvailability).toList();
      });
}

class HttpPricingRepository implements PricingRepository {
  HttpPricingRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<PriceQuoteDto, AppFailure>> quote(
    PriceQuoteRequestDto request,
  ) =>
      guardHttpCall(() async {
        final addons = request.addonQuantities.entries
            .where((e) => e.value > 0)
            .map((e) => {'addon_id': e.key, 'qty': e.value})
            .toList(growable: false);
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/pricing/quote'),
          data: {
            'venue_id': request.venueId,
            'renter_category': request.renterCategory.wireValue,
            'starts_at': request.startsAtUtc.toUtc().toIso8601String(),
            'ends_at': request.endsAtUtc.toUtc().toIso8601String(),
            'addons': addons,
            'include_deposit': true,
          },
        );
        return mapPriceQuote(asJsonMap(res.data));
      });
}

class HttpBookingsRepository implements BookingsRepository {
  HttpBookingsRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<CursorPage<BookingSummaryDto>, AppFailure>> listMyBookings({
    BookingStatus? status,
  }) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/bookings'),
          queryParameters: {
            if (status != null) 'status': status.wireValue,
          },
        );
        final data = asJsonMap(res.data);
        final items = asJsonMapList(data['items'])
            .map(mapBookingSummary)
            .toList();
        return CursorPage(
          items: items,
          nextCursor: data['next_cursor'] as String?,
          totalCount: (data['total_count'] as num?)?.toInt() ?? items.length,
        );
      });

  @override
  Future<Result<BookingDetailDto, AppFailure>> getBookingDetail(String id) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/bookings/${Uri.encodeComponent(id)}'),
        );
        return mapBookingDetail(asJsonMap(res.data));
      });

  @override
  Future<Result<BookingDetailDto, AppFailure>> createBooking({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String eventName,
    required int attendees,
    required String purpose,
    required Map<String, int> addonQuantities,
    required String idempotencyKey,
  }) =>
      guardHttpCall(() async {
        final addons = addonQuantities.entries
            .where((e) => e.value > 0)
            .map((e) => {'addon_id': e.key, 'qty': e.value})
            .toList(growable: false);
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/bookings'),
          data: {
            'venue_id': venueId,
            'starts_at': startsAtUtc.toUtc().toIso8601String(),
            'ends_at': endsAtUtc.toUtc().toIso8601String(),
            'attendees': attendees,
            'event_details': {
              'title': eventName,
              'purpose': purpose,
            },
            'addons': addons,
            'save_as_draft': false,
          },
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return mapBookingDetail(asJsonMap(res.data));
      });

  @override
  Future<Result<CancelEstimateDto, AppFailure>> estimateCancellation(
    String id,
  ) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(
            _dio,
            '/bookings/${Uri.encodeComponent(id)}/cancel-preview',
          ),
        );
        final data = asJsonMap(res.data);
        final percent = (data['refund_percent'] as num?)?.toInt() ?? 0;
        final feeRefundPaise = (data['fee_refund_paise'] as num?)?.toInt() ?? 0;
        final depositRefundPaise =
            (data['deposit_refund_paise'] as num?)?.toInt() ?? 0;
        final hours = (data['hours_before_start'] as num?)?.round() ?? 0;
        final totalRefund = (data['total_refund_paise'] as num?)?.toInt() ??
            (feeRefundPaise + depositRefundPaise);
        final explanation = (data['explanation'] as String?) ??
            'Cancelled $hours hours before start: $percent% rental refund '
                '(${formatInrFromPaise(feeRefundPaise)}) plus '
                '${formatInrFromPaise(depositRefundPaise)} security deposit '
                '(${formatInrFromPaise(totalRefund)} total).';

        return CancelEstimateDto(
          refundPercent: percent,
          refundAmountPaise: feeRefundPaise,
          depositRefundPaise: depositRefundPaise,
          explanation: explanation,
        );
      });

  @override
  Future<Result<BookingDetailDto, AppFailure>> cancelBooking({
    required String id,
    required String reason,
  }) =>
      guardHttpCall(() async {
        final encodedId = Uri.encodeComponent(id);
        await _dio.post<dynamic>(
          resolveV1Path(_dio, '/bookings/$encodedId/cancel'),
          data: {'reason': reason},
        );
        final updated = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/bookings/$encodedId'),
        );
        return mapBookingDetail(asJsonMap(updated.data));
      });
}

class HttpCustomiserRepository implements CustomiserRepository {
  HttpCustomiserRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<Map<String, dynamic>, AppFailure>> parseDescription(
    String description,
  ) =>
      guardHttpCall(() async {
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/customiser/parse'),
          data: {'text': description, 'mode': 'describe'},
        );
        return asJsonMap(res.data);
      });

  @override
  Future<Result<List<CustomiserRecommendationDto>, AppFailure>> recommend(
    Map<String, dynamic> answers,
  ) =>
      guardHttpCall(() async {
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/customiser/recommend'),
          data: {
            'answers': answers,
            'mode': 'guided',
            'include_alternatives': true,
          },
        );
        final data = asJsonMap(res.data);
        return asJsonMapList(data['results'])
            .map(mapCustomiserRecommendation)
            .toList();
      });
}

class HttpFormsRepository implements FormsRepository {
  HttpFormsRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<FormDefinitionDto, AppFailure>> getPublishedForm(
    FormKey key,
  ) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/forms/${key.wireValue}'),
        );
        return mapFormDefinition(key, asJsonMap(res.data));
      });
}

class HttpStaffRepository implements StaffRepository {
  HttpStaffRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<StaffDashboardDto, AppFailure>> getDashboard() =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/staff/dashboard'),
        );
        return mapStaffDashboard(asJsonMap(res.data));
      });

  @override
  Future<Result<CursorPage<BookingSummaryDto>, AppFailure>> listStaffQueue({
    BookingStatus? status,
    bool? needsPrincipal,
  }) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/staff/bookings'),
          queryParameters: {
            if (status != null) 'status': status.wireValue,
            if (needsPrincipal != null) 'needs_principal': needsPrincipal,
          },
        );
        final data = asJsonMap(res.data);
        final items = asJsonMapList(data['items'])
            .map(mapBookingSummary)
            .toList();
        return CursorPage(
          items: items,
          nextCursor: data['next_cursor'] as String?,
          totalCount: (data['total_count'] as num?)?.toInt() ?? items.length,
        );
      });

  @override
  Future<Result<BookingDetailDto, AppFailure>> decideBooking({
    required String bookingId,
    required ApprovalDecision decision,
    String? note,
    String? conditions,
    String? reason,
  }) =>
      guardHttpCall(() async {
        final encodedId = Uri.encodeComponent(bookingId);
        final currentRes = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/staff/bookings/$encodedId'),
        );
        final version = (asJsonMap(currentRes.data)['version'] as num?)?.toInt() ?? 1;

        final parsedConditions = (conditions ?? '')
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);

        await _dio.post<dynamic>(
          resolveV1Path(_dio, '/staff/bookings/$encodedId/decision'),
          data: {
            'action': decision.wireValue,
            'expected_version': version,
            if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            if (parsedConditions.isNotEmpty) 'conditions': parsedConditions,
          },
        );

        final updatedRes = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/staff/bookings/$encodedId'),
        );
        return mapBookingDetail(asJsonMap(updatedRes.data));
      });
}

class HttpMediaRepository implements MediaRepository {
  HttpMediaRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<MediaUploadTicketDto, AppFailure>> createUploadTicket({
    required String fileName,
    required String contentType,
    required int byteSize,
    required bool isPrivateDocument,
  }) =>
      guardHttpCall(() async {
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/admin/media/presign'),
          data: {
            'filename': fileName,
            'mime': contentType,
            'size_bytes': byteSize,
            'purpose': isPrivateDocument ? 'document' : 'venue',
          },
        );
        return mapMediaUploadTicket(
          asJsonMap(res.data),
          defaultContentType: contentType,
        );
      });
}
