import 'package:api_client/src/config/api_config.dart';
import 'package:api_client/src/models/models.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';

/// Resolves a `/api/v1`-relative path against [dio]'s configured `baseUrl`,
/// avoiding duplicate `/api/v1/api/v1` prefixes when `baseUrl` already ends with `/api/v1`.
String resolveV1Path(Dio dio, String v1RelativePath) {
  final base = dio.options.baseUrl.replaceFirst(RegExp(r'/+$'), '');
  final clean = v1RelativePath.startsWith('/') ? v1RelativePath : '/$v1RelativePath';
  if (base.endsWith('/api/v1')) {
    return clean;
  }
  return '/api/v1$clean';
}

/// Executes a Dio call and translates network/HTTP errors into canonical [AppFailure] results.
Future<Result<T, AppFailure>> guardHttpCall<T>(
  Future<T> Function() action,
) async {
  try {
    return Result.ok(await action());
  } on AppFailure catch (failure) {
    return Result.err(failure);
  } on DioException catch (err) {
    return Result.err(DioFactory.mapDioError(err));
  } on FormatException catch (err) {
    return Result.err(UnexpectedFailure(message: err.message));
  } on Exception catch (err) {
    return Result.err(UnexpectedFailure(message: err.toString()));
  }
}

Map<String, dynamic> asJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((k, v) => MapEntry(k.toString(), v));
  }
  throw const FormatException('Expected JSON object response.');
}

List<Map<String, dynamic>> asJsonMapList(dynamic raw) {
  if (raw is! List) return const [];
  return raw.whereType<Map<dynamic, dynamic>>().map(asJsonMap).toList();
}

String? _firstNonEmpty(Iterable<Object?> values) {
  for (final item in values) {
    final s = item?.toString().trim();
    if (s != null && s.isNotEmpty) return s;
  }
  return null;
}

DateTime _parseUtcDate(Object? raw, {DateTime? fallback}) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.isNotEmpty) {
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed.toUtc();
  }
  return fallback ?? DateTime.now().toUtc();
}

PublicSettingsDto mapPublicSettings(Map<String, dynamic> json) {
  final contact = json['contact.admin'] is Map
      ? asJsonMap(json['contact.admin'])
      : const <String, dynamic>{};
  final branding = json['branding'] is Map
      ? asJsonMap(json['branding'])
      : const <String, dynamic>{};
  final phones = (contact['phones'] as List?) ?? const [];
  final firstPhone = phones.isNotEmpty
      ? phones.first.toString()
      : (contact['phone']?.toString() ?? '+91 80 2861 2445');

  return PublicSettingsDto(
    institutionName: (branding['institution_name'] as String?) ??
        'SJB Institute of Technology',
    advanceWindowDays: (json['booking.advance_window_days'] as num?)?.toInt() ?? 30,
    minLeadHours: (json['booking.min_lead_hours'] as num?)?.toInt() ?? 24,
    maxDurationHours: (json['booking.max_duration_hours'] as num?)?.toInt() ?? 72,
    holdMinutes: (json['booking.hold_minutes'] as num?)?.toInt() ?? 15,
    paymentDeadlineHours:
        (json['booking.payment_deadline_hours'] as num?)?.toInt() ?? 24,
    contactPhone: firstPhone,
    contactEmail: (contact['email'] as String?) ?? 'venues@sjbit.edu.in',
    aiCustomiserEnabled: (json['flags.ai_customiser_enabled'] as bool?) ??
        (json['ai.enabled'] as bool?) ??
        true,
    instantBookingEnabled:
        (json['flags.instant_booking_enabled'] as bool?) ?? true,
    maintenanceMode: (json['flags.maintenance_mode'] as bool?) ?? false,
  );
}

const VenueMediaDto _fallbackCoverMedia = VenueMediaDto(
  id: 'media-default',
  kind: MediaKind.photo,
  thumbUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall@card.webp',
  cardUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall@card.webp',
  heroUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall.webp',
  fullUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall.webp',
  blurhash: r'L57$o^~q00IU-;x[?bs:00?bM{of',
  isCover: true,
);

