import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/bookings/data/booking_local_overlay.dart';
import 'package:venue_booking_app/features/bookings/data/renter_bookings_service.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';

@immutable
class BookingsListState {
  const BookingsListState({
    this.items = const <BookingSummaryDto>[],
    this.selectedTab = BookingTab.upcoming,
    this.viewMode = BookingViewMode.list,
    this.selectedCalendarDay,
    this.pageLimit = 10,
    this.isLoading = false,
    this.isOffline = false,
    this.error,
  });

  final List<BookingSummaryDto> items;
  final BookingTab selectedTab;
  final BookingViewMode viewMode;
  final DateTime? selectedCalendarDay;
  final int pageLimit;
  final bool isLoading;
  final bool isOffline;
  final AppFailure? error;

  List<BookingSummaryDto> get filteredItems =>
      items.where((b) => selectedTab.matches(b.status)).toList();

  List<BookingSummaryDto> get pagedItems =>
      filteredItems.take(pageLimit).toList();

  bool get hasMore => filteredItems.length > pageLimit;

  BookingSummaryDto? get nextUpcomingEvent {
    final now = DateTime.now().toUtc();
    final upcoming = items
        .where(
          (b) =>
              (b.status == BookingStatus.confirmed ||
                  b.status == BookingStatus.approved) &&
              b.endsAtUtc.isAfter(now),
        )
        .toList()
      ..sort((a, b) => a.startsAtUtc.compareTo(b.startsAtUtc));
    return upcoming.firstOrNull;
  }

