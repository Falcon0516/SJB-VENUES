import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeApi', () {
    late FakeApi api;

    setUp(() {
      api = FakeApi(
        clock: FixedAppClock(DateTime.utc(2026, 2, 10, 6)),
      );
    });

    test('seeds all 6 venues with both request and instant modes', () async {
      final res = await api.listVenues();
      expect(res.isOk, isTrue);
      final venues = res.getOrNull!.items;
      expect(venues.length, 6);
      expect(
        venues.where((v) => v.bookingMode == BookingMode.instant).length,
        2,
      );
    });

    test('computes worked Saturday Auditorium pricing scenario accurately',
        () async {
      // Saturday 14 Feb 2026: 9:00 to 15:00 IST (03:30 to 09:30 UTC)
      final res = await api.quote(
        PriceQuoteRequestDto(
          venueId: 'ven-main-auditorium',
          renterCategory: RenterCategory.externalOrganisation,
          startsAtUtc: DateTime.utc(2026, 2, 14, 3, 30),
          endsAtUtc: DateTime.utc(2026, 2, 14, 9, 30),
          addonQuantities: const {'addon-chairs': 25},
        ),
      );
      expect(res.isOk, isTrue);
      final quote = res.getOrNull!;
      // 30,000 + 4,500 + 625 + 2,000 = 37,125 (3712500 paise)
      expect(quote.taxableSubtotalPaise, 3712500);
      // 18% of 37,125 = 6,682.50 -> rounded to nearest rupee 6,683 (668300 paise)
      expect(quote.gstPaise, 668300);
      expect(quote.depositPaise, 500000);
      expect(quote.totalPayablePaise, 4880800);
    });

    test('lists bookings across statuses and updates status on staff decision',
        () async {
      final listRes = await api.listMyBookings();
      expect(listRes.getOrNull!.items.length, 11);

      final decisionRes = await api.decideBooking(
        bookingId: 'bk-001',
        decision: ApprovalDecision.approve,
      );
      expect(decisionRes.isOk, isTrue);
      expect(decisionRes.getOrNull!.summary.status, BookingStatus.approved);
    });

    test('createBooking deduplicates repeated idempotency keys and staff 2FA loads canonical role grants',
        () async {
      final first = await api.createBooking(
        venueId: 'ven-dept-seminar',
        startsAtUtc: DateTime.utc(2026, 2, 20, 4),
        endsAtUtc: DateTime.utc(2026, 2, 20, 7),
        eventName: 'Signal Processing Seminar',
        attendees: 40,
        purpose: 'Technical lecture',
        addonQuantities: const {},
        idempotencyKey: 'idem-abc-123',
      );
      final second = await api.createBooking(
        venueId: 'ven-dept-seminar',
        startsAtUtc: DateTime.utc(2026, 2, 20, 4),
        endsAtUtc: DateTime.utc(2026, 2, 20, 7),
        eventName: 'Signal Processing Seminar',
        attendees: 40,
        purpose: 'Technical lecture',
        addonQuantities: const {},
        idempotencyKey: 'idem-abc-123',
      );
      expect(first.getOrNull!.summary.id, second.getOrNull!.summary.id);
      expect(
        first.getOrNull!.summary.status,
        BookingStatus.paymentPending,
      );

      final challenge = await api.loginStaff(
        email: 'admin@sjbit.local',
        password: 'pw',
      );
      await api.verifyStaffTwoFactor(
        tempToken: challenge.getOrNull!.tempToken,
        code: '000000',
      );
      final adminMe = (await api.fetchStaffMe()).getOrNull!;
      expect(adminMe.roles, ['administration']);
      expect(adminMe.permissions.length, 24);
      expect(adminMe.hasPermission(PermissionCode.venuesEdit), isTrue);
      expect(adminMe.hasPermission(PermissionCode.configEscalation), isFalse);
    });
  });
}