VenueMediaDto mapVenueMedia(Map<String, dynamic> json) {
  final variantsRaw = json['url_variants'] ?? json['variants'];
  final variants =
      variantsRaw is Map ? asJsonMap(variantsRaw) : const <String, dynamic>{};
  final fallback = _firstNonEmpty([
        variants['card'],
        variants['thumb'],
        variants['hero'],
        variants['full'],
        json['url'],
      ]) ??
      _fallbackCoverMedia.cardUrl;

  return VenueMediaDto(
    id: (json['id'] ?? 'media').toString(),
    kind: MediaKind.fromWire((json['kind'] as String?) ?? 'photo'),
    thumbUrl: _firstNonEmpty([variants['thumb'], fallback]) ?? fallback,
    cardUrl: _firstNonEmpty([variants['card'], variants['thumb'], fallback]) ??
        fallback,
    heroUrl: _firstNonEmpty([variants['hero'], variants['full'], fallback]) ??
        fallback,
    fullUrl: _firstNonEmpty([variants['full'], variants['hero'], fallback]) ??
        fallback,
    blurhash: (json['blurhash'] as String?) ?? _fallbackCoverMedia.blurhash,
    caption: json['caption'] as String?,
    sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    isCover: (json['is_cover'] as bool?) ?? false,
  );
}

Map<String, dynamic>? _pickPrimaryRateCard(
  List<Map<String, dynamic>> rateCards,
) {
  for (final category in ['external_organisation', 'external_individual']) {
    for (final card in rateCards) {
      if ((card['renter_category'] as String?) == category &&
          card['is_active'] != false) {
        return card;
      }
    }
  }
  return rateCards.isNotEmpty ? rateCards.first : null;
}

VenueSummaryDto mapVenueSummary(
  Map<String, dynamic> json, {
  List<Map<String, dynamic>>? rateCards,
}) {
  final cards = rateCards ?? asJsonMapList(json['rate_cards']);
  final primaryCard = _pickPrimaryRateCard(cards);
  final startingPaise = (json['starting_price_paise'] as num?)?.toInt() ?? 0;
  final hourlyPaise =
      (primaryCard?['hourly_paise'] as num?)?.toInt() ?? startingPaise;
  final halfDayPaise = (primaryCard?['half_day_paise'] as num?)?.toInt() ??
      (hourlyPaise > 0 ? hourlyPaise * 4 : 0);
  final fullDayPaise = (primaryCard?['full_day_paise'] as num?)?.toInt() ??
      (halfDayPaise > 0 ? halfDayPaise * 2 : 0);

  final coverJson = json['cover_media'] ?? json['cover'];
  final coverMedia = coverJson is Map
      ? mapVenueMedia(asJsonMap(coverJson))
      : _fallbackCoverMedia;

  final hint = json['availability_hint'];
  final hintStatus = hint is Map ? hint['status']?.toString() : null;
  final available = hintStatus == null ||
      (hintStatus != 'booked' && hintStatus != 'closed');

  return VenueSummaryDto(
    id: json['id'].toString(),
    slug: (json['slug'] as String?) ?? json['id'].toString(),
    name: (json['name'] as String?) ?? 'Campus Venue',
    category: (json['category'] as String?) ?? 'venue',
    campusLocation: (json['location_text'] as String?) ?? '',
    capacity: (json['capacity'] as num?)?.toInt() ?? 0,
    hourlyRatePaise: hourlyPaise,
    halfDayRatePaise: halfDayPaise,
    fullDayRatePaise: fullDayPaise,
    bookingMode:
        BookingMode.fromWire((json['booking_mode'] as String?) ?? 'request'),
    status: VenueStatus.fromWire((json['status'] as String?) ?? 'active'),
    rating: (json['rating_avg'] as num?)?.toDouble() ?? 0.0,
    reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
    availableOnSelectedDate: available,
    coverMedia: coverMedia,
    tags: List<String>.from((json['tags'] as List?) ?? const []),
  );
}

