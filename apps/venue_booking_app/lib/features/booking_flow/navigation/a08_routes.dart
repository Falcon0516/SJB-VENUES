import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/booking_flow_page.dart';
import 'package:venue_booking_app/features/bookings/bookings.dart';
import 'package:venue_booking_app/features/customise/customise.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';
import 'package:venue_booking_app/features/payments/payments.dart';
import 'package:venue_booking_app/features/profile/profile.dart';

/// Canonical route paths for all A08 renter features.
abstract final class A08Routes {
  static String venueDetail(String slug) => '/venues/$slug';
  static String bookVenue(String slug) => '/venues/$slug/book';
  static String payment(String bookingId) => '/payments/$bookingId';
  static const String customise = '/customise';
  static const String bookings = '/bookings';
  static String bookingDetail(String idOrRef) => '/bookings/$idOrRef';
  static const String profile = '/profile';
  static const String profileDocuments = '/profile/documents';
  static const String profilePayments = '/profile/payments';
  static const String notifications = '/notifications';
  static const String notificationPreferences = '/notifications/preferences';
  static const String help = '/help';
}

/// Parses `/venues/:slug/book?date=...&start=...&end=...&addons=id:qty,...` into [BookingPrefillData].
BookingPrefillData? parseBookingFlowQueryPrefill({
  required String slug,
  String? date,
  String? startHour,
  String? endHour,
  String? addons,
}) {
  final hasAny = (date != null && date.isNotEmpty) ||
      (startHour != null && startHour.isNotEmpty) ||
      (endHour != null && endHour.isNotEmpty) ||
      (addons != null && addons.isNotEmpty);
  if (!hasAny) return null;

  DateTime? startsAtUtc;
  DateTime? endsAtUtc;
  if (date != null && date.isNotEmpty) {
    final parts = date.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        final sH = double.tryParse(startHour ?? '') ?? 9.0;
        final eH = double.tryParse(endHour ?? '') ?? 15.0;
        final sM = (sH * 60).round();
        final eM = (eH * 60).round();
        startsAtUtc =
            DateTime.utc(y, m, d, sM ~/ 60, sM % 60).subtract(istUtcOffset);
        endsAtUtc =
            DateTime.utc(y, m, d, eM ~/ 60, eM % 60).subtract(istUtcOffset);
      }
    }
  }

  final addonMap = <String, int>{};
  if (addons != null && addons.isNotEmpty) {
    for (final entry in addons.split(',')) {
      final pair = entry.split(':');
      if (pair.length == 2) {
        final qty = int.tryParse(pair[1]);
        if (pair[0].isNotEmpty && qty != null && qty > 0) {
          addonMap[pair[0]] = qty;
        }
      }
    }
  }

  return BookingPrefillData(
    venueId: slug,
    venueSlug: slug,
    startsAtUtc: startsAtUtc,
    endsAtUtc: endsAtUtc,
    addonQuantities: addonMap,
  );
}

CustomTransitionPage<void> _horizontalPage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionsBuilder: (context, animation, _, page) {
      if (context.motionPrefs.reduceMotion) {
        return FadeTransition(opacity: animation, child: page);
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: context.motion.curveStandard,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.05, 0),
            end: Offset.zero,
          ).animate(curved),
          child: page,
        ),
      );
    },
  );
}

