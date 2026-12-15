import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/src/config/api_config.dart';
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
        return mapPublicSettings(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
        params['limit'] = 100;
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/venues'),
          queryParameters: params,
        );
        final origin = originBaseUrlFromDio(_dio);
        final data = asJsonMap(res.data);
        var items = asJsonMapList(data['items'])
            .map((v) => mapVenueSummary(v, originBaseUrl: origin))
            .toList();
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
        return mapVenueDetail(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
        final origin = originBaseUrlFromDio(_dio);
        final data = asJsonMap(res.data);
        final items = asJsonMapList(data['items'])
            .map((b) => mapBookingSummary(b, originBaseUrl: origin))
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
        return mapBookingDetail(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
    List<String>? documentIds,
    String? layout,
    String? eventType,
    String? billingName,
    String? billingGstin,
    String? billingStateCode,
    String? organiserNotes,
  }) =>
      guardHttpCall(() async {
        final addons = addonQuantities.entries
            .where((e) => e.value > 0)
            .map((e) => {'addon_id': e.key, 'qty': e.value})
            .toList(growable: false);
        final eventDetails = <String, dynamic>{
          'title': eventName,
          'purpose': purpose,
          if (layout != null && layout.trim().isNotEmpty) 'layout': layout.trim(),
          if (eventType != null && eventType.trim().isNotEmpty)
            'event_type': eventType.trim(),
          if (billingName != null && billingName.trim().isNotEmpty)
            'billing_name': billingName.trim(),
          if (billingGstin != null && billingGstin.trim().isNotEmpty)
            'billing_gstin': billingGstin.trim(),
          if (billingStateCode != null && billingStateCode.trim().isNotEmpty)
            'billing_state_code': billingStateCode.trim(),
          if (organiserNotes != null && organiserNotes.trim().isNotEmpty)
            'organiser_notes': organiserNotes.trim(),
        };
        final cleanedDocIds = documentIds
            ?.map((id) => id.trim())
            .where((id) => id.isNotEmpty)
            .toList(growable: false);

        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/bookings'),
          data: {
            'venue_id': venueId,
            'starts_at': startsAtUtc.toUtc().toIso8601String(),
            'ends_at': endsAtUtc.toUtc().toIso8601String(),
            'attendees': attendees,
            'event_details': eventDetails,
            'addons': addons,
            if (cleanedDocIds != null && cleanedDocIds.isNotEmpty)
              'document_ids': cleanedDocIds,
            'save_as_draft': false,
          },
          options: Options(headers: {'Idempotency-Key': idempotencyKey}),
        );
        return mapBookingDetail(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
        return mapBookingDetail(
          asJsonMap(updated.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
        final origin = originBaseUrlFromDio(_dio);
        final data = asJsonMap(res.data);
        return asJsonMapList(data['results'])
            .map((r) => mapCustomiserRecommendation(r, originBaseUrl: origin))
            .toList();
      });

  @override
  Future<Result<CustomiserAskResponseDto, AppFailure>> askConcierge(
    String query, {
    List<Map<String, String>> history = const [],
    String? confirmedIntent,
  }) =>
      guardHttpCall(() async {
        final trimmedIntent = confirmedIntent?.trim();
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/customiser/ask'),
          data: <String, dynamic>{
            'query': query,
            if (history.isNotEmpty) 'history': history,
            if (trimmedIntent != null && trimmedIntent.isNotEmpty)
              'confirmed_intent': trimmedIntent,
          },
        );
        return mapCustomiserAskResponse(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
        return mapStaffDashboard(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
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
        final origin = originBaseUrlFromDio(_dio);
        final data = asJsonMap(res.data);
        final items = asJsonMapList(data['items'])
            .map((b) => mapBookingSummary(b, originBaseUrl: origin))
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
        return mapBookingDetail(
          asJsonMap(updatedRes.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });
}

class HttpStaffAiRepository implements StaffAiRepository {
  HttpStaffAiRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<StaffAiAskResponseDto, AppFailure>> ask({
    required String query,
    DateTime? date,
    String? month,
    String? venueId,
    String? bookingId,
    String? userId,
    List<Map<String, String>> history = const [],
  }) =>
      guardHttpCall(() async {
        final trimmedMonth = month?.trim();
        final trimmedVenue = venueId?.trim();
        final trimmedBooking = bookingId?.trim();
        final trimmedUser = userId?.trim();
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/staff/ai/ask'),
          data: <String, dynamic>{
            'query': query,
            if (date != null) 'date': formatIstDateParam(date),
            if (trimmedMonth != null && trimmedMonth.isNotEmpty)
              'month': trimmedMonth,
            if (trimmedVenue != null && trimmedVenue.isNotEmpty)
              'venue_id': trimmedVenue,
            if (trimmedBooking != null && trimmedBooking.isNotEmpty)
              'booking_id': trimmedBooking,
            if (trimmedUser != null && trimmedUser.isNotEmpty)
              'user_id': trimmedUser,
            if (history.isNotEmpty) 'history': history,
          },
        );
        return mapStaffAiAskResponse(asJsonMap(res.data));
      });

  @override
  Future<Result<StaffAiSummarizeResponseDto, AppFailure>> summarize({
    required String scope,
    DateTime? date,
    String? month,
    String? venueId,
  }) =>
      guardHttpCall(() async {
        final trimmedMonth = month?.trim();
        final trimmedVenue = venueId?.trim();
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/staff/ai/summarize'),
          data: <String, dynamic>{
            'scope': scope,
            if (date != null) 'date': formatIstDateParam(date),
            if (trimmedMonth != null && trimmedMonth.isNotEmpty)
              'month': trimmedMonth,
            if (trimmedVenue != null && trimmedVenue.isNotEmpty)
              'venue_id': trimmedVenue,
          },
        );
        return mapStaffAiSummarizeResponse(asJsonMap(res.data));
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
    String? purpose,
  }) =>
      guardHttpCall(() async {
        final resolvedPurpose =
            (purpose != null && purpose.trim().isNotEmpty)
                ? purpose.trim()
                : (isPrivateDocument ? 'profile_photo' : 'venue_photo');
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/admin/media/presign'),
          data: {
            'filename': fileName,
            'mime': contentType,
            'size_bytes': byteSize,
            'purpose': resolvedPurpose,
          },
        );
        return mapMediaUploadTicket(
          asJsonMap(res.data),
          defaultContentType: contentType,
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });

  @override
  Future<Result<UploadedUserMediaDto, AppFailure>> uploadAdminMediaMultipart({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'venue_photo',
    void Function(double progress)? onProgress,
  }) =>
      guardHttpCall(() async {
        final form = FormData.fromMap({
          'purpose': purpose,
          'file': MultipartFile.fromBytes(
            bytes,
            filename: fileName,
            contentType: _safeMediaType(contentType),
          ),
        });
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/admin/media/upload'),
          data: form,
          options: Options(contentType: Headers.multipartFormDataContentType),
          onSendProgress: (sent, total) {
            if (total > 0) {
              onProgress?.call((sent / total).clamp(0.0, 1.0));
            }
          },
        );
        return mapUploadedUserMedia(
          asJsonMap(res.data),
          fallbackPurpose: purpose,
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });
}

DioMediaType _safeMediaType(String contentType) {
  try {
    return DioMediaType.parse(contentType);
  } on FormatException {
    return DioMediaType('application', 'octet-stream');
  }
}

class HttpProfileRepository implements ProfileRepository {
  HttpProfileRepository(this._dio);

  final Dio _dio;

  @override
  Future<Result<UserProfileDto, AppFailure>> getProfile() =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(resolveV1Path(_dio, '/me/profile'));
        return mapUserProfile(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });

  @override
  Future<Result<UserProfileDto, AppFailure>> updateProfile({
    String? name,
    String? email,
    String? phone,
    RenterType? renterType,
    String? organisationName,
    String? profession,
    String? organisationDescription,
    String? gstin,
    String? billingStateCode,
    String? billingStateName,
    String? billingAddress,
    String? photoUrl,
    String? bannerUrl,
    String? locale,
    Map<String, dynamic>? extra,
  }) =>
      guardHttpCall(() async {
        final payload = <String, dynamic>{
          if (name != null && name.trim().isNotEmpty) 'full_name': name.trim(),
          if (email != null) 'email': email,
          if (phone != null) 'phone': phone,
          if (renterType != null) 'renter_type': renterType.wireValue,
          if (organisationName != null) 'organisation': organisationName,
          if (profession != null) 'profession': profession,
          if (organisationDescription != null)
            'org_description': organisationDescription,
          if (gstin != null) 'gstin': gstin,
          if (billingStateCode != null) 'billing_state_code': billingStateCode,
          if (billingStateName != null) 'billing_state_name': billingStateName,
          if (billingAddress != null) 'billing_address': billingAddress,
          if (photoUrl != null) 'photo_url': photoUrl,
          if (bannerUrl != null) 'banner_url': bannerUrl,
          if (locale != null) 'locale': locale,
          if (extra != null) 'extra': extra,
        };
        final res = await _dio.patch<dynamic>(
          resolveV1Path(_dio, '/me/profile'),
          data: payload,
        );
        return mapUserProfile(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });

  @override
  Future<Result<UploadedUserMediaDto, AppFailure>> uploadProfileMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'profile_photo',
    void Function(double progress)? onProgress,
  }) =>
      guardHttpCall(() async {
        final form = FormData.fromMap({
          'purpose': purpose,
          'file': MultipartFile.fromBytes(
            bytes,
            filename: fileName,
            contentType: _safeMediaType(contentType),
          ),
        });
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/me/media/upload'),
          data: form,
          options: Options(contentType: Headers.multipartFormDataContentType),
          onSendProgress: (sent, total) {
            if (total > 0) {
              onProgress?.call((sent / total).clamp(0.0, 1.0));
            }
          },
        );
        return mapUploadedUserMedia(
          asJsonMap(res.data),
          fallbackPurpose: purpose,
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });

  @override
  Future<Result<DocumentRecordDto, AppFailure>> uploadDocument({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    DocumentKind kind = DocumentKind.other,
    String? bookingId,
    void Function(double progress)? onProgress,
  }) =>
      guardHttpCall(() async {
        final form = FormData.fromMap({
          'kind': kind.wireValue,
          if (bookingId != null && bookingId.trim().isNotEmpty)
            'booking_id': bookingId.trim(),
          'file': MultipartFile.fromBytes(
            bytes,
            filename: fileName,
            contentType: _safeMediaType(contentType),
          ),
        });
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/me/documents/upload'),
          data: form,
          options: Options(contentType: Headers.multipartFormDataContentType),
          onSendProgress: (sent, total) {
            if (total > 0) {
              onProgress?.call((sent / total).clamp(0.0, 1.0));
            }
          },
        );
        return mapDocumentRecord(
          asJsonMap(res.data),
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
      });

  @override
  Future<Result<List<DocumentRecordDto>, AppFailure>> listDocuments() =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, '/me/documents'),
        );
        final origin = originBaseUrlFromDio(_dio);
        final raw = res.data;
        final items = raw is List
            ? asJsonMapList(raw)
            : asJsonMapList(asJsonMap(raw)['items']);
        return items
            .map((d) => mapDocumentRecord(d, originBaseUrl: origin))
            .toList(growable: false);
      });

  @override
  Future<Result<void, AppFailure>> deleteDocument(String documentId) =>
      guardHttpCall(() async {
        await _dio.delete<dynamic>(
          resolveV1Path(_dio, '/me/documents/${Uri.encodeComponent(documentId)}'),
        );
      });

  @override
  String documentDownloadUrl(String documentId) => resolveV1AbsoluteUrl(
        _dio,
        '/me/documents/${Uri.encodeComponent(documentId)}/download',
      );

  @override
  String bookingInvoicePdfUrl(String bookingId, {String? kind}) {
    final base = resolveV1AbsoluteUrl(
      _dio,
      '/bookings/${Uri.encodeComponent(bookingId)}/invoice/pdf',
    );
    if (kind != null && kind.trim().isNotEmpty) {
      return '$base?kind=${Uri.encodeQueryComponent(kind.trim())}';
    }
    return base;
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes(
    String documentId,
  ) =>
      _downloadBytes(
        '/me/documents/${Uri.encodeComponent(documentId)}/download',
      );

  @override
  Future<Result<Uint8List, AppFailure>> downloadBookingInvoicePdf(
    String bookingId, {
    String? kind,
  }) =>
      _downloadBytes(
        '/bookings/${Uri.encodeComponent(bookingId)}/invoice/pdf',
        queryParameters: (kind != null && kind.trim().isNotEmpty)
            ? {'kind': kind.trim()}
            : null,
      );

  Future<Result<Uint8List, AppFailure>> _downloadBytes(
    String v1Path, {
    Map<String, dynamic>? queryParameters,
  }) =>
      guardHttpCall(() async {
        final res = await _dio.get<dynamic>(
          resolveV1Path(_dio, v1Path),
          queryParameters: queryParameters,
          options: Options(
            responseType: ResponseType.bytes,
            headers: const {'Accept': '*/*'},
          ),
        );
        final data = res.data;
        if (data is Uint8List) return data;
        if (data is List<int>) return Uint8List.fromList(data);
        if (data is Iterable) {
          return Uint8List.fromList(data.whereType<num>().map((e) => e.toInt()).toList());
        }
        throw const FormatException('Expected binary response.');
      });
}