VenueDetailDto mapVenueDetail(Map<String, dynamic> json) {
  final rateCards = asJsonMapList(json['rate_cards']);
  final summary = mapVenueSummary(json, rateCards: rateCards);
  final primaryCard = _pickPrimaryRateCard(rateCards);
  final weekendRule = primaryCard?['weekend_rule'];
  var weekendPercent = 0;
  if (weekendRule is Map) {
    weekendPercent = ((weekendRule['percent'] ??
                weekendRule['surcharge_percent'] ??
                0) as num)
            .toInt();
  }

  final rulesText = (json['rules_text'] as String?) ?? '';
  final rules = rulesText
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);

  final media = asJsonMapList(json['media']).map(mapVenueMedia).toList();
  final facilities = asJsonMapList(json['facilities'])
      .map(
        (f) => FacilityDto(
          id: f['id'].toString(),
          name: (f['name'] as String?) ?? '',
          iconKey: (f['icon'] as String?) ?? 'sparkles',
        ),
      )
      .toList();
  final addons = asJsonMapList(json['addons'])
      .map(
        (a) => AddonDto(
          id: a['id'].toString(),
          name: (a['name'] as String?) ?? '',
          description: (a['description'] as String?) ?? '',
          unit: AddonUnit.fromWire((a['unit'] as String?) ?? 'piece'),
          unitPricePaise: (a['price_paise'] as num?)?.toInt() ?? 0,
          maxQuantity: (a['max_qty'] as num?)?.toInt() ?? 100,
          iconKey: (a['icon'] as String?) ?? 'sparkles',
          imageUrl: a['photo_url'] as String?,
        ),
      )
      .toList();

  var hoursLabel = 'Mon–Sat · 08:00 am to 08:00 pm IST';
  final hours = json['hours'];
  if (hours is Map && hours['mon'] is Map) {
    final mon = asJsonMap(hours['mon']);
    final open = (mon['open'] as String?) ?? '08:00';
    final close = (mon['close'] as String?) ?? '20:00';
    hoursLabel = 'Mon–Sat · $open to $close IST';
  }

  final tags = List<String>.from((json['tags'] as List?) ?? const []);

  return VenueDetailDto(
    summary: summary,
    description: (json['description'] as String?) ?? '',
    rules: rules,
    operatingHoursLabel: hoursLabel,
    cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt() ?? 0,
    weekendSurchargePercent: weekendPercent,
    media: media.isNotEmpty ? media : [summary.coverMedia],
    facilities: facilities,
    addons: addons,
    needsPrincipalAlways: tags.contains('principal_always'),
  );
}

DayAvailabilityDto mapDayAvailability(Map<String, dynamic> json) {
  final dateStr = (json['date'] as String?) ?? '';
  final date =
      DateTime.tryParse('${dateStr}T00:00:00Z') ?? DateTime.now().toUtc();
  final status = (json['status'] as String?) ?? 'free';
  final booked = asJsonMapList(json['booked_ranges']).map((r) {
    final startIst = toIstWallClock(_parseUtcDate(r['starts_at']));
    final endIst = toIstWallClock(_parseUtcDate(r['ends_at']));
    final startHour = startIst.hour + startIst.minute / 60.0;
    final endHour = endIst.day != startIst.day
        ? 24.0
        : endIst.hour + endIst.minute / 60.0;
    return BookedWindowDto(
      startHour: startHour,
      endHour: endHour < startHour ? 24.0 : endHour,
      isPendingHold: (r['kind'] as String?) == 'hold',
      label: r['label'] as String?,
    );
  }).toList();

  return DayAvailabilityDto(
    date: date,
    isAvailable: status == 'free' || status == 'partial',
    isBlackout: status == 'blackout',
    bookedWindows: booked,
  );
}

