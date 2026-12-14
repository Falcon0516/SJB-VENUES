import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/venues/domain/venue_detail_models.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

final venueDetailRepositoryProvider = Provider<VenueDetailRepository>((ref) {
  return VenueDetailRepository(
    venuesRepo: ref.watch(venuesRepositoryProvider),
    availabilityRepo: ref.watch(availabilityRepositoryProvider),
    pricingRepo: ref.watch(pricingRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    env: ref.watch(appEnvProvider),
    ref: ref,
  );
});

class VenueDetailRepository {
  VenueDetailRepository({
    required VenuesRepository venuesRepo,
    required AvailabilityRepository availabilityRepo,
    required PricingRepository pricingRepo,
    required SharedPreferences prefs,
    required AppEnv env,
    required Ref ref,
  })  : _venuesRepo = venuesRepo,
        _availabilityRepo = availabilityRepo,
        _pricingRepo = pricingRepo,
        _prefs = prefs,
        _env = env,
        _ref = ref;

  final VenuesRepository _venuesRepo;
  final AvailabilityRepository _availabilityRepo;
  final PricingRepository _pricingRepo;
  final SharedPreferences _prefs;
  final AppEnv _env;
  final Ref _ref;

  Future<Result<VenueDetailBundle, AppFailure>> fetchVenueDetail(
    String slug,
  ) async {
    final res = await _venuesRepo.getVenueBySlug(slug);
    if (res.isErr) {
      final failure = res.errorOrNull!;
      if (failure is NetworkFailure || failure is OfflineFailure) {
        final cached = _readCachedVenue(slug);
        if (cached != null) {
          return Result.ok(
            VenueDetailBundle(
              detail: cached,
              extras: _enrichDefaultExtras(cached, const VenueDetailExtras()),
              fromOfflineCache: true,
            ),
          );
        }
      }
      return Result.err(failure);
    }

    final detail = res.getOrNull!;
    await _writeCachedVenue(slug, detail);

    var extras = const VenueDetailExtras();
    if (!_env.useFakeApi) {
      extras = await _fetchLiveExtras(slug);
    }
    return Result.ok(
      VenueDetailBundle(
        detail: detail,
        extras: _enrichDefaultExtras(detail, extras),
      ),
    );
  }

  VenueDetailExtras _enrichDefaultExtras(
    VenueDetailDto detail,
    VenueDetailExtras extras,
  ) {
    final cap = detail.summary.capacity;
    final layouts = extras.seatingLayouts.isNotEmpty
        ? extras.seatingLayouts
        : <String, int>{
            'Theatre': cap,
            'Classroom': (cap * 0.62).round().clamp(12, cap),
            'Banquet': (cap * 0.45).round().clamp(10, cap),
            'Cabaret': (cap * 0.36).round().clamp(8, cap),
          };
    final floorUrl = extras.floorplanUrl ??
        'asset://${VenueMediaResolver.resolveLayoutAsset(detail.summary.category)}';
    final floorCaption = extras.floorplanCaption ??
        '${detail.summary.name} — Scaled architectural layout';
    final rawVideo = extras.videoUrl?.trim();
    final videoUrl = (rawVideo == null ||
            rawVideo.isEmpty ||
            rawVideo.contains('intro_walkthrough_atrium') ||
            rawVideo.contains('SJBIT_Campus_Background_Slow_42s_1080p') ||
            rawVideo.contains('assets.local'))
        ? resolveDefaultWalkthroughVideo(detail.summary)
        : rawVideo;
    return VenueDetailExtras(
      seatingLayouts: layouts,
      videoUrl: videoUrl,
      tour360Url: extras.tour360Url,
      floorplanUrl: floorUrl,
      floorplanCaption: floorCaption,
      cancellationOverrideTiers: extras.cancellationOverrideTiers,
    );
  }

  static const String campusAerial360VideoAssetPath =
      'assets/videos/SJBIT_Campus_Background_Slow_42s_1080p.mp4';
  static const String campusAerial360VideoAsset =
      'asset://$campusAerial360VideoAssetPath';

  static String resolveDefaultWalkthroughVideo(VenueSummaryDto summary) {
    final key =
        '${summary.name.toLowerCase()} ${summary.slug.toLowerCase()} ${summary.category.toLowerCase()}';
    if (key.contains('auditorium')) {
      return 'asset://assets/videos/SJBAuditorium02_background.mp4';
    }
    if (key.contains('gallery')) {
      return 'asset://assets/videos/SJBIT_Gallery_Full360_42s_1080p.mp4';
    }
    if (key.contains('ise') || key.contains('dept')) {
      return 'asset://assets/videos/SJBIT_CSEISE_block10_full360.mp4';
    }
    if (key.contains('seminar')) {
      return 'asset://assets/videos/sjbit_seminar_hall_360.mp4';
    }
    if (key.contains('outdoor') ||
        key.contains('ground') ||
        key.contains('cricket')) {
      return 'asset://assets/videos/SJBIT_OpenGround02_360_bg.mp4';
    }
    if (key.contains('indoor') ||
        key.contains('stadium') ||
        key.contains('badminton') ||
        key.contains('sports')) {
      return 'asset://assets/videos/sjbit_indoor_badminton_full360.mp4';
    }
    if (key.contains('board') ||
        key.contains('conference') ||
        key.contains('lobby')) {
      return 'asset://assets/videos/SJBIT_Trust_Office_Lobby_360_Tour_10s_1080p.mp4';
    }
    return campusAerial360VideoAsset;
  }

  String? _normalizeOptionalAssetUrl(Object? raw) {
    final s = raw?.toString().trim();
    if (s == null || s.isEmpty) return null;
    return _env.normalizeAssetUrl(s);
  }

  Future<VenueDetailExtras> _fetchLiveExtras(String slug) async {
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/venues/${Uri.encodeComponent(slug)}'),
      );
      final data = res.data;
      if (data == null) return const VenueDetailExtras();
      final rawLayouts = data['seating_layouts'];
      final layouts = <String, int>{};
      if (rawLayouts is Map) {
        for (final entry in rawLayouts.entries) {
          final v = entry.value;
          if (v is num) {
            layouts[entry.key.toString()] = v.toInt();
          }
        }
      }
      final floorplan = data['floorplan_media'];
      String? floorUrl;
      String? floorCaption;
      if (floorplan is Map) {
        final variants = floorplan['url_variants'] ?? floorplan['variants'];
        if (variants is Map) {
          floorUrl = _normalizeOptionalAssetUrl(
            variants['full'] ??
                variants['hero'] ??
                variants['card'] ??
                variants['thumb'],
          );
        }
        floorUrl ??= _normalizeOptionalAssetUrl(
          floorplan['url'] ?? floorplan['public_url'],
        );
        floorCaption = floorplan['caption']?.toString();
      }

      final overrideTiers = <Map<String, dynamic>>[];
      final rawOverride = data['cancellation_override'];
      if (rawOverride is Map) {
        final rawTiers = rawOverride['tiers'];
        if (rawTiers is List) {
          for (final t in rawTiers) {
            if (t is Map) {
              overrideTiers.add(
                t.map((k, v) => MapEntry(k.toString(), v)),
              );
            }
          }
        }
      }

      return VenueDetailExtras(
        seatingLayouts: layouts,
        videoUrl: _normalizeOptionalAssetUrl(data['video_url']),
        tour360Url: _normalizeOptionalAssetUrl(data['tour_360_url']),
        floorplanUrl: floorUrl,
        floorplanCaption: floorCaption,
        cancellationOverrideTiers: overrideTiers,
      );
    } catch (_) {
      return const VenueDetailExtras();
    }
  }

  Future<Result<List<DayAvailabilityDto>, AppFailure>> fetchAvailability({
    required String venueId,
    required DateTime fromUtc,
    required DateTime toUtc,
  }) {
    return _availabilityRepo.getAvailability(
      venueId: venueId,
      fromUtc: fromUtc,
      toUtc: toUtc,
    );
  }

  Future<Result<PriceQuoteDto, AppFailure>> fetchQuote({
    required String venueId,
    required VenueSelectionState selection,
  }) {
    return _pricingRepo.quote(
      PriceQuoteRequestDto(
        venueId: venueId,
        renterCategory: selection.renterCategory,
        startsAtUtc: selection.startsAtUtc,
        endsAtUtc: selection.endsAtUtc,
        addonQuantities: selection.addonQuantities,
      ),
    );
  }

  Future<VenueReviewsResult> fetchReviews({
    required String slug,
    String? cursor,
    int limit = 10,
  }) async {
    if (!_env.useFakeApi) {
      try {
        final dio = _ref.read(dioProvider);
        final res = await dio.get<Map<String, dynamic>>(
          resolveV1Path(
            dio.options.baseUrl,
            '/venues/${Uri.encodeComponent(slug)}/reviews',
          ),
          queryParameters: <String, dynamic>{
            if (cursor != null) 'cursor': cursor,
            'limit': limit,
          },
        );
        final itemsRaw = res.data?['items'];
        final nextCursor = res.data?['next_cursor']?.toString();
        if (itemsRaw is List) {
          final parsed = itemsRaw.whereType<Map<dynamic, dynamic>>().map((m) {
            return VenueReviewItem(
              id: (m['id'] ?? '').toString(),
              authorName: (m['author_name'] ?? 'Organiser').toString(),
              rating: (m['rating'] as num? ?? 5).toInt(),
              comment: (m['comment'] ?? '').toString(),
              createdAtUtc: DateTime.tryParse(
                    (m['created_at'] ?? '').toString(),
                  ) ??
                  DateTime.now().toUtc(),
              eventType: m['event_type']?.toString(),
            );
          }).toList(growable: false);
          return VenueReviewsResult(
            items: parsed,
            hasMore: nextCursor != null && nextCursor.isNotEmpty,
            nextCursor: nextCursor,
          );
        }
      } catch (_) {
        return const VenueReviewsResult(items: [], hasMore: false);
      }
    }

    // Deterministic sample reviews aligned with FakeApi seeded venues.
    if (slug == 'main-auditorium') {
      return VenueReviewsResult(
        items: [
          VenueReviewItem(
            id: 'rev-1',
            authorName: 'Rotary Club of Kengeri',
            rating: 5,
            comment:
                'Acoustic clarity across all 1,000 seats was remarkable, and the stage crew handled the AV handover smoothly.',
            createdAtUtc: DateTime.utc(2026, 1, 18),
            eventType: 'Civic Conclave',
          ),
          VenueReviewItem(
            id: 'rev-2',
            authorName: 'Karnataka Engineering Forum',
            rating: 5,
            comment:
                'Twin green rooms and spacious VIP foyer made speaker coordination effortless.',
            createdAtUtc: DateTime.utc(2026, 1, 5),
            eventType: 'Symposium',
          ),
        ],
        hasMore: false,
      );
    }
    if (slug == 'sjbit-gallery') {
      return VenueReviewsResult(
        items: [
          VenueReviewItem(
            id: 'rev-3',
            authorName: 'IEEE Bangalore Section',
            rating: 5,
            comment:
                'Daylight along the colonnade showcased architectural boards cleanly without harsh glare.',
            createdAtUtc: DateTime.utc(2026, 1, 22),
            eventType: 'Exhibition',
          ),
        ],
        hasMore: false,
      );
    }
    return const VenueReviewsResult(items: [], hasMore: false);
  }

  Future<void> _writeCachedVenue(String slug, VenueDetailDto d) async {
    final encoded = jsonEncode(<String, dynamic>{
      'summary': <String, dynamic>{
        'id': d.summary.id,
        'slug': d.summary.slug,
        'name': d.summary.name,
        'category': d.summary.category,
        'campusLocation': d.summary.campusLocation,
        'capacity': d.summary.capacity,
        'hourlyRatePaise': d.summary.hourlyRatePaise,
        'halfDayRatePaise': d.summary.halfDayRatePaise,
        'fullDayRatePaise': d.summary.fullDayRatePaise,
        'bookingMode': d.summary.bookingMode.wireValue,
        'status': d.summary.status.wireValue,
        'rating': d.summary.rating,
        'reviewCount': d.summary.reviewCount,
        'availableOnSelectedDate': d.summary.availableOnSelectedDate,
        'tags': d.summary.tags,
        'coverMedia': _encodeMedia(d.summary.coverMedia),
      },
      'description': d.description,
      'rules': d.rules,
      'operatingHoursLabel': d.operatingHoursLabel,
      'cleaningFeePaise': d.cleaningFeePaise,
      'weekendSurchargePercent': d.weekendSurchargePercent,
      'needsPrincipalAlways': d.needsPrincipalAlways,
      'media': [for (final m in d.media) _encodeMedia(m)],
      'facilities': [
        for (final f in d.facilities)
          <String, dynamic>{'id': f.id, 'name': f.name, 'iconKey': f.iconKey},
      ],
      'addons': [
        for (final a in d.addons)
          <String, dynamic>{
            'id': a.id,
            'name': a.name,
            'description': a.description,
            'unit': a.unit.wireValue,
            'unitPricePaise': a.unitPricePaise,
            'maxQuantity': a.maxQuantity,
            'iconKey': a.iconKey,
            'imageUrl': a.imageUrl,
          },
      ],
    });
    await _prefs.setString('sjb_cached_venue_$slug', encoded);
  }

  Map<String, dynamic> _encodeMedia(VenueMediaDto m) => <String, dynamic>{
        'id': m.id,
        'kind': m.kind.wireValue,
        'thumbUrl': m.thumbUrl,
        'cardUrl': m.cardUrl,
        'heroUrl': m.heroUrl,
        'fullUrl': m.fullUrl,
        'blurhash': m.blurhash,
        'caption': m.caption,
        'sortOrder': m.sortOrder,
        'isCover': m.isCover,
      };

  VenueMediaDto _decodeMedia(Map<dynamic, dynamic> m) => VenueMediaDto(
        id: (m['id'] ?? 'media').toString(),
        kind: MediaKind.fromWire((m['kind'] ?? 'photo').toString()),
        thumbUrl: (m['thumbUrl'] ?? '').toString(),
        cardUrl: (m['cardUrl'] ?? '').toString(),
        heroUrl: (m['heroUrl'] ?? '').toString(),
        fullUrl: (m['fullUrl'] ?? '').toString(),
        blurhash:
            (m['blurhash'] ?? r'L57$o^~q00IU-;x[?bs:00?bM{of').toString(),
        caption: m['caption']?.toString(),
        sortOrder: (m['sortOrder'] as num? ?? 0).toInt(),
        isCover: m['isCover'] == true,
      );

  VenueDetailDto? _readCachedVenue(String slug) {
    final raw = _prefs.getString('sjb_cached_venue_$slug');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final s = decoded['summary'] as Map<String, dynamic>;
      return VenueDetailDto(
        summary: VenueSummaryDto(
          id: s['id'].toString(),
          slug: s['slug'].toString(),
          name: s['name'].toString(),
          category: s['category'].toString(),
          campusLocation: s['campusLocation'].toString(),
          capacity: (s['capacity'] as num).toInt(),
          hourlyRatePaise: (s['hourlyRatePaise'] as num).toInt(),
          halfDayRatePaise: (s['halfDayRatePaise'] as num).toInt(),
          fullDayRatePaise: (s['fullDayRatePaise'] as num).toInt(),
          bookingMode: BookingMode.fromWire(s['bookingMode'].toString()),
          status: VenueStatus.fromWire(s['status'].toString()),
          rating: (s['rating'] as num).toDouble(),
          reviewCount: (s['reviewCount'] as num).toInt(),
          availableOnSelectedDate: s['availableOnSelectedDate'] == true,
          tags: (s['tags'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
          coverMedia: _decodeMedia(s['coverMedia'] as Map),
        ),
        description: decoded['description'].toString(),
        rules: (decoded['rules'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        operatingHoursLabel: decoded['operatingHoursLabel'].toString(),
        cleaningFeePaise: (decoded['cleaningFeePaise'] as num).toInt(),
        weekendSurchargePercent:
            (decoded['weekendSurchargePercent'] as num).toInt(),
        needsPrincipalAlways: decoded['needsPrincipalAlways'] == true,
        media: (decoded['media'] as List? ?? const [])
            .whereType<Map<dynamic, dynamic>>()
            .map(_decodeMedia)
            .toList(),
        facilities: (decoded['facilities'] as List? ?? const [])
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (f) => FacilityDto(
                id: f['id'].toString(),
                name: f['name'].toString(),
                iconKey: f['iconKey'].toString(),
              ),
            )
            .toList(),
        addons: (decoded['addons'] as List? ?? const [])
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (a) => AddonDto(
                id: a['id'].toString(),
                name: a['name'].toString(),
                description: a['description'].toString(),
                unit: AddonUnit.fromWire(a['unit'].toString()),
                unitPricePaise: (a['unitPricePaise'] as num).toInt(),
                maxQuantity: (a['maxQuantity'] as num).toInt(),
                iconKey: a['iconKey'].toString(),
                imageUrl: a['imageUrl']?.toString(),
              ),
            )
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }
}
