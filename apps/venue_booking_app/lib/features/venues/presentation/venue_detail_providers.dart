import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/venues/data/venue_detail_repository.dart';
import 'package:venue_booking_app/features/venues/domain/venue_detail_models.dart';

final venueDetailClockProvider = Provider<AppClock>((ref) => const SystemAppClock());

final venueDetailProvider = FutureProvider.family<VenueDetailBundle, String>(
  (ref, slug) async {
    final res =
        await ref.watch(venueDetailRepositoryProvider).fetchVenueDetail(slug);
    return res.fold(
      ok: (bundle) => bundle,
      err: (failure) => throw failure,
    );
  },
);

final venueAvailabilityProvider =
    FutureProvider.family<List<DayAvailabilityDto>, String>(
  (ref, venueId) async {
    final clock = ref.watch(venueDetailClockProvider);
    final nowIst = toIstWallClock(clock.nowUtc());
    final fromUtc = DateTime.utc(nowIst.year, nowIst.month, nowIst.day);
    final toUtc = fromUtc.add(const Duration(days: 30));
    final res = await ref.watch(venueDetailRepositoryProvider).fetchAvailability(
          venueId: venueId,
          fromUtc: fromUtc,
          toUtc: toUtc,
        );
    return res.fold(
      ok: (days) => days,
      err: (failure) => throw failure,
    );
  },
);

final venueSelectionProvider = StateNotifierProvider.family<
    VenueSelectionNotifier, VenueSelectionState, String>(
  (ref, slug) => VenueSelectionNotifier(
    clock: ref.watch(venueDetailClockProvider),
  ),
);

class VenueSelectionNotifier extends StateNotifier<VenueSelectionState> {
  VenueSelectionNotifier({AppClock clock = const SystemAppClock()})
      : super(_defaultSelection(clock));

  static VenueSelectionState _defaultSelection(AppClock clock) {
    final nowIst = toIstWallClock(clock.nowUtc());
    var candidate = DateTime(nowIst.year, nowIst.month, nowIst.day)
        .add(const Duration(days: 2));
    if (candidate.weekday == DateTime.sunday) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return VenueSelectionState(
      selectedDate: candidate,
      startHour: 9,
      endHour: 15,
    );
  }

  void applyInitialParams({
    String? dateParam,
    String? addonsParam,
  }) {
    var next = state;
    if (dateParam != null && dateParam.isNotEmpty) {
      final parsed = DateTime.tryParse(dateParam);
      if (parsed != null) {
        next = next.copyWith(selectedDate: parsed);
      }
    }
    if (addonsParam != null && addonsParam.isNotEmpty) {
      final nextAddons = Map<String, int>.from(next.addonQuantities);
      for (final pair in addonsParam.split(',')) {
        final parts = pair.split(':');
        if (parts.length == 2) {
          final qty = int.tryParse(parts[1]) ?? 0;
          if (qty > 0) nextAddons[parts[0]] = qty;
        }
      }
      next = next.copyWith(addonQuantities: nextAddons);
    }
    state = next;
  }

  void setDate(DateTime date) {
    state = state.copyWith(
      selectedDate: DateTime(date.year, date.month, date.day),
    );
  }

  void setTimeRange(double startHour, double endHour) {
    state = state.copyWith(startHour: startHour, endHour: endHour);
  }

  void setAddonQuantity(String addonId, int quantity) {
    final next = Map<String, int>.from(state.addonQuantities);
    if (quantity <= 0) {
      next.remove(addonId);
    } else {
      next[addonId] = quantity;
    }
    state = state.copyWith(addonQuantities: next);
  }
}

final venueLiveQuoteProvider = FutureProvider.family<PriceQuoteDto,
    ({String slug, String venueId})>((ref, args) async {
  final selection = ref.watch(venueSelectionProvider(args.slug));
  final res = await ref.watch(venueDetailRepositoryProvider).fetchQuote(
        venueId: args.venueId,
        selection: selection,
      );
  return res.fold(
    ok: (quote) => quote,
    err: (failure) => throw failure,
  );
});

final venueReviewsProvider = FutureProvider.family<VenueReviewsResult, String>(
  (ref, slug) async {
    return ref.watch(venueDetailRepositoryProvider).fetchReviews(slug: slug);
  },
);
