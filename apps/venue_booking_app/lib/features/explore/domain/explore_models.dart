import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

enum ExplorePricingFilter {
  all('all', 'Any rate'),
  hourly('hourly', 'Hourly'),
  daily('daily', 'Full day');

  const ExplorePricingFilter(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static ExplorePricingFilter fromWire(String? raw) => values.firstWhere(
        (e) => e.wireValue == raw,
        orElse: () => ExplorePricingFilter.all,
      );
}

enum ExploreSortOption {
  recommended('recommended', 'Recommended'),
  priceAsc('price_asc', 'Price: low to high'),
  priceDesc('price_desc', 'Price: high to low'),
  capacityDesc('capacity_desc', 'Largest capacity'),
  ratingDesc('rating_desc', 'Highest rated');

  const ExploreSortOption(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static ExploreSortOption fromWire(String? raw) => values.firstWhere(
        (e) => e.wireValue == raw,
        orElse: () => ExploreSortOption.recommended,
      );
}

@immutable
class ExploreCategoryItem {
  const ExploreCategoryItem({
    required this.key,
    required this.label,
    required this.icon,
    this.assetPath,
  });

  final String key;
  final String label;
  final AppIcons icon;
  final String? assetPath;
}

const List<ExploreCategoryItem> kExploreCategories = [
  ExploreCategoryItem(
    key: 'all',
    label: 'All venues',
    icon: AppIcons.building,
  ),
  ExploreCategoryItem(
    key: 'Auditorium',
    label: 'Auditorium',
    icon: AppIcons.auditorium,
    assetPath: 'assets/categories/auditorium@card.webp',
  ),
  ExploreCategoryItem(
    key: 'Seminar hall',
    label: 'Seminar hall',
    icon: AppIcons.seminarHall,
    assetPath: 'assets/categories/seminar_hall@card.webp',
  ),
  ExploreCategoryItem(
    key: 'Gallery',
    label: 'Gallery',
    icon: AppIcons.gallery,
    assetPath: 'assets/categories/gallery@card.webp',
  ),
  ExploreCategoryItem(
    key: 'Sports',
    label: 'Sports',
    icon: AppIcons.sports,
    assetPath: 'assets/categories/sports@card.webp',
  ),
  ExploreCategoryItem(
    key: 'Conference',
    label: 'Conference',
    icon: AppIcons.conference,
    assetPath: 'assets/categories/conference@card.webp',
  ),
  ExploreCategoryItem(
    key: 'Outdoor',
    label: 'Outdoor',
    icon: AppIcons.outdoor,
    assetPath: 'assets/categories/outdoor@card.webp',
  ),
];

/// Normalizes Explore category keys across backend and UI formats
/// (e.g. `'Seminar hall'` <-> `'seminar_hall'`, `'boardroom'` -> `'conference'`).
String normalizeExploreCategoryKey(String raw) {
  final normalized = raw
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(RegExp(r'\s+'), '_');
  return switch (normalized) {
    'seminar' || 'seminar_halls' => 'seminar_hall',
    'boardroom' => 'conference',
    _ => normalized,
  };
}

/// Resolves the live uploaded cover photo URL for [categoryKey] from active
/// [venues], returning `null` when [useFakeApi] is `true` or no active venue
/// in that category has a real uploaded cover photo.
///
/// Category keys are normalized via [normalizeExploreCategoryKey]. For `'all'`
/// (`"All venues"`), picks the top/featured active venue that has a live
/// uploaded cover photo.
String? resolveCategoryCoverUrl({
  required String categoryKey,
  required List<VenueSummaryDto> venues,
  bool useFakeApi = false,
  String? originBaseUrl,
}) {
  if (useFakeApi) return null;
  final targetKey = normalizeExploreCategoryKey(categoryKey);
  if (targetKey.isEmpty) return null;

  for (final venue in venues) {
    if (venue.status != VenueStatus.active) continue;
    if (targetKey != 'all' &&
        normalizeExploreCategoryKey(venue.category) != targetKey) {
      continue;
    }
    final url = VenueMediaResolver.resolveUploadedCoverUrl(
      venue.coverMedia,
      useFakeApi: useFakeApi,
      originBaseUrl: originBaseUrl,
    );
    if (url != null) return url;
  }
  return null;
}

/// Resolves live uploaded cover photo URLs keyed by [ExploreCategoryItem.key]
/// for each category in [categories] (defaulting to [kExploreCategories]).
Map<String, String> resolveCategoryCoverUrls({
  required List<VenueSummaryDto> venues,
  List<ExploreCategoryItem> categories = kExploreCategories,
  bool useFakeApi = false,
  String? originBaseUrl,
}) {
  if (useFakeApi || venues.isEmpty) return const {};
  final resolved = <String, String>{};
  for (final category in categories) {
    final url = resolveCategoryCoverUrl(
      categoryKey: category.key,
      venues: venues,
      useFakeApi: useFakeApi,
      originBaseUrl: originBaseUrl,
    );
    if (url != null) {
      resolved[category.key] = url;
    }
  }
  return Map<String, String>.unmodifiable(resolved);
}

@immutable
class ExploreFacilityFilterItem {
  const ExploreFacilityFilterItem({
    required this.key,
    required this.label,
    required this.icon,
  });

