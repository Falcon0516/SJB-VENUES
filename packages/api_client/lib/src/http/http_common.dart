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

/// Returns the origin base URL (without `/api/v1`) from [dio]'s configured `baseUrl`.
String originBaseUrlFromDio(Dio dio) => normalizeOriginBaseUrl(dio.options.baseUrl);

/// Builds an absolute `/api/v1/...` URL using [dio]'s configured origin.
String resolveV1AbsoluteUrl(Dio dio, String v1RelativePath) {
  final origin = originBaseUrlFromDio(dio);
  final clean = v1RelativePath.startsWith('/') ? v1RelativePath : '/$v1RelativePath';
  return origin.isEmpty ? '/api/v1$clean' : '$origin/api/v1$clean';
}

/// Normalizes a nullable URL against [originBaseUrl] when non-empty.
String? normalizeOptionalUrl(
  String? rawUrl, {
  String? originBaseUrl,
}) {
  final trimmed = rawUrl?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (originBaseUrl == null || originBaseUrl.trim().isEmpty) {
    return trimmed;
  }
  return normalizeRemoteUrl(trimmed, originBaseUrl: originBaseUrl);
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

String formatIstDateParam(DateTime date) {
  final target = (date.hour == 0 &&
          date.minute == 0 &&
          date.second == 0 &&
          date.millisecond == 0 &&
          date.microsecond == 0)
      ? date
      : toIstWallClock(date);
  final y = target.year.toString().padLeft(4, '0');
  final m = target.month.toString().padLeft(2, '0');
  final d = target.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime _parseUtcDate(Object? raw, {DateTime? fallback}) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.isNotEmpty) {
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed.toUtc();
  }
  return fallback ?? DateTime.now().toUtc();
}

PublicSettingsDto mapPublicSettings(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final contact = json['contact.admin'] is Map
      ? asJsonMap(json['contact.admin'])
      : const <String, dynamic>{};
  final brandingMap = json['branding'] is Map
      ? asJsonMap(json['branding'])
      : const <String, dynamic>{};
  final phones = (contact['phones'] as List?) ?? const [];
  final firstPhone = phones.isNotEmpty
      ? phones.first.toString()
      : (contact['phone']?.toString() ?? '+91 80 2861 2445');

  final brandingDto = brandingMap.isEmpty
      ? null
      : BrandingPublicDto(
          institutionName: _firstNonEmpty([brandingMap['institution_name']]),
          shortName: _firstNonEmpty([brandingMap['short_name']]),
          address: _firstNonEmpty([brandingMap['address']]),
          logoUrl: normalizeOptionalUrl(
            _firstNonEmpty([brandingMap['logo_url']]),
            originBaseUrl: originBaseUrl,
          ),
          accentColor: _firstNonEmpty([
            brandingMap['accent_color'],
            brandingMap['accent_colour'],
          ]),
          gstHeader: _firstNonEmpty([brandingMap['gst_header']]),
          invoiceFooter: _firstNonEmpty([brandingMap['invoice_footer']]),
        );

  return PublicSettingsDto(
    institutionName: _firstNonEmpty([brandingMap['institution_name']]) ??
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
    branding: brandingDto,
    cancellationTiers: asJsonMapList(json['cancellation.tiers']),
  );
}

const String _defaultVenueBlurhash = r'L57$o^~q00IU-;x[?bs:00?bM{of';

const Map<String, String> _venueAssetStemsBySlug = <String, String>{
  'main-auditorium': 'main_auditorium',
  'auditorium': 'main_auditorium',
  'sjbit-gallery': 'gallery',
  'gallery': 'gallery',
  'csc-seminar-hall': 'csc_seminar',
  'csc-seminar': 'csc_seminar',
  'dept-seminar-hall': 'dept_seminar',
  'department-seminar-hall': 'dept_seminar',
  'dept-seminar': 'dept_seminar',
  'indoor-stadium': 'stadium',
  'stadium': 'stadium',
  'board-room': 'boardroom',
  'boardroom': 'boardroom',
};

