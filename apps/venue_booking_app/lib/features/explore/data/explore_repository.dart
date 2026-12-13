import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/explore/domain/explore_models.dart';
import 'package:venue_booking_app/features/notifications/data/notifications_service.dart';

final exploreRepositoryProvider = Provider<ExploreRepository>((ref) {
  return ExploreRepository(
    venuesRepo: ref.watch(venuesRepositoryProvider),
    bookingsRepo: ref.watch(bookingsRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    env: ref.watch(appEnvProvider),
    ref: ref,
  );
});

class ExploreRepository {
  ExploreRepository({
    required VenuesRepository venuesRepo,
    required BookingsRepository bookingsRepo,
    required SharedPreferences prefs,
    required AppEnv env,
    required Ref ref,
  })  : _venuesRepo = venuesRepo,
        _bookingsRepo = bookingsRepo,
        _prefs = prefs,
        _env = env,
        _ref = ref;

  static const String _cacheKey = 'sjb_cached_venues_v1';
  static const String _favouritesKey = 'sjb_favourite_venue_ids';
  static const String _recentSearchesKey = 'sjb_recent_searches';
  static const String _dismissedBannersKey = 'sjb_dismissed_banners';
  static const int pageLimit = 12;

  final VenuesRepository _venuesRepo;
  final BookingsRepository _bookingsRepo;
  final SharedPreferences _prefs;
  final AppEnv _env;
  final Ref _ref;

  Future<Result<ExploreFeedResult, AppFailure>> fetchVenues(
    ExploreFilterState filter, {
    int visibleLimit = pageLimit,
  }) async {
    final res = await _venuesRepo.listVenues(
      query: filter.query.trim().isEmpty ? null : filter.query.trim(),
      category: filter.category == 'all' ? null : filter.category,
      minCapacity: filter.minCapacity,
      date: filter.selectedDate,
      instantOnly: filter.instantOnly,
    );

    if (res.isErr) {
      final failure = res.errorOrNull!;
      if (failure is NetworkFailure || failure is OfflineFailure) {
        final cached = _readCachedVenues();
        if (cached.isNotEmpty) {
          final refined = _applyClientRefinements(cached, filter);
          final sliced = refined.take(visibleLimit).toList(growable: false);
          return Result.ok(
            ExploreFeedResult(
              venues: sliced,
              totalCount: refined.length,
              hasMore: refined.length > sliced.length,
              fromOfflineCache: true,
            ),
          );
        }
      }
      return Result.err(failure);
    }

    final rawItems = res.getOrNull!.items;
    if (!filter.hasAnyFilter && rawItems.isNotEmpty) {
      await _writeCachedVenues(rawItems);
    }

    var refined = _applyClientRefinements(rawItems, filter);
    // Also support rich matching against campusLocation & tags when query is set
    if (filter.query.trim().isNotEmpty) {
      final allRes = await _venuesRepo.listVenues(
        category: filter.category == 'all' ? null : filter.category,
        minCapacity: filter.minCapacity,
        date: filter.selectedDate,
        instantOnly: filter.instantOnly,
      );
      if (allRes.isOk) {
        final q = filter.query.trim().toLowerCase();
        final extended = allRes.getOrNull!.items.where((v) {
          return v.name.toLowerCase().contains(q) ||
              v.category.toLowerCase().contains(q) ||
              v.campusLocation.toLowerCase().contains(q) ||
              v.tags.any((tag) => tag.toLowerCase().contains(q));
        }).toList();
        refined = _applyClientRefinements(extended, filter);
      }
    }

    // Apply facility matching via detail lookup when facility filters are active
    if (filter.facilityKeys.isNotEmpty) {
      final matching = <VenueSummaryDto>[];
      for (final summary in refined) {
        final detailRes = await _venuesRepo.getVenueBySlug(summary.slug);
        final detail = detailRes.getOrNull;
        if (detail == null) continue;
        final iconKeys = detail.facilities.map((f) => f.iconKey).toSet();
        if (filter.facilityKeys.every(iconKeys.contains)) {
          matching.add(summary);
        }
      }
      refined = matching;
    }

    final sliced = refined.take(visibleLimit).toList(growable: false);
    return Result.ok(
      ExploreFeedResult(
        venues: sliced,
        totalCount: refined.length,
        hasMore: refined.length > sliced.length,
      ),
    );
  }

  /// Fetches the unfiltered list of active venues for persistent Explore UI
  /// elements such as category cover thumbnails, falling back to cached venues
  /// when offline or experiencing transient network failures.
  Future<List<VenueSummaryDto>> fetchAllActiveVenues() async {
    final res = await _venuesRepo.listVenues();
    if (res.isOk) {
      final rawItems = res.getOrNull!.items;
      if (rawItems.isNotEmpty) {
        await _writeCachedVenues(rawItems);
      }
      return rawItems
          .where((v) => v.status == VenueStatus.active)
          .toList(growable: false);
    }
    final failure = res.errorOrNull!;
    if (failure is NetworkFailure || failure is OfflineFailure) {
      return _readCachedVenues()
          .where((v) => v.status == VenueStatus.active)
          .toList(growable: false);
    }
    throw failure;
  }

  List<VenueSummaryDto> _applyClientRefinements(
    List<VenueSummaryDto> source,
    ExploreFilterState filter,
  ) {
    final targetCat = normalizeExploreCategoryKey(filter.category);
    final items = source.where((v) {
      if (targetCat != 'all' && targetCat.isNotEmpty) {
        final venueCat = normalizeExploreCategoryKey(v.category);
        if (venueCat != targetCat) {
          return false;
        }
      }
      if (filter.minCapacity != null && v.capacity < filter.minCapacity!) {
        return false;
      }
      if (filter.instantOnly && v.bookingMode != BookingMode.instant) {
        return false;
      }
      if (filter.minHourlyPaise != null &&
          v.hourlyRatePaise < filter.minHourlyPaise!) {
        return false;
      }
      if (filter.maxHourlyPaise != null &&
          v.hourlyRatePaise > filter.maxHourlyPaise!) {
        return false;
      }
      if (filter.selectedDate != null) {
        if (filter.selectedDate!.weekday == DateTime.sunday) {
          return false;
        }
        if (!v.availableOnSelectedDate) {
          return false;
        }
      }
      if (filter.pricingMode == ExplorePricingFilter.hourly &&
          v.hourlyRatePaise <= 0) {
        return false;
      }
      if (filter.pricingMode == ExplorePricingFilter.daily &&
          v.fullDayRatePaise <= 0) {
        return false;
      }
      return true;
    }).toList();

    switch (filter.sort) {
      case ExploreSortOption.recommended:
        break;
      case ExploreSortOption.priceAsc:
        items.sort((a, b) => a.hourlyRatePaise.compareTo(b.hourlyRatePaise));
      case ExploreSortOption.priceDesc:
        items.sort((a, b) => b.hourlyRatePaise.compareTo(a.hourlyRatePaise));
      case ExploreSortOption.capacityDesc:
        items.sort((a, b) => b.capacity.compareTo(a.capacity));
      case ExploreSortOption.ratingDesc:
        items.sort((a, b) => b.rating.compareTo(a.rating));
    }

    return items;
  }

  Future<BookingSummaryDto?> fetchNextUpcomingBooking() async {
    final res = await _bookingsRepo.listMyBookings(
      status: BookingStatus.confirmed,
    );
    final items = res.getOrNull?.items ?? const <BookingSummaryDto>[];
    if (items.isEmpty) return null;
    final sorted = List<BookingSummaryDto>.from(items)
      ..sort((a, b) => a.startsAtUtc.compareTo(b.startsAtUtc));
    return sorted.first;
  }

  Future<List<ExploreCmsBanner>> fetchBanners() async {
    if (_env.useFakeApi) {
      return const [];
    }
    try {
      final dio = _ref.read(dioProvider);
      final res = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/content/banners'),
      );
      final content = res.data?['content'];
      final rawItems = content is Map
          ? (content['items'] ?? content['banners'])
          : null;
      if (rawItems is! List) return const [];

      final parsed = rawItems
          .whereType<Map<dynamic, dynamic>>()
          .where((m) => m['active'] != false)
          .toList()
        ..sort(
          (a, b) => ((a['order'] as num?) ?? 0).compareTo(
            (b['order'] as num?) ?? 0,
          ),
        );

      return parsed
          .map((m) {
            final linkSlug = m['link_slug']?.toString().trim();
            final rawRoute = m['action_route']?.toString().trim();
            final actionRoute = (rawRoute != null && rawRoute.isNotEmpty)
                ? rawRoute
                : ((linkSlug != null && linkSlug.isNotEmpty)
                    ? '/venues/$linkSlug'
                    : null);
            final rawLabel = m['action_label']?.toString().trim();
            final actionLabel = (rawLabel != null && rawLabel.isNotEmpty)
                ? rawLabel
                : (actionRoute != null ? 'View venue' : null);
            return ExploreCmsBanner(
              id: (m['id'] ?? 'banner').toString(),
              title: (m['title'] ?? '').toString().trim(),
              body: (m['subtitle'] ?? m['body'] ?? '').toString().trim(),
              actionLabel: actionLabel,
              actionRoute: actionRoute,
            );
          })
          .where((b) => b.title.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<int> fetchUnreadNotificationCount() async {
    if (!_env.useFakeApi) {
      try {
        final dio = _ref.read(dioProvider);
        final res = await dio.get<Map<String, dynamic>>(
          resolveV1Path(dio.options.baseUrl, '/me/notifications/unread-count'),
        );
        final count = res.data?['unread_count'];
        if (count is num) return count.toInt();
        if (count is String) return int.tryParse(count) ?? 0;
        return 0;
      } catch (_) {
        return 0;
      }
    }
    return _ref.read(notificationsServiceProvider).fetchUnreadCount();
  }

  Set<String> readFavourites() {
    final list = _prefs.getStringList(_favouritesKey) ?? const <String>[];
    return list.toSet();
  }

  Future<Set<String>> toggleFavourite(
    String venueId, {
    required bool isSignedIn,
  }) async {
    final current = readFavourites();
    final adding = !current.contains(venueId);
    if (adding) {
      current.add(venueId);
    } else {
      current.remove(venueId);
    }
    await _prefs.setStringList(_favouritesKey, current.toList(growable: false));

    if (!_env.useFakeApi && isSignedIn) {
      try {
        final dio = _ref.read(dioProvider);
        final path = resolveV1Path(
          dio.options.baseUrl,
          '/me/favourites/${Uri.encodeComponent(venueId)}',
        );
        if (adding) {
          await dio.post<Map<String, dynamic>>(path);
        } else {
          await dio.delete<Map<String, dynamic>>(path);
        }
      } catch (_) {
        // Keep optimistic local toggle cleanly.
      }
    }
    return current;
  }

  List<String> readRecentSearches() {
    return _prefs.getStringList(_recentSearchesKey) ?? const <String>[];
  }

  Future<List<String>> saveRecentSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return readRecentSearches();
    final updated = [
      trimmed,
      ...readRecentSearches().where(
        (q) => q.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(6).toList(growable: false);
    await _prefs.setStringList(_recentSearchesKey, updated);
    return updated;
  }

  Future<List<String>> removeRecentSearch(String query) async {
    final updated = readRecentSearches()
        .where((q) => q != query)
        .toList(growable: false);
    await _prefs.setStringList(_recentSearchesKey, updated);
    return updated;
  }

  Set<String> readDismissedBanners() {
    return (_prefs.getStringList(_dismissedBannersKey) ?? const <String>[])
        .toSet();
  }

  Future<Set<String>> dismissBanner(String bannerId) async {
    final current = readDismissedBanners()..add(bannerId);
    await _prefs.setStringList(
      _dismissedBannersKey,
      current.toList(growable: false),
    );
    return current;
  }

  Future<void> _writeCachedVenues(List<VenueSummaryDto> venues) async {
    final encoded = jsonEncode([
      for (final v in venues)
        <String, dynamic>{
          'id': v.id,
          'slug': v.slug,
          'name': v.name,
          'category': v.category,
          'campusLocation': v.campusLocation,
          'capacity': v.capacity,
          'hourlyRatePaise': v.hourlyRatePaise,
          'halfDayRatePaise': v.halfDayRatePaise,
          'fullDayRatePaise': v.fullDayRatePaise,
          'bookingMode': v.bookingMode.wireValue,
          'status': v.status.wireValue,
          'rating': v.rating,
          'reviewCount': v.reviewCount,
          'availableOnSelectedDate': v.availableOnSelectedDate,
          'tags': v.tags,
          'coverMedia': <String, dynamic>{
            'id': v.coverMedia.id,
            'thumbUrl': v.coverMedia.thumbUrl,
            'cardUrl': v.coverMedia.cardUrl,
            'heroUrl': v.coverMedia.heroUrl,
            'fullUrl': v.coverMedia.fullUrl,
            'blurhash': v.coverMedia.blurhash,
            'caption': v.coverMedia.caption,
          },
        },
    ]);
    await _prefs.setString(_cacheKey, encoded);
  }

  List<VenueSummaryDto> _readCachedVenues() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.whereType<Map<dynamic, dynamic>>().map((m) {
        final media = (m['coverMedia'] as Map?) ?? const {};
        return VenueSummaryDto(
          id: m['id'].toString(),
          slug: m['slug'].toString(),
          name: m['name'].toString(),
          category: m['category'].toString(),
          campusLocation: m['campusLocation'].toString(),
          capacity: (m['capacity'] as num).toInt(),
          hourlyRatePaise: (m['hourlyRatePaise'] as num).toInt(),
          halfDayRatePaise: (m['halfDayRatePaise'] as num).toInt(),
          fullDayRatePaise: (m['fullDayRatePaise'] as num).toInt(),
          bookingMode: BookingMode.fromWire(m['bookingMode'].toString()),
          status: VenueStatus.fromWire(m['status'].toString()),
          rating: (m['rating'] as num).toDouble(),
          reviewCount: (m['reviewCount'] as num).toInt(),
          availableOnSelectedDate: m['availableOnSelectedDate'] == true,
          tags: (m['tags'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
          coverMedia: VenueMediaDto(
            id: (media['id'] ?? 'cached').toString(),
            kind: MediaKind.photo,
            thumbUrl: (media['thumbUrl'] ?? '').toString(),
            cardUrl: (media['cardUrl'] ?? '').toString(),
            heroUrl: (media['heroUrl'] ?? '').toString(),
            fullUrl: (media['fullUrl'] ?? '').toString(),
            blurhash: (media['blurhash'] ?? r'L57$o^~q00IU-;x[?bs:00?bM{of')
                .toString(),
            caption: media['caption']?.toString(),
            isCover: true,
          ),
        );
      }).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }
}