  BookingsListState copyWith({
    List<BookingSummaryDto>? items,
    BookingTab? selectedTab,
    BookingViewMode? viewMode,
    DateTime? selectedCalendarDay,
    int? pageLimit,
    bool? isLoading,
    bool? isOffline,
    AppFailure? error,
    bool clearError = false,
  }) {
    return BookingsListState(
      items: items ?? this.items,
      selectedTab: selectedTab ?? this.selectedTab,
      viewMode: viewMode ?? this.viewMode,
      selectedCalendarDay: selectedCalendarDay ?? this.selectedCalendarDay,
      pageLimit: pageLimit ?? this.pageLimit,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final bookingsListControllerProvider =
    NotifierProvider<BookingsListController, BookingsListState>(
  BookingsListController.new,
);

class BookingsListController extends Notifier<BookingsListState> {
  RenterBookingsService get _service => ref.read(renterBookingsServiceProvider);

  @override
  BookingsListState build() {
    ref.listen<BookingLocalOverlayState>(
      bookingLocalOverlayProvider,
      (_, next) {
        if (state.items.isEmpty) return;
        state = state.copyWith(
          items: state.items
              .map((b) => next.cachedById[b.id]?.summary ?? b)
              .toList(),
        );
      },
    );
    Future.microtask(refresh);
    return const BookingsListState(isLoading: true);
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    await _fetchBookings();
  }

  /// Refreshes bookings silently in the background without triggering loading
  /// skeletons or discarding active filters/tabs.
  Future<void> refreshSilently() async {
    if (state.isLoading) return;
    await _fetchBookings();
  }

  Future<void> _fetchBookings() async {
    final res = await _service.listBookings();
    res.fold(
      ok: (items) {
        state = state.copyWith(
          items: items,
          isLoading: false,
          isOffline: false,
        );
      },
      err: (failure) {
        final overlay = ref.read(bookingLocalOverlayProvider).cachedById.values;
        if (overlay.isNotEmpty) {
          state = state.copyWith(
            items: overlay.map((e) => e.summary).toList(),
            isLoading: false,
            isOffline: true,
          );
        } else if (state.items.isEmpty) {
          state = state.copyWith(
            isLoading: false,
            isOffline: failure is NetworkFailure || failure is OfflineFailure,
            error: failure,
          );
        }
      },
    );
  }

  void setTab(BookingTab tab) {
    state = state.copyWith(selectedTab: tab, pageLimit: 10);
  }

  void setViewMode(BookingViewMode mode) {
    state = state.copyWith(viewMode: mode);
  }

  void selectCalendarDay(DateTime day) {
    state = state.copyWith(
      selectedCalendarDay: DateTime(day.year, day.month, day.day),
    );
  }

  void loadMore() {
    state = state.copyWith(pageLimit: state.pageLimit + 10);
  }
}

@immutable
class BookingDetailState {
  const BookingDetailState({
    this.detail,
    this.isLoading = false,
    this.isOffline = false,
    this.error,
  });

  final BookingDetailDto? detail;
  final bool isLoading;
  final bool isOffline;
  final AppFailure? error;

  BookingDetailState copyWith({
    BookingDetailDto? detail,
    bool? isLoading,
    bool? isOffline,
    AppFailure? error,
    bool clearError = false,
  }) {
    return BookingDetailState(
      detail: detail ?? this.detail,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final bookingDetailControllerProvider =
    NotifierProvider.family<BookingDetailController, BookingDetailState, String>(
  BookingDetailController.new,
);

class BookingDetailController
    extends FamilyNotifier<BookingDetailState, String> {
  RenterBookingsService get _service => ref.read(renterBookingsServiceProvider);

  @override
  BookingDetailState build(String arg) {
    ref.listen<BookingLocalOverlayState>(
      bookingLocalOverlayProvider,
      (_, next) {
        final updated = next.cachedById[arg];
        if (updated != null && updated != state.detail) {
          state = state.copyWith(detail: updated);
        }
      },
    );
    Future.microtask(load);
    return const BookingDetailState(isLoading: true);
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true, clearError: true);
    await _fetchDetail();
  }

  /// Refreshes booking status and approval timeline silently in the background.
  Future<void> refreshSilently() async {
    if (state.isLoading) return;
    await _fetchDetail();
  }

  Future<void> _fetchDetail() async {
    final res = await _service.getBookingDetail(arg);
    res.fold(
      ok: (pair) => state = state.copyWith(
        detail: pair.$1,
        isLoading: false,
        isOffline: pair.$2,
      ),
      err: (failure) {
        if (state.detail == null) {
          state = state.copyWith(
            isLoading: false,
            isOffline: failure is NetworkFailure || failure is OfflineFailure,
            error: failure,
          );
        }
      },
    );
  }
}

/// Maps any [BookingDetailDto] status & event log into vertical [TimelineProgress] steps.
List<TimelineStepData> buildTimelineStepsForBooking(BookingDetailDto detail) {
  final s = detail.summary;
  final status = s.status;

  if (status == BookingStatus.cancelled) {
    return [
      TimelineStepData(
        title: 'Submitted',
        subtitle: 'Created for ${s.venueName}',
        timestamp: formatDateIst(s.createdAtUtc),
        status: TimelineStepStatus.completed,
      ),
      const TimelineStepData(
        title: 'Cancelled',
        subtitle: 'Booking cancelled and slot released.',
        status: TimelineStepStatus.error,
      ),
    ];
  }

  if (status == BookingStatus.rejected) {
    return [
      TimelineStepData(
        title: 'Submitted',
        timestamp: formatDateIst(s.createdAtUtc),
        status: TimelineStepStatus.completed,
      ),
      TimelineStepData(
        title: 'Rejected by administration',
        subtitle: detail.rejectionReason ?? 'See office notes below.',
        status: TimelineStepStatus.error,
      ),
    ];
  }

  if (status == BookingStatus.expired) {
    return [
      TimelineStepData(
        title: 'Submitted',
        timestamp: formatDateIst(s.createdAtUtc),
        status: TimelineStepStatus.completed,
      ),
      const TimelineStepData(
        title: 'Expired',
        subtitle: 'Hold or payment window elapsed without completion.',
        status: TimelineStepStatus.error,
      ),
    ];
  }

  final currentStage = switch (status) {
    BookingStatus.draft => 0,
    BookingStatus.requested ||
    BookingStatus.underReview ||
    BookingStatus.needsChanges =>
      1,
    BookingStatus.approved || BookingStatus.paymentPending => 2,
    BookingStatus.confirmed => 3,
    BookingStatus.completed => 4,
    BookingStatus.cancelled ||
    BookingStatus.rejected ||
    BookingStatus.expired =>
      1,
  };

  TimelineStepStatus stepState(int stage) {
    if (status == BookingStatus.needsChanges && stage == 1) {
      return TimelineStepStatus.error;
    }
    if (stage < currentStage) return TimelineStepStatus.completed;
    if (stage == currentStage) {
      return status == BookingStatus.completed
          ? TimelineStepStatus.completed
          : TimelineStepStatus.active;
    }
    return TimelineStepStatus.upcoming;
  }

  return [
    TimelineStepData(
      title: 'Request prepared',
      subtitle: '${s.referenceCode} · ${formatGuests(s.attendees)}',
      timestamp: formatDateIst(s.createdAtUtc),
      status: stepState(0),
    ),
    TimelineStepData(
      title: status == BookingStatus.needsChanges
          ? 'Changes requested'
          : (s.needsPrincipal
              ? 'Administration & Principal review'
              : 'Administration review'),
      subtitle: status == BookingStatus.needsChanges
          ? 'Edit your details and resubmit for approval.'
          : (s.escalationReason ?? 'Reviewed against venue schedule and rules.'),
      status: stepState(1),
    ),
    TimelineStepData(
      title: status == BookingStatus.paymentPending
          ? 'Awaiting payment'
          : 'Payment & confirmation',
      subtitle: status == BookingStatus.approved
          ? 'Approved — complete payment before deadline.'
          : 'Pay online via UPI, card, or net banking.',
      status: stepState(2),
    ),
    TimelineStepData(
      title: 'Confirmed & QR entry pass',
      subtitle: formatDateTimeRangeIst(s.startsAtUtc, s.endsAtUtc),
      status: stepState(3),
    ),
    TimelineStepData(
      title: 'Event completed & deposit release',
      subtitle: 'Security deposit eligible for release 72 hrs post-event.',
      status: stepState(4),
    ),
  ];
}