PriceQuoteDto mapPriceQuote(Map<String, dynamic> json) {
  final lines = asJsonMapList(json['lines']).map((line) {
    final qty = line['quantity']?.toString();
    final unit = line['unit']?.toString();
    final subtitle = (qty != null && unit != null && qty != '1')
        ? '$qty $unit'
        : null;
    return PriceQuoteLineDto(
      key: (line['key'] as String?) ?? 'line',
      label: (line['label'] as String?) ?? '',
      amountPaise: (line['amount_paise'] as num?)?.toInt() ?? 0,
      subtitle: subtitle,
    );
  }).toList();

  final explanations = (json['explanations'] as List?)
          ?.map((e) => e.toString())
          .where((s) => s.isNotEmpty)
          .toList() ??
      const <String>[];

  final summaryNote = explanations.isNotEmpty
      ? explanations.join(' · ')
      : ((json['gst_enabled'] == false)
          ? 'GST exempt.'
          : 'Inclusive of applicable GST.');

  return PriceQuoteDto(
    lines: lines,
    taxableSubtotalPaise: (json['subtotal_paise'] as num?)?.toInt() ?? 0,
    gstPaise: (json['tax_paise'] as num?)?.toInt() ?? 0,
    depositPaise: (json['deposit_paise'] as num?)?.toInt() ?? 0,
    totalPayablePaise: (json['total_paise'] as num?)?.toInt() ?? 0,
    taxSummaryNote: summaryNote,
  );
}

BookingSummaryDto mapBookingSummary(Map<String, dynamic> json) {
  final eventDetails = json['event_details'] is Map
      ? asJsonMap(json['event_details'])
      : const <String, dynamic>{};
  final renter = json['renter'] is Map
      ? asJsonMap(json['renter'])
      : const <String, dynamic>{};
  final sla =
      json['sla'] is Map ? asJsonMap(json['sla']) : const <String, dynamic>{};
  final escReasons = (json['escalation_reasons'] as List?)
          ?.map((e) => e.toString())
          .toList() ??
      const <String>[];

  return BookingSummaryDto(
    id: (json['id'] ?? json['booking_id'] ?? '').toString(),
    referenceCode: (json['reference'] as String?) ?? '',
    venueId: (json['venue_id'] ?? '').toString(),
    venueName: (json['venue_name'] as String?) ?? 'Campus Venue',
    eventName: _firstNonEmpty([
          json['event_title'],
          json['title'],
          eventDetails['title'],
        ]) ??
        'Campus Event',
    renterName: _firstNonEmpty([
          json['renter_name'],
          renter['name'],
        ]) ??
        '',
    organisationName: _firstNonEmpty([
          json['organisation'],
          renter['organisation'],
        ]) ??
        '',
    startsAtUtc: _parseUtcDate(json['starts_at']),
    endsAtUtc: _parseUtcDate(json['ends_at']),
    attendees: (json['attendees'] as num?)?.toInt() ?? 1,
    totalPayablePaise: (json['total_paise'] as num?)?.toInt() ?? 0,
    status: BookingStatus.fromWire((json['status'] as String?) ?? 'requested'),
    needsPrincipal: (json['needs_principal'] as bool?) ?? false,
    createdAtUtc: _parseUtcDate(json['created_at'] ?? json['submitted_at']),
    escalationReason: escReasons.isNotEmpty
        ? escReasons.first
        : (sla['label'] as String?),
  );
}