class HttpAdminApi implements AdminApi {
  HttpAdminApi(this._dio);

  final Dio _dio;

  @override
  Future<Result<AdminVenueRecordDto, AppFailure>> createVenue(
    AdminVenueCreateDto request,
  ) =>
      guardHttpCall(() async {
        final res = await _dio.post<dynamic>(
          resolveV1Path(_dio, '/admin/venues'),
          data: request.toJson(),
        );
        final rawJson = asJsonMap(res.data);
        final detail = mapVenueDetail(
          rawJson,
          originBaseUrl: originBaseUrlFromDio(_dio),
        );
        return AdminVenueRecordDto(detail: detail, rawJson: rawJson);
      });
}

/// Lightweight cancellation token for SSE subscriptions consumed outside `api_client`.
class SseStreamCancelToken {
  final CancelToken _inner = CancelToken();

  bool get isCancelled => _inner.isCancelled;

  void cancel([Object? reason]) {
    if (!_inner.isCancelled) {
      _inner.cancel(reason);
    }
  }
}

/// Parsed Server-Sent Event frame emitted by [consumeRenterMeSseStream].
class SseStreamFrame {
  const SseStreamFrame({
    required this.rawData,
    this.id,
    this.event,
    this.payload,
  });

  final String? id;
  final String? event;
  final String rawData;
  final Map<String, dynamic>? payload;
}

