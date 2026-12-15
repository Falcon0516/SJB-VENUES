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
      expect(profile.name, 'Arjun Mehta');
      expect(profile.organisationName, 'SJBIT IEEE Student Branch');
      final updated = (await api.updateProfile(
        organisationName: 'IEEE Student Chapter Bengaluru',
        gstin: '29AAACR1234F1Z5',
      ))
          .getOrNull!;
      expect(updated.organisationName, 'IEEE Student Chapter Bengaluru');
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

    test('supports all 5 ordered demo renter personas across auth methods and distributes bookings',
        () async {
      expect(kDemoRenterPersonas.length, 5);
      expect(kDemoRenterPersonas[0].email, 'renter.org@example.com');
      expect(kDemoRenterPersonas[0].name, 'Arjun Mehta');
      expect(kDemoRenterPersonas[1].renterType, RenterType.externalIndividual);
      expect(kDemoRenterPersonas[4].email, 'renter.club@example.com');
      expect(kDemoRenterPersonas[4].name, 'Meera Kulkarni');

      // Initial default is persona #1 (usr-renter-001)
      expect((await api.getProfile()).getOrNull!.id, 'usr-renter-001');

      // Distributed bookings span all 5 distinct organisations
      final bookings = (await api.listMyBookings()).getOrNull!.items;
      final orgs = bookings.map((b) => b.organisationName).toSet();
      expect(
        orgs,
        containsAll(<String>[
          'SJBIT IEEE Student Branch',
          'Kengeri Fine Arts Collective',
          'CSE Research & Dev Forum',
          'Bengaluru District Sports Academy',
          'Rotary Club of Kengeri',
        ]),
      );

      // Password login for persona #3
      final badPw = await api.loginRenterWithPassword(
        identifier: 'renter.cse@example.com',
        password: 'wrong',
      );
      expect(badPw.isErr, isTrue);

      final cseLogin = await api.loginRenterWithPassword(
        identifier: 'renter.cse@example.com',
        password: kDemoRenterPersonas[2].password,
      );
      expect(cseLogin.isOk, isTrue);
      expect(cseLogin.getOrNull!.user.id, 'usr-renter-003');
      expect(cseLogin.getOrNull!.user.name, 'Dr. Kavitha Shetty');
      expect(
        cseLogin.getOrNull!.refreshToken,
        'fake_refresh_renter_usr-renter-003',
      );
      expect((await api.getProfile()).getOrNull!.name, 'Dr. Kavitha Shetty');

      // Phone OTP for persona #4
      final sportsOtp = await api.verifyPhoneOtp(
        phone: '+919900000004',
        code: '123456',
      );
      expect(sportsOtp.isOk, isTrue);
      expect(sportsOtp.getOrNull!.user.id, 'usr-renter-004');
      expect(
        sportsOtp.getOrNull!.user.organisationName,
        'Bengaluru District Sports Academy',
      );

      // Email OTP for persona #2 (externalIndividual)
      final personOtp = await api.verifyEmailOtp(
        email: 'renter.person@example.com',
        code: '123456',
      );
      expect(personOtp.isOk, isTrue);
      expect(personOtp.getOrNull!.user.id, 'usr-renter-002');
      expect(personOtp.getOrNull!.user.renterType, RenterType.externalIndividual);

      // Google exchange with emailHint for persona #5
      final clubGoogle = await api.exchangeGoogleToken(
        emailHint: 'renter.club@example.com',
      );
      expect(clubGoogle.isOk, isTrue);
      expect(clubGoogle.getOrNull!.user.id, 'usr-renter-005');
      expect(clubGoogle.getOrNull!.user.name, 'Meera Kulkarni');

      // refreshSession switches back to encoded userId
      final refreshed = await api.refreshSession(
        'fake_refresh_renter_usr-renter-001',
        appScope: 'renter',
      );
      expect(refreshed.isOk, isTrue);
      expect(refreshed.getOrNull!.user.id, 'usr-renter-001');
      expect((await api.getProfile()).getOrNull!.name, 'Arjun Mehta');
    });

    test('askConcierge triggers clarification gate for small sports queries, keeps Indoor Stadium #1, and handles confirmedIntent',
        () async {
      final firstTurn = (await api.askConcierge(
        'We are 40 people playing indoor games at indoor stadium',
      ))
          .getOrNull!;
      expect(firstTurn.needsClarification, isTrue);
      expect(firstTurn.clarifyingQuestions.length, 2);
      expect(
        firstTurn.clarifyingQuestions.first.options.first.intent,
        'sports_indoor_stadium',
      );
      expect(firstTurn.matches.first.venue.slug, 'indoor-stadium');
      expect(
        firstTurn.blocks.any((b) => b['kind'] == 'clarification'),
        isTrue,
      );
      expect(
        firstTurn.blocks.any((b) => b['kind'] == 'actions'),
        isTrue,
      );

      final confirmedSports = (await api.askConcierge(
        'Indoor sports or badminton at Indoor Stadium for 40 players next Saturday 9am to 1pm',
        history: const [
          {
            'role': 'user',
            'content': 'We are 40 people playing indoor games at indoor stadium',
          },
        ],
        confirmedIntent: 'sports_indoor_stadium',
      ))
          .getOrNull!;
      expect(confirmedSports.needsClarification, isFalse);
      expect(confirmedSports.clarifyingQuestions, isEmpty);
      expect(confirmedSports.matches.first.venue.slug, 'indoor-stadium');
      expect(confirmedSports.extractedFields['event_type'], 'sports');

      final confirmedSeminar = (await api.askConcierge(
        'Technical seminar at CSC Seminar Hall for 40 attendees',
        history: const [
          {
            'role': 'user',
            'content': 'We are 40 people playing indoor games at indoor stadium',
          },
        ],
        confirmedIntent: 'seminar_hall',
      ))
          .getOrNull!;
      expect(confirmedSeminar.needsClarification, isFalse);
      expect(confirmedSeminar.matches.first.venue.slug, 'csc-seminar-hall');

      final confirmedDeptSeminar = (await api.askConcierge(
        'Technical seminar for 40 attendees next Saturday 9am to 1pm',
        history: const [
          {
            'role': 'user',
            'content': 'We are 40 people playing indoor games at indoor stadium',
          },
        ],
        confirmedIntent: 'seminar_hall',
      ))
          .getOrNull!;
      expect(confirmedDeptSeminar.needsClarification, isFalse);
      expect(
        confirmedDeptSeminar.matches.first.venue.slug,
        'department-seminar-hall',
      );
    });

    test('FakeApi StaffAiRepository queries live bookings, track records, free windows, and summarizes day/month',
        () async {
      final askBooking = (await api.ask(
        query: 'Should I approve VH-2026-0412?',
        date: DateTime.utc(2026, 2, 14),
      ))
          .getOrNull!;
      expect(askBooking.source, 'rules');
      expect(askBooking.verifiedFacts['booking'], isNotNull);
      final bookingFact =
          askBooking.verifiedFacts['booking'] as Map<String, dynamic>;
      expect(bookingFact['reference'], 'VH-2026-0412');
      expect(
        (bookingFact['event_details'] as Map<String, dynamic>)['purpose'],
        contains('Rotary Club of Kengeri'),
      );
      final meeraTrack =
          askBooking.verifiedFacts['user_track_record'] as Map<String, dynamic>;
      expect(meeraTrack['name'], 'Meera Kulkarni');
      expect(meeraTrack['total_bookings'], 1);
      expect(
        askBooking.actions.any((a) => a.route == '/requests/bk-001'),
        isTrue,
      );
      expect(
        askBooking.blocks.any((b) => b['kind'] == 'profile_card'),
        isTrue,
      );
      expect(
        askBooking.blocks.any((b) => b['kind'] == 'slot_list'),
        isTrue,
      );

      // Free windows on 2026-02-14 for Main Auditorium exclude 09:00-15:00 IST booked slot
      final freeWindows = (askBooking.verifiedFacts['free_windows'] as List)
          .cast<Map<String, dynamic>>();
      final audWindows = freeWindows
          .where((w) => w['venue_slug'] == 'main-auditorium')
          .toList();
      expect(audWindows.length, 2);
      expect(audWindows[0]['window'], '08:00–09:00 IST');
      expect(audWindows[1]['window'], '15:00–20:00 IST');

      // Requester track record for Ananya Rao (1 rejected, 1 cancelled, 1 draft)
      final askUser = (await api.ask(
        query: 'Track record for Ananya Rao',
      ))
          .getOrNull!;
      final ananyaTrack =
          askUser.verifiedFacts['user_track_record'] as Map<String, dynamic>;
      expect(ananyaTrack['rejected'], 1);
      expect(ananyaTrack['cancelled'], 1);
      expect(
        ananyaTrack['cancellation_or_rejection_reasons'] as List,
        isNotEmpty,
      );

      // Day & Month summaries (2026-02-14 has bk-001 requested + bk-002 confirmed)
      final daySummary = (await api.summarize(
        scope: 'day',
        date: DateTime.utc(2026, 2, 14),
      ))
          .getOrNull!;
      expect(daySummary.scope, 'day');
      expect(daySummary.periodLabel, '2026-02-14');
      expect(daySummary.dayHighlights['total_events'], 2);
      expect(daySummary.dayHighlights['confirmed'], 1);
      expect(daySummary.dayHighlights['pending'], 1);
      expect(daySummary.blocks.any((b) => b['kind'] == 'metrics'), isTrue);

      final monthSummary = (await api.summarize(
        scope: 'month',
        month: '2026-02',
      ))
          .getOrNull!;
      expect(monthSummary.scope, 'month');
      expect(monthSummary.periodLabel, '2026-02');
      expect(monthSummary.dayHighlights['total_events'], greaterThanOrEqualTo(1));
    });
  });
}