BookingDetailDto mapBookingDetail(Map<String, dynamic> json) {
  final summary = mapBookingSummary(json);
  final eventDetails = json['event_details'] is Map
      ? asJsonMap(json['event_details'])
      : const <String, dynamic>{};
  final snapshot = json['price_snapshot'] is Map
      ? asJsonMap(json['price_snapshot'])
      : const <String, dynamic>{};
  final checks = asJsonMapList(json['automatic_checks']).map((c) {
    final checkStatus = (c['status'] as String?) ?? 'pass';
    return ApprovalCheckDto(
      label: (c['title'] as String?) ?? (c['key'] as String?) ?? 'Check',
      explanation: (c['explanation'] as String?) ?? '',
      passed: checkStatus == 'pass',
      isWarning: checkStatus == 'warn',
    );
  }).toList();
  final events = asJsonMapList(json['timeline']).map((ev) {
    final evType = (ev['type'] as String?) ?? 'created';
    return BookingEventDto(
      id: (ev['id'] ?? '').toString(),
      type: BookingEventType.fromWire(evType),
      title: (ev['note'] as String?) ??
          evType.replaceAll('_', ' ').toUpperCase(),
      occurredAtUtc: _parseUtcDate(ev['created_at']),
      actorName: ev['actor_name'] as String?,
      note: ev['note'] as String?,
    );
  }).toList();
  final conditions = (json['conditions'] as List?)
          ?.map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList() ??
      const <String>[];

  return BookingDetailDto(
    summary: summary,
    purpose: _firstNonEmpty([
          eventDetails['purpose'],
          eventDetails['description'],
          eventDetails['title'],
        ]) ??
        '',
    quote: mapPriceQuote(snapshot),
    checks: checks,
    events: events,
    conditionsText: conditions.isNotEmpty ? conditions.join('\n') : null,
    rejectionReason:
        (json['cancellation_reason'] ?? json['rejection_reason']) as String?,
    qrPayload: json['qr_token'] as String?,
    paymentDeadlineUtc: json['payment_deadline'] == null
        ? null
        : _parseUtcDate(json['payment_deadline']),
  );
}

FormFieldDto _mapFormField(Map<String, dynamic> f) {
  final options = asJsonMapList(f['options'])
      .map(
        (o) => FormOptionDto(
          value: (o['value'] ?? '').toString(),
          label: (o['label'] ?? o['value'] ?? '').toString(),
          iconKey: o['icon'] as String?,
          description: o['description'] as String?,
        ),
      )
      .toList();

  VisibilityRuleDto? visibleIf;
  final rawVis = f['visible_if'];
  if (rawVis is Map) {
    final vis = asJsonMap(rawVis);
    visibleIf = VisibilityRuleDto(
      fieldKey: (vis['field'] as String?) ?? '',
      op: (vis['op'] as String?) ?? 'eq',
      value: (vis['value'] as Object?) ?? true,
    );
  }

  return FormFieldDto(
    key: (f['key'] ?? '').toString(),
    type: (f['type'] as String?) ?? 'text',
    label: (f['label'] as String?) ?? '',
    required: (f['required'] as bool?) ?? false,
    helpText: (f['help'] ?? f['help_text']) as String?,
    placeholder: f['placeholder'] as String?,
    mapsTo: f['maps_to'] as String?,
    options: options,
    min: (f['min'] as num?)?.toDouble(),
    max: (f['max'] as num?)?.toDouble(),
    step: (f['step'] as num?)?.toDouble(),
    unitLabel: (f['unit'] ?? f['unit_label']) as String?,
    visibleIf: visibleIf,
  );
}

FormDefinitionDto mapFormDefinition(FormKey key, Map<String, dynamic> json) {
  final schema = json['schema'] is Map
      ? asJsonMap(json['schema'])
      : json;
  final rawSections = asJsonMapList(schema['sections']);
  final rawTopFields = asJsonMapList(schema['fields']);

  final fieldsBySection = <String, List<Map<String, dynamic>>>{};
  for (final f in rawTopFields) {
    final secKey = (f['section'] as String?) ?? 'general';
    fieldsBySection.putIfAbsent(secKey, () => []).add(f);
  }

  final sections = <FormSectionDto>[];
  for (final s in rawSections) {
    final secId = (s['key'] ?? s['id'] ?? 'general').toString();
    final nestedFields = asJsonMapList(s['fields']);
    final grouped = List<Map<String, dynamic>>.from(
      nestedFields.isNotEmpty
          ? nestedFields
          : (fieldsBySection.remove(secId) ?? const <Map<String, dynamic>>[]),
    )..sort(
        (a, b) =>
            ((a['order'] as num?) ?? 0).compareTo((b['order'] as num?) ?? 0),
      );
    sections.add(
      FormSectionDto(
        id: secId,
        title: (s['title'] as String?) ?? 'Details',
        description: s['description'] as String?,
        fields: grouped.map(_mapFormField).toList(),
      ),
    );
  }

  // Append any fields whose `section` did not match an explicit section header.
  if (fieldsBySection.isNotEmpty) {
    final remainder = fieldsBySection.values.expand((e) => e).toList();
    sections.add(
      FormSectionDto(
        id: 'general',
        title: 'Details',
        fields: remainder.map(_mapFormField).toList(),
      ),
    );
  }

  return FormDefinitionDto(
    key: FormKey.fromWire((json['key'] as String?) ?? key.wireValue),
    version: (json['version'] as num?)?.toInt() ?? 1,
    title: (schema['title'] as String?) ?? 'Event requirements',
    sections: sections,
  );
}