/// Maps any [DioException], [AppFailure], or generic exception into an [AppFailure].
AppFailure mapHttpExceptionToFailure(Object err) {
  if (err is AppFailure) return err;
  if (err is DioException) return DioFactory.mapDioError(err);
  return UnexpectedFailure(message: err.toString());
}

/// Connects to `GET /api/v1/me/stream` using [dio] and dispatches parsed SSE frames.
/// Returns the HTTP status code on error (if available), or `null` when closed cleanly.
Future<int?> consumeRenterMeSseStream(
  Dio dio, {
  required SseStreamCancelToken cancelToken,
  required void Function(SseStreamFrame frame) onFrame,
  String? lastEventId,
}) async {
  try {
    String? streamToken;
    try {
      final tokenRes = await dio.post<dynamic>(
        resolveV1Path(dio, '/me/stream/token'),
        cancelToken: cancelToken._inner,
      );
      if (tokenRes.data is Map) {
        streamToken = (tokenRes.data as Map)['token']?.toString();
      }
    } on DioException catch (err) {
      if (err.type == DioExceptionType.cancel) return null;
      // Fall back to direct Authorization-authenticated stream if /token is unavailable.
    } catch (_) {}

    final streamRes = await dio.get<ResponseBody>(
      resolveV1Path(dio, '/me/stream'),
      queryParameters: <String, dynamic>{
        if (streamToken != null && streamToken.isNotEmpty) 'token': streamToken,
        if (lastEventId != null && lastEventId.isNotEmpty)
          'last_event_id': lastEventId,
      },
      options: Options(
        responseType: ResponseType.stream,
        headers: const <String, String>{
          'Accept': 'text/event-stream',
          'Cache-Control': 'no-cache',
        },
        receiveTimeout: const Duration(minutes: 5),
      ),
      cancelToken: cancelToken._inner,
    );

    final body = streamRes.data;
    if (body == null) return null;

    String? frameId;
    String? frameEvent;
    final dataBuffer = StringBuffer();

    await for (final line in body.stream
        .map<List<int>>((chunk) => chunk)
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      if (cancelToken.isCancelled) break;

      if (line.isEmpty) {
        if (dataBuffer.isNotEmpty) {
          final raw = dataBuffer.toString().trim();
          Map<String, dynamic>? payload;
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map) {
              payload = decoded.map((k, v) => MapEntry(k.toString(), v));
            }
          } catch (_) {}
          onFrame(
            SseStreamFrame(
              id: frameId,
              event: frameEvent,
              rawData: raw,
              payload: payload,
            ),
          );
          frameId = null;
          frameEvent = null;
          dataBuffer.clear();
        }
        continue;
      }

      if (line.startsWith(':')) continue;
      if (line.startsWith('id:')) {
        frameId = line.substring(3).trim();
      } else if (line.startsWith('event:')) {
        frameEvent = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        if (dataBuffer.isNotEmpty) dataBuffer.write('\n');
        dataBuffer.write(line.substring(5).trim());
      }
    }
    return null;
  } on DioException catch (err) {
    if (err.type == DioExceptionType.cancel) return null;
    return err.response?.statusCode ?? 0;
  } catch (_) {
    return 0;
  }
}