  final String key;
  final String label;
  final AppIcons icon;
}

const List<ExploreFacilityFilterItem> kExploreFacilityFilters = [
  ExploreFacilityFilterItem(
    key: 'air_conditioning',
    label: 'Air conditioning',
    icon: AppIcons.airConditioning,
  ),
  ExploreFacilityFilterItem(
    key: 'stage',
    label: 'Stage',
    icon: AppIcons.stage,
  ),
  ExploreFacilityFilterItem(
    key: 'speakers',
    label: 'Acoustic sound',
    icon: AppIcons.speakers,
  ),
  ExploreFacilityFilterItem(
    key: 'green_room',
    label: 'Green room',
    icon: AppIcons.greenRoom,
  ),
  ExploreFacilityFilterItem(
    key: 'wheelchair_access',
    label: 'Step-free access',
    icon: AppIcons.wheelchairAccess,
  ),
  ExploreFacilityFilterItem(
    key: 'power_backup',
    label: 'Power backup',
    icon: AppIcons.powerBackup,
  ),
];

@immutable
class ExploreFilterState {
  const ExploreFilterState({
    this.query = '',
    this.category = 'all',
    this.minCapacity,
    this.selectedDate,
    this.pricingMode = ExplorePricingFilter.all,
    this.facilityKeys = const [],
    this.minHourlyPaise,
    this.maxHourlyPaise,
    this.instantOnly = false,
    this.sort = ExploreSortOption.recommended,
  });

  factory ExploreFilterState.fromQueryParams(Map<String, String> params) {
    final rawDate = params['date'];
    DateTime? parsedDate;
    if (rawDate != null && rawDate.isNotEmpty) {
      parsedDate = DateTime.tryParse(rawDate);
    }
    final rawFacilities = params['facilities'];
    final facilities = rawFacilities == null || rawFacilities.isEmpty
        ? const <String>[]
        : rawFacilities
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();

    return ExploreFilterState(
      query: params['q'] ?? '',
      category: (params['category'] ?? '').isEmpty ? 'all' : params['category']!,
      minCapacity: int.tryParse(params['capacity'] ?? ''),
      selectedDate: parsedDate,
      pricingMode: ExplorePricingFilter.fromWire(params['pricing']),
      facilityKeys: facilities,
      minHourlyPaise: int.tryParse(params['min_price'] ?? ''),
      maxHourlyPaise: int.tryParse(params['max_price'] ?? ''),
      instantOnly: params['instant'] == '1' || params['instant'] == 'true',
      sort: ExploreSortOption.fromWire(params['sort']),
    );
  }

  final String query;
  final String category;
  final int? minCapacity;
  final DateTime? selectedDate;
  final ExplorePricingFilter pricingMode;
  final List<String> facilityKeys;
  final int? minHourlyPaise;
  final int? maxHourlyPaise;
  final bool instantOnly;
  final ExploreSortOption sort;

  static const int minSliderHourlyPaise = 50000;
  static const int maxSliderHourlyPaise = 800000;

  bool get hasNonSearchFilters =>
      category != 'all' ||
      minCapacity != null ||
      selectedDate != null ||
      pricingMode != ExplorePricingFilter.all ||
      facilityKeys.isNotEmpty ||
      minHourlyPaise != null ||
      maxHourlyPaise != null ||
      instantOnly ||
      sort != ExploreSortOption.recommended;

  bool get hasAnyFilter => query.trim().isNotEmpty || hasNonSearchFilters;