const Map<String, String> _addonAssetStems = <String, String>{
  'chairs': 'chairs',
  'chair': 'chairs',
  'tables': 'tables',
  'table': 'tables',
  'wireless-mic': 'wireless_mic',
  'podium': 'podium',
  'podium-addon': 'podium',
  'lighting': 'lighting',
  'spotlight': 'lighting',
  'projector': 'projector',
  'live-stream': 'live_stream',
  'livestream': 'live_stream',
  'live-streaming': 'live_stream',
  'stage-extension': 'stage_extension',
  'stage-ext': 'stage_extension',
  'stage-platform': 'stage_extension',
  'ac-boost': 'ac_boost',
  'ac-unit': 'ac_boost',
  'power-backup': 'power_backup',
  'power': 'power_backup',
  'generator': 'power_backup',
  'speakers': 'speakers',
  'registration-desk': 'registration_desk',
  'desk': 'registration_desk',
};

String _normalizeAssetLookupKey(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll('_', '-')
    .replaceAll(' ', '-');

String _venueAssetStemForSlug(String? slug) {
  if (slug != null && slug.trim().isNotEmpty) {
    final key = _normalizeAssetLookupKey(slug);
    final exact = _venueAssetStemsBySlug[key];
    if (exact != null) return exact;
    for (final entry in _venueAssetStemsBySlug.entries) {
      if (key.contains(entry.key)) return entry.value;
    }
  }
  return 'main_auditorium';
}

/// Returns bundled `asset://assets/venues/...` fallback media for [slug].
VenueMediaDto fallbackCoverMediaForSlug(
  String? slug, {
  int index = 1,
  String? caption,
}) {
  final stem = _venueAssetStemForSlug(slug);
  final suffix = index.clamp(1, 3).toString().padLeft(2, '0');
  return VenueMediaDto(
    id: 'media-$stem-$suffix',
    kind: MediaKind.photo,
    thumbUrl: 'asset://assets/venues/${stem}_$suffix@card.webp',
    cardUrl: 'asset://assets/venues/${stem}_$suffix@card.webp',
    heroUrl: 'asset://assets/venues/${stem}_$suffix.webp',
    fullUrl: 'asset://assets/venues/${stem}_$suffix.webp',
    blurhash: _defaultVenueBlurhash,
    caption: caption,
    sortOrder: index - 1,
    isCover: index == 1,
  );
}

/// Returns all 3 bundled `asset://assets/venues/...` gallery photos for [slug].
List<VenueMediaDto> fallbackGalleryMediaForSlug(String? slug) => [
      fallbackCoverMediaForSlug(slug),
      fallbackCoverMediaForSlug(slug, index: 2),
      fallbackCoverMediaForSlug(slug, index: 3),
    ];

/// Returns bundled `asset://assets/addons/...` card asset URL for an add-on.
String? fallbackAddonImageUrl({
  String? slug,
  String? iconKey,
  String? id,
}) {
  final candidates = <String?>[
    slug,
    if (id != null) id.replaceFirst(RegExp('^addon-'), ''),
    iconKey,
  ];
  for (final candidate in candidates) {
    if (candidate == null || candidate.trim().isEmpty) continue;
    final normalized = _normalizeAssetLookupKey(candidate);
    final stem = _addonAssetStems[normalized];
    if (stem != null) {
      return 'asset://assets/addons/$stem@card.webp';
    }
  }
  return null;
}

VenueMediaDto mapVenueMedia(
  Map<String, dynamic> json, {
  String? fallbackSlug,
  String? originBaseUrl,
}) {
  final variantsRaw = json['url_variants'] ?? json['variants'];
  final variants =
      variantsRaw is Map ? asJsonMap(variantsRaw) : const <String, dynamic>{};
  final fallbackMedia = fallbackCoverMediaForSlug(fallbackSlug);
  final rawFallback = _firstNonEmpty([
    variants['card'],
    variants['thumb'],
    variants['hero'],
    variants['full'],
    json['url'],
  ]);
  final fallback = normalizeOptionalUrl(
        rawFallback,
        originBaseUrl: originBaseUrl,
      ) ??
      fallbackMedia.cardUrl;

  String pickUrl(List<Object?> candidates, String defaultUrl) {
    final raw = _firstNonEmpty(candidates);
    return normalizeOptionalUrl(raw, originBaseUrl: originBaseUrl) ??
        (rawFallback != null ? fallback : defaultUrl);
  }

  return VenueMediaDto(
    id: (json['id'] ?? 'media').toString(),
    kind: MediaKind.fromWire((json['kind'] as String?) ?? 'photo'),
    thumbUrl: pickUrl([variants['thumb'], rawFallback], fallbackMedia.thumbUrl),
    cardUrl: pickUrl(
      [variants['card'], variants['thumb'], rawFallback],
      fallbackMedia.cardUrl,
    ),
    heroUrl: pickUrl(
      [variants['hero'], variants['full'], rawFallback],
      fallbackMedia.heroUrl,
    ),
    fullUrl: pickUrl(
      [variants['full'], variants['hero'], rawFallback],
      fallbackMedia.fullUrl,
    ),
    blurhash: (json['blurhash'] as String?) ?? _defaultVenueBlurhash,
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
  String? originBaseUrl,
  VenueMediaDto? coverOverride,
}) {
  final cards = rateCards ?? asJsonMapList(json['rate_cards']);
  final primaryCard = _pickPrimaryRateCard(cards);
  final startingPaise = (json['starting_price_paise'] as num?)?.toInt() ?? 0;
  final hourlyPaise =
      (primaryCard?['hourly_paise'] as num?)?.toInt() ?? startingPaise;
  final halfDayPaise = (primaryCard?['half_day_paise'] as num?)?.toInt() ??
      (json['half_day_price_paise'] as num?)?.toInt() ??
      (hourlyPaise > 0 ? hourlyPaise * 4 : 0);
  final fullDayPaise = (primaryCard?['full_day_paise'] as num?)?.toInt() ??
      (json['full_day_price_paise'] as num?)?.toInt() ??
      (halfDayPaise > 0 ? halfDayPaise * 2 : 0);

  final slug = (json['slug'] as String?) ?? json['id'].toString();
  final coverJson = json['cover_media'] ?? json['cover'];
  final coverMedia = coverOverride ??
      (coverJson is Map
          ? mapVenueMedia(
              asJsonMap(coverJson),
              fallbackSlug: slug,
              originBaseUrl: originBaseUrl,
            )
          : fallbackCoverMediaForSlug(slug));

  final hint = json['availability_hint'];
  final hintStatus = hint is Map ? hint['status']?.toString() : null;
  final available = hintStatus == null ||
      (hintStatus != 'booked' && hintStatus != 'closed');

  return VenueSummaryDto(
    id: json['id'].toString(),
    slug: slug,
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

AddonDto mapAddon(
  Map<String, dynamic> a, {
  String? originBaseUrl,
}) {
  final id = a['id'].toString();
  final slug = _firstNonEmpty([a['slug']]);
  final iconKey = (a['icon'] as String?) ?? 'sparkles';
  final rawPhoto = _firstNonEmpty([a['photo_url'], a['image_url']]);
  final imageUrl =
      normalizeOptionalUrl(rawPhoto, originBaseUrl: originBaseUrl) ??
          fallbackAddonImageUrl(slug: slug, iconKey: iconKey, id: id);

  return AddonDto(
    id: id,
    slug: slug,
    name: (a['name'] as String?) ?? '',
    description: (a['description'] as String?) ?? '',
    unit: AddonUnit.fromWire((a['unit'] as String?) ?? 'piece'),
    unitPricePaise: (a['price_paise'] as num?)?.toInt() ?? 0,
    minQty: (a['min_qty'] as num?)?.toInt() ?? 1,
    maxQuantity: (a['max_qty'] as num?)?.toInt() ?? 100,
    stock: (a['stock'] as num?)?.toInt(),
    availableStock: (a['available_stock'] as num?)?.toInt(),
    isIncluded: (a['is_included'] as bool?) ?? false,
    basePricePaise: (a['base_price_paise'] as num?)?.toInt(),
    priceOverridePaise: (a['price_override_paise'] as num?)?.toInt(),
    defaultTags: List<String>.from((a['default_tags'] as List?) ?? const []),
    iconKey: iconKey,
    imageUrl: imageUrl,
  );
}

const List<(String, String)> _orderedWeekDays = <(String, String)>[
  ('mon', 'Mon'),
  ('tue', 'Tue'),
  ('wed', 'Wed'),
  ('thu', 'Thu'),
  ('fri', 'Fri'),
  ('sat', 'Sat'),
  ('sun', 'Sun'),
];

String? _extractDayWindow(Object? rawEntry) {
  if (rawEntry is! Map) return null;
  final entry = asJsonMap(rawEntry);
  if (entry['closed'] == true) return null;
  final ranges = entry['ranges'];
  if (ranges is List && ranges.isNotEmpty) {
    final segments = <String>[];
    for (final r in ranges) {
      if (r is! Map) continue;
      final rangeMap = asJsonMap(r);
      final open = _firstNonEmpty([rangeMap['start'], rangeMap['open']]);
      final close = _firstNonEmpty([rangeMap['end'], rangeMap['close']]);
      if (open != null && close != null) {
        segments.add('$open to $close');
      }
    }
    if (segments.isNotEmpty) return segments.join(', ');
  }
  final open = _firstNonEmpty([entry['open'], entry['start']]);
  final close = _firstNonEmpty([entry['close'], entry['end']]);
  if (open != null && close != null) {
    return '$open to $close';
  }
  if (entry['closed'] == false) {
    return '08:00 to 20:00';
  }
  return null;
}

String _formatDayRangeLabel(List<String> labels) {
  if (labels.length == 1) return labels.first;
  return '${labels.first}–${labels.last}';
}

String _formatOperatingHours(Object? rawHours) {
  const defaultHours = 'Mon–Sat · 08:00 am to 08:00 pm IST';
  if (rawHours is! Map || rawHours.isEmpty) return defaultHours;
  final hours = asJsonMap(rawHours);

  final parsed = <({String label, String? window})>[
    for (final day in _orderedWeekDays)
      (label: day.$2, window: _extractDayWindow(hours[day.$1])),
  ];

  final openGroups = <({List<String> labels, String window})>[];
  final closedLabels = <String>[];

  String? prevWindow;
  for (final day in parsed) {
    final w = day.window;
    if (w == null) {
      closedLabels.add(day.label);
      prevWindow = null;
      continue;
    }
    if (prevWindow == w && openGroups.isNotEmpty) {
      openGroups.last.labels.add(day.label);
    } else {
      openGroups.add((labels: <String>[day.label], window: w));
    }
    prevWindow = w;
  }

  if (openGroups.isEmpty) {
    return 'Closed all week';
  }

  final allSameWindow =
      openGroups.every((g) => g.window == openGroups.first.window);
  final activeSummary = allSameWindow
      ? '${openGroups.map((g) => _formatDayRangeLabel(g.labels)).join(', ')} · ${openGroups.first.window} IST'
      : '${openGroups.map((g) => '${_formatDayRangeLabel(g.labels)} · ${g.window}').join(' · ')} IST';

  if (closedLabels.isEmpty) {
    return activeSummary;
  }
  return '$activeSummary · ${closedLabels.join(', ')} closed';
}

VenueDetailDto mapVenueDetail(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final rateCards = asJsonMapList(json['rate_cards']);
  final slug = (json['slug'] as String?) ?? json['id'].toString();
  final media = asJsonMapList(json['media'])
      .map(
        (m) => mapVenueMedia(
          m,
          fallbackSlug: slug,
          originBaseUrl: originBaseUrl,
        ),
      )
      .toList();
  final photoMedia = media
      .where((m) => m.kind == MediaKind.photo)
      .toList(growable: false);
  final derivedCover = json['cover_media'] is Map || json['cover'] is Map
      ? null
      : (photoMedia.isNotEmpty
          ? photoMedia.firstWhere(
              (m) => m.isCover,
              orElse: () => photoMedia.first,
            )
          : null);
  final summary = mapVenueSummary(
    json,
    rateCards: rateCards,
    originBaseUrl: originBaseUrl,
    coverOverride: derivedCover,
  );
  final primaryCard = _pickPrimaryRateCard(rateCards);
  final weekendRule = primaryCard?['weekend_rule'];
  var weekendPercent = 0;
  if (weekendRule is Map) {
    weekendPercent = ((weekendRule['percent'] ??
                weekendRule['surcharge_percent'] ??
                weekendRule['value'] ??
                0) as num)
            .toInt();
  }

  final rulesText = (json['rules_text'] as String?) ?? '';
  final rules = rulesText
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);

  final facilities = asJsonMapList(json['facilities'])
      .map(
        (f) => FacilityDto(
          id: f['id'].toString(),
          name: (f['name'] as String?) ?? '',
          iconKey: (f['icon'] as String?) ?? 'sparkles',
          description: _firstNonEmpty([f['description'], f['notes']]),
        ),
      )
      .toList();
  final addons = asJsonMapList(json['addons'])
      .map((a) => mapAddon(a, originBaseUrl: originBaseUrl))
      .toList();

  final hoursLabel = _formatOperatingHours(json['hours']);

  final tags = List<String>.from((json['tags'] as List?) ?? const []);

  return VenueDetailDto(
    summary: summary,
    description: (json['description'] as String?) ?? '',
    rules: rules,
    operatingHoursLabel: hoursLabel,
    cleaningFeePaise: (json['cleaning_fee_paise'] as num?)?.toInt() ?? 0,
    weekendSurchargePercent: weekendPercent,
    media: media.isNotEmpty
        ? media
        : fallbackGalleryMediaForSlug(summary.slug),
    facilities: facilities,
    addons: addons,
    needsPrincipalAlways:
        tags.contains('principal_always') || tags.contains('needs_principal'),
    minLeadHours: (json['min_lead_hours'] as num?)?.toInt(),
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

BookingSummaryDto mapBookingSummary(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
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
  final explicitThumb = normalizeOptionalUrl(
    _firstNonEmpty([json['venue_thumb_url']]),
    originBaseUrl: originBaseUrl,
  );
  final venueSlug = _firstNonEmpty([json['venue_slug']]);

  return BookingSummaryDto(
    id: (json['id'] ?? json['booking_id'] ?? '').toString(),
    referenceCode: (json['reference'] as String?) ?? '',
    venueId: (json['venue_id'] ?? '').toString(),
    venueName: (json['venue_name'] as String?) ?? 'Campus Venue',
    eventName: _firstNonEmpty([
          json['event_title'],
          json['title'],
          eventDetails['title'],
          eventDetails['event_name'],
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
    venueThumbUrl: explicitThumb ??
        (venueSlug != null
            ? fallbackCoverMediaForSlug(venueSlug).cardUrl
            : null),
  );
}

BookingDetailDto mapBookingDetail(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final summary = mapBookingSummary(json, originBaseUrl: originBaseUrl);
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
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final venueJson = json['venue'] is Map
      ? asJsonMap(json['venue'])
      : const <String, dynamic>{};
  final missingList = asJsonMapList(json['missing_preferences']);
  final suggestedIds = asJsonMapList(json['suggested_addons'])
      .map((a) => (a['addon_id'] ?? a['id'] ?? '').toString())
      .where((id) => id.isNotEmpty)
      .toList();

  return CustomiserRecommendationDto(
    venue: mapVenueSummary(venueJson, originBaseUrl: originBaseUrl),
    matchPercentage: (json['match_percent'] as num?)?.toInt() ?? 0,
    reasons: List<String>.from((json['reasons'] as List?) ?? const []),
    estimatedTotalPaise: (json['estimated_cost_paise'] as num?)?.toInt() ?? 0,
    suggestedAddonIds: suggestedIds,
    missingPreferencePrompt: missingList.isNotEmpty
        ? missingList.first['prompt'] as String?
        : null,
  );
}

VenueRedirectTargetDto mapVenueRedirectTarget(
  Map<String, dynamic> json, {
  VenueSummaryDto? fallbackVenue,
  String? originBaseUrl,
}) {
  final slug = _firstNonEmpty([
        json['slug'],
        json['venue_slug'],
        fallbackVenue?.slug,
      ]) ??
      'main-auditorium';
  final venueId = _firstNonEmpty([
        json['venue_id'],
        json['id'],
        fallbackVenue?.id,
      ]) ??
      slug;
  final name = _firstNonEmpty([
        json['name'],
        json['venue_name'],
        fallbackVenue?.name,
      ]) ??
      'Campus Venue';
  final detailPath = _firstNonEmpty([
        json['venue_detail_path'],
        json['detail_path'],
        json['path'],
      ]) ??
      '/venues/$slug';
  final bookPath = _firstNonEmpty([
        json['book_path'],
      ]) ??
      '/venues/$slug/book';

  return VenueRedirectTargetDto(
    venueId: venueId,
    slug: slug,
    name: name,
    detailPath: detailPath,
    bookPath: bookPath,
    category: _firstNonEmpty([json['category'], fallbackVenue?.category]),
    campusLocation: _firstNonEmpty([
      json['location_text'],
      json['campus_location'],
      fallbackVenue?.campusLocation,
    ]),
    capacity: (json['capacity'] as num?)?.toInt() ?? fallbackVenue?.capacity,
    coverUrl: normalizeOptionalUrl(
          _firstNonEmpty([json['cover_url'], json['card_url']]),
          originBaseUrl: originBaseUrl,
        ) ??
        fallbackVenue?.coverMedia.cardUrl,
  );
}

CustomiserAskMatchDto mapCustomiserAskMatch(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final venueJson = json['venue'] is Map
      ? asJsonMap(json['venue'])
      : json;
  final venue = mapVenueSummary(venueJson, originBaseUrl: originBaseUrl);

  final redirectJson = json['redirect_target'] is Map
      ? asJsonMap(json['redirect_target'])
      : (json['redirect'] is Map
          ? asJsonMap(json['redirect'])
          : const <String, dynamic>{});

  final prefillMap = json['prefill'] is Map
      ? asJsonMap(json['prefill'])
      : (redirectJson['prefill'] is Map
          ? asJsonMap(redirectJson['prefill'])
          : const <String, dynamic>{});
  final rangeMap = prefillMap['range'] is Map
      ? asJsonMap(prefillMap['range'])
      : const <String, dynamic>{};

  final rawAddonIds = <String>[];
  for (final a in asJsonMapList(json['suggested_addons'])) {
    final id = (a['addon_id'] ?? a['id'] ?? '').toString().trim();
    if (id.isNotEmpty) rawAddonIds.add(id);
  }
  if (rawAddonIds.isEmpty && json['suggested_addon_ids'] is List) {
    for (final rawId in json['suggested_addon_ids'] as List) {
      final id = rawId.toString().trim();
      if (id.isNotEmpty) rawAddonIds.add(id);
    }
  }
  if (rawAddonIds.isEmpty) {
    for (final a in asJsonMapList(prefillMap['addons'])) {
      final id = (a['addon_id'] ?? a['id'] ?? '').toString().trim();
      if (id.isNotEmpty) rawAddonIds.add(id);
    }
  }

  var rulesNote = _firstNonEmpty([
    json['rules_note'],
    json['rules_summary'],
    json['rule_note'],
  ]);
  if (rulesNote == null && json['rules'] is List) {
    final rulesList = (json['rules'] as List)
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (rulesList.isNotEmpty) {
      rulesNote = rulesList.join(' · ');
    }
  }

  return CustomiserAskMatchDto(
    venue: venue,
    matchPercent: ((json['match_percent'] ??
                json['match_percentage'] ??
                json['score'] ??
                85) as num)
        .toInt()
        .clamp(0, 100),
    reasons: (json['reasons'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList() ??
        const <String>[],
    estimatedCostPaise: ((json['estimated_cost_paise'] ??
                json['estimated_total_paise'] ??
                0) as num)
        .toInt(),
    rulesNote: rulesNote,
    redirectTarget: mapVenueRedirectTarget(
      redirectJson,
      fallbackVenue: venue,
      originBaseUrl: originBaseUrl,
    ),
    suggestedAddonIds: rawAddonIds,
    prefillAttendees: (prefillMap['attendees'] as num?)?.toInt() ??
        (json['prefill_attendees'] as num?)?.toInt(),
    prefillEventType: _firstNonEmpty([
      prefillMap['event_type'],
      json['prefill_event_type'],
    ]),
    prefillLayout: _firstNonEmpty([
      prefillMap['layout'],
      json['prefill_layout'],
    ]),
    prefillStartsAtUtc: rangeMap['starts_at'] == null
        ? null
        : _parseUtcDate(rangeMap['starts_at']),
    prefillEndsAtUtc: rangeMap['ends_at'] == null
        ? null
        : _parseUtcDate(rangeMap['ends_at']),
  );
}

CustomiserAskResponseDto mapCustomiserAskResponse(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final rawMatches = asJsonMapList(
    json['matches'] ?? json['results'] ?? json['recommendations'],
  );
  final matches = rawMatches
      .map((m) => mapCustomiserAskMatch(m, originBaseUrl: originBaseUrl))
      .toList();

  final rawTargets = asJsonMapList(json['redirect_targets']);
  final redirectTargets = rawTargets.isNotEmpty
      ? rawTargets
          .map((t) => mapVenueRedirectTarget(t, originBaseUrl: originBaseUrl))
          .toList()
      : matches.map((m) => m.redirectTarget).toList();

  final extracted = json['extracted_fields'] is Map
      ? asJsonMap(json['extracted_fields'])
      : (json['fields'] is Map
          ? asJsonMap(json['fields'])
          : const <String, dynamic>{});

  final clarifyingQuestions = asJsonMapList(json['clarifying_questions'])
      .map(
        (q) => ClarifyingQuestionDto(
          id: (q['id'] ?? '').toString(),
          question: (q['question'] ?? '').toString(),
          options: asJsonMapList(q['options'])
              .map(
                (o) => ClarifyingOptionDto(
                  label: (o['label'] ?? '').toString(),
                  queryAppend: _firstNonEmpty([
                        o['query_append'],
                        o['queryAppend'],
                      ]) ??
                      '',
                  intent: (o['intent'] ?? '').toString(),
                ),
              )
              .toList(growable: false),
        ),
      )
      .toList(growable: false);

  final blocks = asJsonMapList(json['blocks']);

  return CustomiserAskResponseDto(
    answer: _firstNonEmpty([
          json['formatted_answer'],
          json['answer'],
          json['reply'],
          json['response'],
          json['message'],
          json['text'],
        ]) ??
        '',
    matches: matches,
    redirectTargets: redirectTargets,
    source: _firstNonEmpty([json['source']]),
    extractedFields: extracted,
    needsClarification: (json['needs_clarification'] as bool?) ?? false,
    clarifyingQuestions: clarifyingQuestions,
    blocks: blocks,
  );
}

List<StaffAiActionDto> _mapStaffAiActions(Object? raw) => asJsonMapList(raw)
    .map(
      (a) => StaffAiActionDto(
        label: (a['label'] ?? '').toString(),
        route: (a['route'] ?? '').toString(),
      ),
    )
    .toList(growable: false);

StaffAiAskResponseDto mapStaffAiAskResponse(Map<String, dynamic> json) {
  final rawFacts = json['verified_facts'];
  return StaffAiAskResponseDto(
    query: (json['query'] ?? '').toString(),
    formattedAnswer: _firstNonEmpty([
          json['formatted_answer'],
          json['answer'],
          json['message'],
        ]) ??
        '',
    source: _firstNonEmpty([json['source']]) ?? 'rules',
    blocks: asJsonMapList(json['blocks']),
    actions: _mapStaffAiActions(json['actions']),
    verifiedFacts: rawFacts is Map
        ? asJsonMap(rawFacts)
        : const <String, dynamic>{},
  );
}

StaffAiSummarizeResponseDto mapStaffAiSummarizeResponse(
  Map<String, dynamic> json,
) {
  final rawHighlights = json['day_highlights'];
  return StaffAiSummarizeResponseDto(
    scope: _firstNonEmpty([json['scope']]) ?? 'day',
    periodLabel: _firstNonEmpty([json['period_label']]) ?? '',
    formattedAnswer: _firstNonEmpty([
          json['formatted_answer'],
          json['answer'],
          json['message'],
        ]) ??
        '',
    source: _firstNonEmpty([json['source']]) ?? 'rules',
    blocks: asJsonMapList(json['blocks']),
    dayHighlights: rawHighlights is Map
        ? asJsonMap(rawHighlights)
        : const <String, dynamic>{},
    actions: _mapStaffAiActions(json['actions']),
  );
}

StaffDashboardDto mapStaffDashboard(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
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
      .map((b) => mapBookingSummary(b, originBaseUrl: originBaseUrl))
      .toList();
  final today = asJsonMapList(json['todays_schedule'])
      .map((b) => mapBookingSummary(b, originBaseUrl: originBaseUrl))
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
  String? originBaseUrl,
}) {
  final rawUploadUrl = (json['upload_url'] as String?) ?? '';
  final uploadUrl = normalizeOptionalUrl(
        rawUploadUrl,
        originBaseUrl: originBaseUrl,
      ) ??
      rawUploadUrl;
  final rawPublicUrl =
      _firstNonEmpty([json['public_url']]) ?? rawUploadUrl.split('?').first;
  final publicUrl = normalizeOptionalUrl(
        rawPublicUrl,
        originBaseUrl: originBaseUrl,
      ) ??
      rawPublicUrl;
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
    publicUrl: publicUrl,
    headers: headers,
  );
}

UserProfileDto mapUserProfile(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  final userMap =
      json['user'] is Map ? asJsonMap(json['user']) : json;
  final profileMap =
      json['profile'] is Map ? asJsonMap(json['profile']) : json;
  final rawExtra =
      profileMap['extra'] ?? json['extra'] ?? json['extra_answers'];
  final extra = rawExtra is Map
      ? rawExtra.map((k, v) => MapEntry(k.toString(), v))
      : const <String, dynamic>{};

  return UserProfileDto(
    id: (userMap['id'] ?? json['user_id'] ?? '').toString(),
    name: _firstNonEmpty([
          userMap['full_name'],
          userMap['name'],
          json['full_name'],
          json['name'],
        ]) ??
        '',
    email: userMap['email'] as String?,
    phone: userMap['phone'] as String?,
    renterType: RenterType.fromWire(
      (userMap['renter_type'] as String?) ?? 'external_organisation',
    ),
    organisationName: _firstNonEmpty([
      profileMap['organisation'],
      profileMap['organisation_name'],
      json['organisation'],
      json['organisation_name'],
    ]),
    profession: _firstNonEmpty([profileMap['profession'], json['profession']]),
    organisationDescription: _firstNonEmpty([
      profileMap['org_description'],
      profileMap['organisation_description'],
      json['org_description'],
      json['organisation_description'],
    ]),
    gstin: _firstNonEmpty([profileMap['gstin'], json['gstin']]),
    billingStateCode: _firstNonEmpty([
      profileMap['billing_state_code'],
      json['billing_state_code'],
    ]),
    billingStateName: _firstNonEmpty([
      profileMap['billing_state_name'],
      json['billing_state_name'],
    ]),
    billingAddress: _firstNonEmpty([
      profileMap['billing_address'],
      json['billing_address'],
    ]),
    photoUrl: normalizeOptionalUrl(
      _firstNonEmpty([
        profileMap['photo_url'],
        profileMap['avatar_url'],
        json['photo_url'],
        json['avatar_url'],
      ]),
      originBaseUrl: originBaseUrl,
    ),
    bannerUrl: normalizeOptionalUrl(
      _firstNonEmpty([
        profileMap['banner_url'],
        profileMap['custom_banner_url'],
        json['banner_url'],
        json['custom_banner_url'],
      ]),
      originBaseUrl: originBaseUrl,
    ),
    locale: (userMap['locale'] as String?) ?? 'en',
    isVerified: (userMap['is_verified'] as bool?) ?? false,
    extra: extra,
  );
}

DocumentRecordDto mapDocumentRecord(
  Map<String, dynamic> json, {
  String? originBaseUrl,
}) {
  return DocumentRecordDto(
    id: (json['id'] ?? '').toString(),
    kind: DocumentKind.fromWire((json['kind'] as String?) ?? 'other'),
    fileName: _firstNonEmpty([json['filename'], json['file_name']]) ??
        'document.pdf',
    contentType:
        _firstNonEmpty([json['mime'], json['content_type']]) ?? 'application/pdf',
    byteSize: ((json['size'] ?? json['byte_size']) as num?)?.toInt() ?? 0,
    status: DocumentStatus.fromWire((json['status'] as String?) ?? 'pending'),
    createdAtUtc: _parseUtcDate(json['created_at'] ?? json['uploaded_at_iso']),
    storageKey: _firstNonEmpty([json['storage_key']]),
    downloadUrl: normalizeOptionalUrl(
      _firstNonEmpty([
        json['download_url'],
        json['preview_url'],
        json['public_url'],
        json['url'],
      ]),
      originBaseUrl: originBaseUrl,
    ),
    rejectionReason: _firstNonEmpty([json['rejection_reason']]),
    bookingId: _firstNonEmpty([json['booking_id']]),
  );
}

UploadedUserMediaDto mapUploadedUserMedia(
  Map<String, dynamic> json, {
  required String fallbackPurpose,
  String? originBaseUrl,
}) {
  final variants = json['url_variants'] is Map
      ? asJsonMap(json['url_variants'])
      : const <String, dynamic>{};
  final rawUrl = _firstNonEmpty([
        json['public_url'],
        json['url'],
        variants['card'],
        variants['hero'],
        variants['thumb'],
      ]) ??
      '';
  final normalizedUrl =
      normalizeOptionalUrl(rawUrl, originBaseUrl: originBaseUrl) ?? rawUrl;
  return UploadedUserMediaDto(
    storageKey: _firstNonEmpty([json['storage_key']]) ?? normalizedUrl,
    publicUrl: normalizedUrl,
    purpose: _firstNonEmpty([json['purpose']]) ?? fallbackPurpose,
    mime: _firstNonEmpty([json['mime'], json['content_type']]),
    byteSize: ((json['size_bytes'] ?? json['size']) as num?)?.toInt(),
  );
}