CustomiserRecommendationDto mapCustomiserRecommendation(
  Map<String, dynamic> json,
) {
  final venueJson = json['venue'] is Map
      ? asJsonMap(json['venue'])
      : const <String, dynamic>{};
  final missingList = asJsonMapList(json['missing_preferences']);
  final suggestedIds = asJsonMapList(json['suggested_addons'])
      .map((a) => (a['addon_id'] ?? a['id'] ?? '').toString())
      .where((id) => id.isNotEmpty)
      .toList();

  return CustomiserRecommendationDto(
    venue: mapVenueSummary(venueJson),
    matchPercentage: (json['match_percent'] as num?)?.toInt() ?? 0,
    reasons: List<String>.from((json['reasons'] as List?) ?? const []),
    estimatedTotalPaise: (json['estimated_cost_paise'] as num?)?.toInt() ?? 0,
    suggestedAddonIds: suggestedIds,
    missingPreferencePrompt: missingList.isNotEmpty
        ? missingList.first['prompt'] as String?
        : null,
  );
}

StaffDashboardDto mapStaffDashboard(Map<String, dynamic> json) {
  final rawKpis = json['kpis'] is Map
      ? asJsonMap(json['kpis'])
      : const <String, dynamic>{};
  final kpis = <KpiMetricDto>[];
  for (final entry in rawKpis.entries) {
    if (entry.value is! Map) continue;
    final tile = asJsonMap(entry.value);
    final delta = (tile['delta_percent'] as num?)?.toDouble();
    final deltaLabel = delta == null
        ? 'Current period'
        : '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}% vs last period';
    kpis.add(
      KpiMetricDto(
        label: (tile['label'] as String?) ?? entry.key,
        valueLabel: (tile['formatted'] as String?) ??
            (tile['value']?.toString() ?? '0'),
        deltaLabel: deltaLabel,
        deltaPositive: (delta ?? 0) >= 0,
        sparkline: (tile['sparkline'] as List?)
                ?.whereType<num>()
                .map((n) => n.toDouble())
                .toList() ??
            const [],
      ),
    );
  }

  final waiting = asJsonMapList(json['waiting_longer_than_sla'])
      .map(mapBookingSummary)
      .toList();
  final today = asJsonMapList(json['todays_schedule'])
      .map(mapBookingSummary)
      .toList();

  final exec = (json['executive_summary'] as String?) ??
      '${waiting.length} SLA-flagged requests awaiting action and '
          '${today.length} events scheduled today.';

  return StaffDashboardDto(
    kpis: kpis,
    pendingQueue: waiting,
    todaySchedule: today,
    executiveSummary: exec,
  );
}

MediaUploadTicketDto mapMediaUploadTicket(
  Map<String, dynamic> json, {
  required String defaultContentType,
}) {
  final uploadUrl = (json['upload_url'] as String?) ?? '';
  final headersRaw = json['headers'] is Map
      ? asJsonMap(json['headers'])
      : const <String, dynamic>{};
  final headers = headersRaw.map((k, v) => MapEntry(k, v.toString()));
  if (headers.isEmpty) {
    headers['Content-Type'] = defaultContentType;
  }

  return MediaUploadTicketDto(
    uploadId: (json['storage_key'] as String?) ?? '',
    presignedPutUrl: uploadUrl,
    publicUrl: (json['public_url'] as String?) ?? uploadUrl.split('?').first,
    headers: headers,
  );
}
