import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/explore/data/explore_repository.dart';
import 'package:venue_booking_app/features/explore/domain/explore_models.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';

final exploreClockProvider = Provider<AppClock>((ref) => const SystemAppClock());

final exploreFilterProvider = StateProvider<ExploreFilterState>(
  (ref) => const ExploreFilterState(),
);

final exploreVisibleLimitProvider = StateProvider<int>(
  (ref) => ExploreRepository.pageLimit,
);

final exploreFeedProvider = FutureProvider<ExploreFeedResult>((ref) async {
  final filter = ref.watch(exploreFilterProvider);
  final limit = ref.watch(exploreVisibleLimitProvider);
  final repo = ref.watch(exploreRepositoryProvider);
  final res = await repo.fetchVenues(filter, visibleLimit: limit);
  return res.fold(
    ok: (result) => result,
    err: (failure) => throw failure,
  );
});

/// Unfiltered list of active venues used to keep category cover thumbnails
/// populated regardless of active category filters or search queries.
final exploreAllActiveVenuesProvider =
    FutureProvider<List<VenueSummaryDto>>((ref) {
  return ref.watch(exploreRepositoryProvider).fetchAllActiveVenues();
});

/// Maps `kExploreCategories` keys to live uploaded cover URLs resolved from
/// [exploreAllActiveVenuesProvider] and synced with [appEnvProvider].
final exploreCategoryCoverUrlsProvider = Provider<Map<String, String>>((ref) {
  final env = ref.watch(appEnvProvider);
  final venues = ref.watch(exploreAllActiveVenuesProvider).valueOrNull ??
      const <VenueSummaryDto>[];
  return resolveCategoryCoverUrls(
    venues: venues,
    useFakeApi: env.useFakeApi,
    originBaseUrl: env.originBaseUrl,
  );
});

final exploreFavouritesProvider =
    NotifierProvider<ExploreFavouritesNotifier, Set<String>>(
  ExploreFavouritesNotifier.new,
);

class ExploreFavouritesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    return ref.watch(exploreRepositoryProvider).readFavourites();
  }

  Future<void> toggle(String venueId) async {
    final nextOptimistic = Set<String>.from(state);
    if (nextOptimistic.contains(venueId)) {
      nextOptimistic.remove(venueId);
    } else {
      nextOptimistic.add(venueId);
    }
    state = nextOptimistic;

    final isSignedIn = ref.read(authControllerProvider).isSignedIn;
    final persisted = await ref
        .read(exploreRepositoryProvider)
        .toggleFavourite(venueId, isSignedIn: isSignedIn);
    state = persisted;
  }
}

final recentSearchesProvider =
    NotifierProvider<RecentSearchesNotifier, List<String>>(
  RecentSearchesNotifier.new,
);

class RecentSearchesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() =>
      ref.watch(exploreRepositoryProvider).readRecentSearches();

  Future<void> add(String query) async {
    state = await ref.read(exploreRepositoryProvider).saveRecentSearch(query);
  }

  Future<void> remove(String query) async {
    state = await ref.read(exploreRepositoryProvider).removeRecentSearch(query);
  }
}

final dismissedBannersProvider =
    NotifierProvider<DismissedBannersNotifier, Set<String>>(
  DismissedBannersNotifier.new,
);

class DismissedBannersNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      ref.watch(exploreRepositoryProvider).readDismissedBanners();

  Future<void> dismiss(String id) async {
    state = await ref.read(exploreRepositoryProvider).dismissBanner(id);
  }
}

final exploreBannersProvider = FutureProvider<List<ExploreCmsBanner>>((ref) {
  return ref.watch(exploreRepositoryProvider).fetchBanners();
});

final upcomingBookingProvider = FutureProvider<BookingSummaryDto?>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isSignedIn) return null;
  return ref.watch(exploreRepositoryProvider).fetchNextUpcomingBooking();
});

final unreadNotificationCountProvider = FutureProvider<int>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isSignedIn) return 0;
  final useFake = ref.watch(appEnvProvider).useFakeApi;
  final notifState = ref.watch(notificationsControllerProvider);
  if (useFake) {
    if (!notifState.isLoading || notifState.items.isNotEmpty) {
      return notifState.unreadCount;
    }
    return ref.watch(exploreRepositoryProvider).fetchUnreadNotificationCount();
  }
  return ref.watch(exploreRepositoryProvider).fetchUnreadNotificationCount();
});