  int get activeBadgeCount {
    var count = 0;
    if (minCapacity != null && minCapacity! > 0) count++;
    if (selectedDate != null) count++;
    if (pricingMode != ExplorePricingFilter.all) count++;
    if (facilityKeys.isNotEmpty) count++;
    if (minHourlyPaise != null || maxHourlyPaise != null) count++;
    if (instantOnly) count++;
    if (sort != ExploreSortOption.recommended) count++;
    return count;
  }

  Map<String, String> toQueryParams() {
    final map = <String, String>{};
    if (query.trim().isNotEmpty) map['q'] = query.trim();
    if (category != 'all') map['category'] = category;
    if (minCapacity != null && minCapacity! > 0) {
      map['capacity'] = minCapacity.toString();
    }
    if (selectedDate != null) {
      final d = selectedDate!;
      map['date'] =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    if (pricingMode != ExplorePricingFilter.all) {
      map['pricing'] = pricingMode.wireValue;
    }
    if (facilityKeys.isNotEmpty) {
      map['facilities'] = facilityKeys.join(',');
    }
    if (minHourlyPaise != null) map['min_price'] = minHourlyPaise.toString();
    if (maxHourlyPaise != null) map['max_price'] = maxHourlyPaise.toString();
    if (instantOnly) map['instant'] = '1';
    if (sort != ExploreSortOption.recommended) map['sort'] = sort.wireValue;
    return map;
  }

  ExploreFilterState copyWith({
    String? query,
    String? category,
    int? minCapacity,
    bool clearCapacity = false,
    DateTime? selectedDate,
    bool clearDate = false,
    ExplorePricingFilter? pricingMode,
    List<String>? facilityKeys,
    int? minHourlyPaise,
    int? maxHourlyPaise,
    bool clearPriceRange = false,
    bool? instantOnly,
    ExploreSortOption? sort,
  }) {
    return ExploreFilterState(
      query: query ?? this.query,
      category: category ?? this.category,
      minCapacity: clearCapacity ? null : (minCapacity ?? this.minCapacity),
      selectedDate: clearDate ? null : (selectedDate ?? this.selectedDate),
      pricingMode: pricingMode ?? this.pricingMode,
      facilityKeys: facilityKeys ?? this.facilityKeys,
      minHourlyPaise:
          clearPriceRange ? null : (minHourlyPaise ?? this.minHourlyPaise),
      maxHourlyPaise:
          clearPriceRange ? null : (maxHourlyPaise ?? this.maxHourlyPaise),
      instantOnly: instantOnly ?? this.instantOnly,
      sort: sort ?? this.sort,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExploreFilterState &&
          other.query == query &&
          other.category == category &&
          other.minCapacity == minCapacity &&
          other.selectedDate == selectedDate &&
          other.pricingMode == pricingMode &&
          listEquals(other.facilityKeys, facilityKeys) &&
          other.minHourlyPaise == minHourlyPaise &&
          other.maxHourlyPaise == maxHourlyPaise &&
          other.instantOnly == instantOnly &&
          other.sort == sort);

  @override
  int get hashCode => Object.hash(
        query,
        category,
        minCapacity,
        selectedDate,
        pricingMode,
        Object.hashAll(facilityKeys),
        minHourlyPaise,
        maxHourlyPaise,
        instantOnly,
        sort,
      );
}

@immutable
class ExploreCmsBanner {
  const ExploreCmsBanner({
    required this.id,
    required this.title,
    required this.body,
    this.actionLabel,
    this.actionRoute,
  });

  final String id;
  final String title;
  final String body;
  final String? actionLabel;
  final String? actionRoute;
}

@immutable
class ExploreFeedResult {
  const ExploreFeedResult({
    required this.venues,
    required this.totalCount,
    required this.hasMore,
    this.fromOfflineCache = false,
  });

  final List<VenueSummaryDto> venues;
  final int totalCount;
  final bool hasMore;
  final bool fromOfflineCache;
}

/// Computes time-of-day greeting in IST ("Good morning, Meera" or "Welcome").
String buildExploreGreeting({
  required String? userName,
  required DateTime nowUtc,
}) {
  final istHour = toIstWallClock(nowUtc).hour;
  final prefix = istHour < 12
      ? 'Good morning'
      : (istHour < 17 ? 'Good afternoon' : 'Good evening');
  final firstName = userName?.trim().split(RegExp(r'\s+')).firstOrNull ?? '';
  if (firstName.isEmpty) {
    return '$prefix, guest';
  }
  return '$prefix, $firstName';
}