/// Builds the complete set of A08 shell routes (`/venues/:slug/book`, `/customise`,
/// `/bookings`, `/bookings/:ref`, `/profile`, `/profile/*`, `/notifications`, `/help`)
/// plus `/payments/:bookingId`.
List<RouteBase> buildA08Routes({
  String explorePath = '/explore',
}) {
  return [
    GoRoute(
      path: '/venues/:slug/book',
      pageBuilder: (context, state) {
        final slug = state.pathParameters['slug'] ?? 'main-auditorium';
        final qp = state.uri.queryParameters;
        final extra = state.extra;
        final prefill = extra is BookingPrefillData
            ? extra
            : parseBookingFlowQueryPrefill(
                slug: slug,
                date: qp['date'],
                startHour: qp['start'],
                endHour: qp['end'],
                addons: qp['addons'],
              );
        final editBooking = extra is BookingDetailDto ? extra : null;

        return _horizontalPage(
          key: state.pageKey,
          child: BookingFlowPage(
            venueSlug: slug,
            prefill: prefill,
            editBookingDetail: editBooking,
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/venues/$slug'),
            onOpenPayment: (bookingId) => context.go(A08Routes.payment(bookingId)),
            onViewBooking: (bookingId) =>
                context.go(A08Routes.bookingDetail(bookingId)),
            onBackToExplore: () => context.go(explorePath),
          ),
        );
      },
    ),
    GoRoute(
      path: '/payments/:bookingId',
      pageBuilder: (context, state) {
        final bookingId = state.pathParameters['bookingId'] ?? '';
        return _horizontalPage(
          key: state.pageKey,
          child: _PaymentRouteHost(
            bookingId: bookingId,
            onBack: () => context.canPop()
                ? context.pop()
                : context.go(A08Routes.bookingDetail(bookingId)),
            onViewBooking: (id) => context.go(A08Routes.bookingDetail(id)),
          ),
        );
      },
    ),
    GoRoute(
      path: A08Routes.customise,
      pageBuilder: (context, state) => NoTransitionPage<void>(
        key: state.pageKey,
        child: CustomisePage(
          onOpenVenueDetail: (slug) =>
              context.push(A08Routes.venueDetail(slug)),
          onOpenVenueBooking: (slug, prefill) =>
              context.push(A08Routes.bookVenue(slug), extra: prefill),
        ),
      ),
    ),
    GoRoute(
      path: A08Routes.bookings,
      pageBuilder: (context, state) => NoTransitionPage<void>(
        key: state.pageKey,
        child: BookingsListPage(
          onOpenBooking: (id) => context.push(A08Routes.bookingDetail(id)),
          onExploreVenues: () => context.go(explorePath),
        ),
      ),
    ),
    GoRoute(
      path: '/bookings/:ref',
      builder: (context, state) {
        final idOrRef = state.pathParameters['ref'] ?? '';
        return BookingDetailPage(
          bookingId: idOrRef,
          onBack: () =>
              context.canPop() ? context.pop() : context.go(A08Routes.bookings),
          onPayNow: (id) => context.push(A08Routes.payment(id)),
          onEditAndResubmit: (detail) => context.push(
            A08Routes.bookVenue(detail.summary.venueId),
            extra: detail,
          ),
        );
      },
    ),
    GoRoute(
      path: A08Routes.profile,
      pageBuilder: (context, state) => NoTransitionPage<void>(
        key: state.pageKey,
        child: ProfilePage(
          onOpenDocuments: () => context.push(A08Routes.profileDocuments),
          onOpenPayments: () => context.push(A08Routes.profilePayments),
          onOpenNotificationPreferences: () =>
              context.push(A08Routes.notificationPreferences),
          onOpenHelp: () => context.push(A08Routes.help),
          onSignedOut: () => context.go(explorePath),
        ),
      ),
    ),
    GoRoute(
      path: A08Routes.profileDocuments,
      builder: (context, state) => DocumentsVaultPage(
        onBack: () =>
            context.canPop() ? context.pop() : context.go(A08Routes.profile),
      ),
    ),
    GoRoute(
      path: A08Routes.profilePayments,
      builder: (context, state) => PaymentsHistoryPage(
        onBack: () =>
            context.canPop() ? context.pop() : context.go(A08Routes.profile),
        onOpenBooking: (id) => context.push(A08Routes.bookingDetail(id)),
      ),
    ),
    GoRoute(
      path: A08Routes.notifications,
      builder: (context, state) => NotificationsPage(
        onBack: () =>
            context.canPop() ? context.pop() : context.go(explorePath),
        onOpenBooking: (id) => context.push(A08Routes.bookingDetail(id)),
        onOpenPayment: (id) => context.push(A08Routes.payment(id)),
        onOpenPreferences: () =>
            context.push(A08Routes.notificationPreferences),
      ),
    ),
    GoRoute(
      path: A08Routes.notificationPreferences,
      builder: (context, state) => NotificationPreferencesPage(
        onBack: () => context.canPop()
            ? context.pop()
            : context.go(A08Routes.notifications),
      ),
    ),
    GoRoute(
      path: A08Routes.help,
      builder: (context, state) => HelpAndPoliciesPage(
        onBack: () =>
            context.canPop() ? context.pop() : context.go(A08Routes.profile),
      ),
    ),
  ];
}

class _PaymentRouteHost extends ConsumerWidget {
  const _PaymentRouteHost({
    required this.bookingId,
    required this.onBack,
    required this.onViewBooking,
  });

  final String bookingId;
  final VoidCallback onBack;
  final ValueChanged<String> onViewBooking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PaymentFlowPage(
      bookingId: bookingId,
      onBack: onBack,
      onViewBooking: onViewBooking,
    );
  }
}
