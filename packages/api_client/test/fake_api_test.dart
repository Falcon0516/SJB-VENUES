import 'dart:convert';
import 'dart:typed_data';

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
        email: 'principal@sjbit.edu.in',
        password: 'pw',
      );
      await api.verifyStaffTwoFactor(
        tempToken: challenge.getOrNull!.tempToken,
        code: '000000',
      );
      final principalMe = (await api.fetchStaffMe()).getOrNull!;
      expect(principalMe.roles, ['principal']);
      expect(principalMe.hasPermission(PermissionCode.venuesEdit), isTrue);
      expect(principalMe.hasPermission(PermissionCode.bookingsOverride), isTrue);
      expect(principalMe.hasPermission(PermissionCode.priorityReserve), isTrue);
      expect(principalMe.hasPermission(PermissionCode.configEscalation), isFalse);
      expect(principalMe.hasPermission(PermissionCode.rolesManage), isFalse);
    });

    test('venues and add-ons use bundled assets and FakeApi supports ProfileRepository',
        () async {
      final list = (await api.listVenues()).getOrNull!.items;
      for (final v in list) {
        expect(v.coverMedia.cardUrl, startsWith('asset://assets/venues/'));
        expect(v.coverMedia.cardUrl, isNot(contains('arch_light_on_wall')));
      }

      final detail = (await api.getVenueBySlug('main-auditorium')).getOrNull!;
      expect(detail.media.length, 3);
      for (final addon in detail.addons) {
        expect(addon.slug, isNotNull);
        expect(addon.imageUrl, isNotNull);
        expect(addon.imageUrl, startsWith('asset://assets/addons/'));
      }

      final profile = (await api.getProfile()).getOrNull!;
      expect(profile.name, 'Meera Kulkarni');
      final updated = (await api.updateProfile(
        organisationName: 'Rotary District 3191',
        gstin: '29AAACR1234F1Z5',
      ))
          .getOrNull!;
      expect(updated.organisationName, 'Rotary District 3191');
      expect(updated.gstin, '29AAACR1234F1Z5');

      final uploadedMedia = (await api.uploadProfileMedia(
        bytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'avatar.webp',
        contentType: 'image/webp',
      ))
          .getOrNull!;
      expect(uploadedMedia.purpose, 'profile_photo');

      final doc = (await api.uploadDocument(
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 Test')),
        fileName: 'letter.pdf',
        contentType: 'application/pdf',
        kind: DocumentKind.orgLetter,
      ))
          .getOrNull!;
      expect(doc.fileName, 'letter.pdf');
      expect((await api.listDocuments()).getOrNull!.any((d) => d.id == doc.id), isTrue);
      expect((await api.deleteDocument(doc.id)).isOk, isTrue);
      expect((await api.listDocuments()).getOrNull!.any((d) => d.id == doc.id), isFalse);
      expect(
        api.bookingInvoicePdfUrl('bk-001'),
        'http://localhost:8000/api/v1/bookings/bk-001/invoice/pdf',
      );
    });

    test('FakeApi.createVenue creates a live bookable venue reflected across queries',
        () async {
      final res = await api.createVenue(
        const AdminVenueCreateDto(
          name: 'ECE Department Venue',
          category: 'seminar_hall',
          description: 'Signal processing and embedded seminar hall.',
          capacity: 180,
          locationText: 'ECE Block · 1st Floor',
          bookingMode: BookingMode.instant,
          hourlyPaise: 240000,
          departmentCode: 'ECE',
          hodName: 'Dr. Kavitha Rao',
        ),
      );
      expect(res.isOk, isTrue);
      final record = res.getOrNull!;
      expect(record.detail.summary.slug, 'ece-department-venue');
      expect(record.detail.summary.hourlyRatePaise, 240000);
      expect(record.rawJson['department_code'], 'ECE');

      final list = (await api.listVenues()).getOrNull!.items;
      expect(list.length, 7);
      expect(list.any((v) => v.slug == 'ece-department-venue'), isTrue);

      final detail =
          (await api.getVenueBySlug('ece-department-venue')).getOrNull!;
      expect(detail.summary.name, 'ECE Department Venue');
      expect(detail.summary.bookingMode, BookingMode.instant);

      final quoteRes = await api.quote(
        PriceQuoteRequestDto(
          venueId: record.detail.summary.id,
          renterCategory: RenterCategory.externalOrganisation,
          startsAtUtc: DateTime.utc(2026, 2, 16, 4),
          endsAtUtc: DateTime.utc(2026, 2, 16, 7),
        ),
      );
      expect(quoteRes.isOk, isTrue);
      expect(quoteRes.getOrNull!.totalPayablePaise, greaterThan(0));
    });
  });
}
