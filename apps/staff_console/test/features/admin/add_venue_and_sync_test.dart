import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart' hide TextFormField;
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/admin/admin.dart';
import 'package:staff_console/features/shell/data/http_staff_console_repository.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

import '../qa/staff_test_harness.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  _StubHttpAdapter(this.responder);

  final ({int status, Object body}) Function(RequestOptions options) responder;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final res = responder(options);
    final bytes = utf8.encode(jsonEncode(res.body));
    return ResponseBody.fromBytes(
      bytes,
      res.status,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// Valid 1x1 transparent PNG so Image.memory decodes cleanly in widget tests.
final Uint8List _valid1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

List<VenueOperatingDayConfig> _testOperatingDays() => const [
      VenueOperatingDayConfig(
        dayKey: 'mon',
        dayLabel: 'Monday',
        isOpen: true,
        openTime: '08:30',
        closeTime: '19:30',
      ),
      VenueOperatingDayConfig(
        dayKey: 'tue',
        dayLabel: 'Tuesday',
        isOpen: true,
        openTime: '08:30',
        closeTime: '19:30',
      ),
      VenueOperatingDayConfig(
        dayKey: 'wed',
        dayLabel: 'Wednesday',
        isOpen: true,
        openTime: '08:30',
        closeTime: '19:30',
      ),
      VenueOperatingDayConfig(
        dayKey: 'thu',
        dayLabel: 'Thursday',
        isOpen: true,
        openTime: '08:30',
        closeTime: '19:30',
      ),
      VenueOperatingDayConfig(
        dayKey: 'fri',
        dayLabel: 'Friday',
        isOpen: true,
        openTime: '08:30',
        closeTime: '19:30',
      ),
      VenueOperatingDayConfig(
        dayKey: 'sat',
        dayLabel: 'Saturday',
        isOpen: true,
        openTime: '09:00',
        closeTime: '18:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'sun',
        dayLabel: 'Sunday',
        isOpen: false,
        openTime: '08:30',
        closeTime: '19:30',
      ),
    ];

void main() {
  group('Add New Venue & Live Sync', () {
    test(
      'AdminRepository.createVenue syncs seminar_hall & outdoor venues across providers, FakeApi, and MasterCalendar',
      () async {
        final container = ProviderContainer(
          overrides: [
            appEnvProvider.overrideWithValue(
              const AppEnv(
                environment: AppEnvMode.local,
                authMode: AuthMode.dev,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                useFakeApi: true,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final adminRepo = container.read(adminRepositoryProvider);
        final fakeApi = container.read(fakeApiProvider);
        final staffRepo = container.read(staffConsoleRepositoryProvider);

        expect((await container.read(adminVenuesProvider.future)).length, 6);
        expect(
          (await container.read(adminRateCardsProvider.future)).length,
          12,
        );
        expect((await fakeApi.listVenues()).getOrNull!.items.length, 6);
        expect(
          (await staffRepo.listStaffVenues(staffMe: null)).getOrNull!.length,
          6,
        );

        final seminarDraft = AdminVenueItem(
          id: '__new_venue__',
          slug: 'ece-department-venue',
          name: 'ECE Department Venue',
          category: 'seminar_hall',
          capacity: 180,
          locationText: 'ECE Block, 1st Floor',
          description: 'Dedicated seminar hall for ECE workshops and symposiums.',
          rulesText: 'No food inside the hall.\nReset AV rack after event.',
          bookingMode: BookingMode.instant,
          status: VenueStatus.active,
          bufferMinutes: 30,
          minLeadHours: 24,
          maxAdvanceDays: 60,
          maxDurationHours: 24,
          cleaningFeePaise: 75000,
          operatingDays: _testOperatingDays(),
          facilityIds: const ['fac-ac', 'fac-access'],
          media: const [],
          addonOffers: const [
            VenueAddonOffer(
              addonId: 'addon-chairs',
              name: 'Extra banquet chairs',
              unit: AddonUnit.piece,
              defaultPricePaise: 2500,
              enabled: true,
              overridePricePaise: 3000,
            ),
          ],
          seatingLayoutsSummary: 'Theatre: 180 · Classroom: 90',
          departmentCode: 'ECE',
          hodName: 'Dr. Kavitha Rao',
          hodPhone: '+919845099881',
          hodEmail: 'hod.ece@sjbit.edu.in',
          hourlyRatePaise: 240000,
          halfDayRatePaise: 950000,
          fullDayRatePaise: 1650000,
        );

        final seminarRes = await adminRepo.createVenue(
          draft: seminarDraft,
          hourlyPaise: 240000,
          halfDayPaise: 950000,
          fullDayPaise: 1650000,
        );
        expect(seminarRes.isOk, isTrue);
        final createdSeminar = seminarRes.getOrNull!;
        expect(createdSeminar.name, 'ECE Department Venue');
        expect(createdSeminar.slug, 'ece-department-venue');
        expect(createdSeminar.category, 'seminar_hall');
        expect(createdSeminar.bookingMode, BookingMode.instant);
        expect(createdSeminar.departmentCode, 'ECE');
        expect(createdSeminar.hodName, 'Dr. Kavitha Rao');
        expect(createdSeminar.hodPhone, '+919845099881');
        expect(createdSeminar.hodEmail, 'hod.ece@sjbit.edu.in');
        expect(
          createdSeminar.seatingLayoutsMap,
          const <String, int>{'Theatre': 180, 'Classroom': 90},
        );
        expect(createdSeminar.addonOffers.single.overridePricePaise, 3000);
        expect(createdSeminar.hourlyRatePaise, 240000);

        final outdoorDraft = AdminVenueItem(
          id: '__new_venue__',
          slug: 'open-air-quadrangle',
          name: 'Open Air Quadrangle',
          category: 'outdoor',
          capacity: 500,
          locationText: 'Central Lawn, Main Campus',
          description: 'Landscaped open-air amphitheatre for cultural evenings.',
          rulesText: 'Amplified sound ends by 9:00 PM IST.',
          bookingMode: BookingMode.request,
          approvalPolicyId: 'pol-standard',
          status: VenueStatus.active,
          bufferMinutes: 45,
          minLeadHours: 48,
          maxAdvanceDays: 90,
          maxDurationHours: 48,
          cleaningFeePaise: 150000,
          operatingDays: _testOperatingDays(),
          facilityIds: const ['fac-stage'],
          media: const [],
          addonOffers: const [],
          seatingLayoutsSummary: 'Open lawn: 500',
          hourlyRatePaise: 320000,
          halfDayRatePaise: 1400000,
          fullDayRatePaise: 2600000,
        );

        final outdoorRes = await adminRepo.createVenue(
          draft: outdoorDraft,
          hourlyPaise: 320000,
          halfDayPaise: 1400000,
          fullDayPaise: 2600000,
        );
        expect(outdoorRes.isOk, isTrue);
        expect(outdoorRes.getOrNull!.category, 'outdoor');

        container
          ..invalidate(adminVenuesProvider)
          ..invalidate(adminRateCardsProvider);

        final venues = await container.read(adminVenuesProvider.future);
        expect(venues.length, 8);
        expect(
          venues.any((v) => v.name == 'ECE Department Venue'),
          isTrue,
        );
        expect(
          venues.any(
            (v) => v.name == 'Open Air Quadrangle' && v.category == 'outdoor',
          ),
          isTrue,
        );

        final rateCards = await container.read(adminRateCardsProvider.future);
        expect(rateCards.length, 16);
        final eceOrgCard = rateCards.firstWhere(
          (c) =>
              c.venueId == createdSeminar.id &&
              c.renterCategory == RenterCategory.externalOrganisation,
        );
        expect(eceOrgCard.venueName, 'ECE Department Venue');
        expect(eceOrgCard.hourlyPaise, 240000);
        expect(eceOrgCard.halfDayPaise, 950000);
        expect(eceOrgCard.fullDayPaise, 1650000);

        final fakeList = (await fakeApi.listVenues()).getOrNull!.items;
        expect(fakeList.length, 8);
        expect(
          fakeList.any((v) => v.slug == 'ece-department-venue'),
          isTrue,
        );
        expect(
          fakeList.any(
            (v) => v.slug == 'open-air-quadrangle' && v.category == 'Outdoor',
          ),
          isTrue,
        );

        final detail =
            (await fakeApi.getVenueBySlug('ece-department-venue')).getOrNull!;
        expect(detail.summary.bookingMode, BookingMode.instant);
        expect(detail.summary.campusLocation, 'ECE Block, 1st Floor');
        expect(detail.operatingHoursLabel, contains('08:30'));

        final staffVenues =
            (await staffRepo.listStaffVenues(staffMe: null)).getOrNull!;
        expect(staffVenues.length, 8);
        expect(
          staffVenues.any((v) => v.slug == 'ece-department-venue'),
          isTrue,
        );
        expect(
          staffVenues.any((v) => v.slug == 'open-air-quadrangle'),
          isTrue,
        );
      },
    );

    test(
      'AdminApiRepository.createVenue in HTTP mode syncs addon price overrides when present',
      () async {
        final adapter = _StubHttpAdapter((options) {
          if (options.method == 'POST' && options.path == '/admin/venues') {
            final body = options.data as Map<String, dynamic>;
            return (
              status: 201,
              body: <String, dynamic>{
                'id': 'ven-ece-http',
                'slug': body['slug'] ?? 'ece-department-venue',
                'name': body['name'],
                'category': body['category'],
                'description': body['description'],
                'capacity': body['capacity'],
                'location_text': body['location_text'],
                'booking_mode': body['booking_mode'],
                'status': body['status'],
                'department_code': body['department_code'],
                'hod_name': body['hod_name'],
                'rate_cards': const <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'rc-ece-1',
                    'renter_category': 'external_organisation',
                    'hourly_paise': 240000,
                    'half_day_paise': 950000,
                    'full_day_paise': 1650000,
                  },
                ],
                'facilities': const <Map<String, dynamic>>[],
                'addons': const <Map<String, dynamic>>[],
                'media': const <Map<String, dynamic>>[],
                'seating_layouts': body['seating_layouts'],
              },
            );
          }
          if (options.method == 'PUT' &&
              options.path == '/admin/venues/ven-ece-http/addons') {
            return (status: 200, body: const <Map<String, dynamic>>[]);
          }
          if (options.method == 'GET' &&
              options.path == '/admin/venues/ven-ece-http') {
            return (
              status: 200,
              body: <String, dynamic>{
                'id': 'ven-ece-http',
                'slug': 'ece-department-venue',
                'name': 'ECE Department Venue',
                'category': 'seminar_hall',
                'description': 'Dedicated seminar hall.',
                'capacity': 180,
                'location_text': 'ECE Block, 1st Floor',
                'booking_mode': 'request',
                'status': 'active',
                'addons': const <Map<String, dynamic>>[
                  <String, dynamic>{
                    'addon_id': 'addon-chairs',
                    'name': 'Extra banquet chairs',
                    'unit': 'piece',
                    'base_price_paise': 2500,
                    'price_override_paise': 3000,
                  },
                ],
                'facilities': const <Map<String, dynamic>>[],
                'media': const <Map<String, dynamic>>[],
              },
            );
          }
          return (status: 404, body: const <String, dynamic>{'error': 'missing'});
        });
        final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'))
          ..httpClientAdapter = adapter;

        final container = ProviderContainer(
          overrides: [
            dioProvider.overrideWithValue(dio),
            appEnvProvider.overrideWithValue(
              const AppEnv(
                environment: AppEnvMode.local,
                authMode: AuthMode.dev,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                useFakeApi: false,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final repo = container.read(adminRepositoryProvider);
        final res = await repo.createVenue(
          draft: AdminVenueItem(
            id: '__new_venue__',
            slug: 'ece-department-venue',
            name: 'ECE Department Venue',
            category: 'seminar_hall',
            capacity: 180,
            locationText: 'ECE Block, 1st Floor',
            description: 'Dedicated seminar hall.',
            rulesText: '',
            bookingMode: BookingMode.request,
            status: VenueStatus.active,
            bufferMinutes: 30,
            minLeadHours: 24,
            maxAdvanceDays: 30,
            maxDurationHours: 24,
            cleaningFeePaise: 50000,
            operatingDays: _testOperatingDays(),
            facilityIds: const ['fac-ac'],
            media: const [],
            addonOffers: const [
              VenueAddonOffer(
                addonId: 'addon-chairs',
                name: 'Extra banquet chairs',
                unit: AddonUnit.piece,
                defaultPricePaise: 2500,
                enabled: true,
                overridePricePaise: 3000,
              ),
            ],
            seatingLayoutsSummary: 'Theatre: 180',
            departmentCode: 'ECE',
            hodName: 'Dr. Kavitha Rao',
            hourlyRatePaise: 240000,
            halfDayRatePaise: 950000,
            fullDayRatePaise: 1650000,
          ),
        );

        expect(res.isOk, isTrue);
        expect(res.getOrNull!.addonOffers.single.overridePricePaise, 3000);
        expect(
          adapter.requests.any(
            (r) =>
                r.method == 'PUT' &&
                r.path == '/admin/venues/ven-ece-http/addons',
          ),
          isTrue,
        );
        expect(
          adapter.requests.any(
            (r) =>
                r.method == 'GET' && r.path == '/admin/venues/ven-ece-http',
          ),
          isTrue,
        );
      },
    );

    test(
      'StaffConsoleRepository.createVenue emits calendarChanged realtime event in Fake & Http implementations',
      () async {
        // 1. FakeStaffConsoleRepository
        final fakeContainer = ProviderContainer(
          overrides: [
            appEnvProvider.overrideWithValue(
              const AppEnv(
                environment: AppEnvMode.local,
                authMode: AuthMode.dev,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                useFakeApi: true,
              ),
            ),
          ],
        );
        addTearDown(fakeContainer.dispose);

        final fakeStaffRepo = fakeContainer.read(staffConsoleRepositoryProvider);
        expect(fakeStaffRepo, isA<FakeStaffConsoleRepository>());

        final fakeEvents = <StaffRealtimeEvent>[];
        final fakeSub = fakeStaffRepo.realtimeEvents.listen(fakeEvents.add);
        addTearDown(fakeSub.cancel);

        final fakeRes = await fakeStaffRepo.createVenue(
          const AdminVenueCreateDto(
            name: 'ECE Department Venue',
            category: 'outdoor',
            description: 'Outdoor venue for ECE events.',
            capacity: 220,
            locationText: 'ECE Block, 1st Floor',
            hourlyPaise: 180000,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(fakeRes.isOk, isTrue);
        expect(
          fakeRes.getOrNull!.detail.summary.slug,
          'ece-department-venue',
        );
        expect(fakeEvents.length, 1);
        expect(fakeEvents.single.type, StaffRealtimeEventType.calendarChanged);
        expect(fakeEvents.single.summary, contains('ECE Department Venue'));

        final staffVenues =
            (await fakeStaffRepo.listStaffVenues(staffMe: null)).getOrNull!;
        expect(
          staffVenues.any((v) => v.slug == 'ece-department-venue'),
          isTrue,
        );

        // 2. HttpStaffConsoleRepository
        final adapter = _StubHttpAdapter((options) {
          if (options.method == 'POST' && options.path == '/admin/venues') {
            final body = options.data as Map<String, dynamic>;
            return (
              status: 201,
              body: <String, dynamic>{
                'id': 'ven-ece-live',
                'slug': 'ece-department-venue',
                'name': body['name'],
                'category': body['category'],
                'description': body['description'],
                'capacity': body['capacity'],
                'location_text': body['location_text'],
                'booking_mode': body['booking_mode'],
                'status': body['status'],
                'rate_cards': const <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'rc-live-1',
                    'renter_category': 'external_organisation',
                    'hourly_paise': 180000,
                    'half_day_paise': 720000,
                    'full_day_paise': 1260000,
                  },
                ],
                'facilities': const <Map<String, dynamic>>[],
                'addons': const <Map<String, dynamic>>[],
                'media': const <Map<String, dynamic>>[],
              },
            );
          }
          return (status: 404, body: const <String, dynamic>{'error': 'missing'});
        });
        final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'))
          ..httpClientAdapter = adapter;

        final httpContainer = ProviderContainer(
          overrides: [
            dioProvider.overrideWithValue(dio),
            appEnvProvider.overrideWithValue(
              const AppEnv(
                environment: AppEnvMode.local,
                authMode: AuthMode.dev,
                apiBaseUrl: 'http://localhost:8000/api/v1',
                useFakeApi: false,
              ),
            ),
          ],
        );
        addTearDown(httpContainer.dispose);

        final httpStaffRepo = httpContainer.read(staffConsoleRepositoryProvider);
        expect(httpStaffRepo, isA<HttpStaffConsoleRepository>());

        final httpEvents = <StaffRealtimeEvent>[];
        final httpSub = httpStaffRepo.realtimeEvents.listen(httpEvents.add);
        addTearDown(httpSub.cancel);

        final httpRes = await httpStaffRepo.createVenue(
          const AdminVenueCreateDto(
            name: 'ECE Department Venue',
            category: 'outdoor',
            description: 'Outdoor venue for ECE events.',
            capacity: 220,
            locationText: 'ECE Block, 1st Floor',
            hourlyPaise: 180000,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(httpRes.isOk, isTrue);
        expect(httpRes.getOrNull!.detail.summary.id, 'ven-ece-live');
        expect(adapter.requests.single.method, 'POST');
        expect(adapter.requests.single.path, '/admin/venues');
        expect(httpEvents.length, 1);
        expect(httpEvents.single.type, StaffRealtimeEventType.calendarChanged);
        expect(httpEvents.single.summary, contains('ECE Department Venue'));
      },
    );

    testWidgets(
      'VenuesAdminScreen super admin flow creates "ECE Department Venue", verifies slug, OUTDOOR option, tabs, media & rate cards',
      (tester) async {
        final container = await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const VenuesAdminScreen(),
        );

        await tester.tap(find.text('Add new venue'));
        await tester.pumpAndSettle();

        final nameField = find.descendant(
          of: find.widgetWithText(AppTextField, 'Venue name'),
          matching: find.byType(TextField),
        );
        await tester.enterText(nameField, 'ECE Department Venue');
        await tester.pump();

        final slugField = find.descendant(
          of: find.widgetWithText(AppTextField, 'URL slug'),
          matching: find.byType(TextField),
        );
        expect(
          tester.widget<TextField>(slugField).controller?.text,
          'ece-department-venue',
        );

        final locationField = find.descendant(
          of: find.widgetWithText(AppTextField, 'Campus location'),
          matching: find.byType(TextField),
        );
        await tester.enterText(locationField, 'ECE Block, 1st Floor');
        await tester.pump();

        // Open Category dropdown and verify OUTDOOR option exists.
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        expect(find.text('OUTDOOR'), findsWidgets);
        await tester.tap(find.text('OUTDOOR').last);
        await tester.pumpAndSettle();

        // Navigate to Pricing tab cleanly.
        final pricingTab = find.text('Pricing');
        await tester.ensureVisible(pricingTab);
        await tester.tap(pricingTab);
        await tester.pumpAndSettle();
        expect(find.text('Initial venue rate card'), findsOneWidget);

        // Navigate to Media tab cleanly and stage an image so Image.memory is verified.
        final mediaTab = find.text('Media');
        await tester.ensureVisible(mediaTab);
        await tester.tap(mediaTab);
        await tester.pumpAndSettle();
        expect(find.byType(MediaUploadPicker), findsOneWidget);
        final picker =
            tester.widget<MediaUploadPicker>(find.byType(MediaUploadPicker));
        picker.onFilesPicked([
          (name: 'ece_hall.png', mime: 'image/png', bytes: _valid1x1Png),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('ece_hall.png'), findsOneWidget);
        expect(find.text('Cover photo'), findsOneWidget);

        // Navigate to Booking & approval tab cleanly.
        final bookingTab = find.text('Booking & approval');
        await tester.ensureVisible(bookingTab);
        await tester.tap(bookingTab);
        await tester.pumpAndSettle();
        expect(find.text('Instant booking'), findsOneWidget);
        expect(find.text('Who needs to approve?'), findsOneWidget);

        // Create & publish venue.
        final createBtn =
            find.widgetWithText(AppPrimaryButton, 'Create & publish venue');
        await tester.ensureVisible(createBtn);
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        // Verify venue appears immediately in venue list and rate cards include it.
        expect(find.text('ECE Department Venue'), findsWidgets);
        final venues = await container.read(adminVenuesProvider.future);
        expect(
          venues.any(
            (v) =>
                v.name == 'ECE Department Venue' &&
                v.slug == 'ece-department-venue' &&
                v.category == 'outdoor',
          ),
          isTrue,
        );

        final rateCards = await container.read(adminRateCardsProvider.future);
        expect(
          rateCards.where((c) => c.venueName == 'ECE Department Venue').length,
          2,
        );
      },
    );
  });
}
