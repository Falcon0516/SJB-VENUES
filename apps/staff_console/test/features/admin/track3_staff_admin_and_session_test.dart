import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart' hide TextFormField;
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/admin.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_login_screen.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';
import 'package:staff_console/l10n/app_localizations.dart';

import '../qa/staff_test_harness.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.responder);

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

class _SpyAuthRepository extends FakeApi {
  bool logoutCalled = false;

  @override
  Future<Result<void, AppFailure>> logout({String? refreshToken}) async {
    logoutCalled = true;
    return super.logout(refreshToken: refreshToken);
  }
}

void main() {
  group('Track 3 — Session Isolation & 2FA Back Reset', () {
    test(
      'buildStaffSessionIsolationOverrides isolates staff token namespace, role, scope, and pref keys',
      () {
        final container = ProviderContainer(
          overrides: buildStaffSessionIsolationOverrides(),
        );
        addTearDown(container.dispose);

        final storage = container.read(tokenStorageProvider) as SecureTokenStorage;
        expect(storage.namespace, 'staff');
        expect(storage.refreshStorageKey, 'sjb_staff_refresh_token');
        expect(storage.accessStorageKey, 'sjb_staff_access_token');
        expect(
          container.read(expectedRoleTypeProvider),
          UserRoleType.staff,
        );
        expect(container.read(authAppScopeProvider), 'staff');
        expect(staffPrefKey('theme'), 'sjb.staff.theme');
        expect(staffPrefKey('sjb.staff.density'), 'sjb.staff.density');
      },
    );

    testWidgets(
      'StaffLoginScreen 2FA Back button resets locally without calling /auth/logout',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final spyAuthRepo = _SpyAuthRepository();
        final container = ProviderContainer(
          overrides: [
            ...buildStaffSessionIsolationOverrides(),
            staffSharedPreferencesProvider.overrideWithValue(prefs),
            tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
            authRepositoryProvider.overrideWithValue(spyAuthRepo),
            staffMotionPreferencesProvider.overrideWith(
              (_) => const MotionPreferences(reduceMotion: true),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light(isDesktop: true),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: StaffLoginScreen(onSignedIn: () {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap demo Principal chip and proceed to 2FA
        await tester.tap(find.text('Principal'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continue to 2FA'));
        await tester.pumpAndSettle();

        expect(
          container.read(authControllerProvider).status,
          AuthStatus.twoFactorPending,
        );
        expect(find.text('Two-factor check'), findsOneWidget);

        // Tap Back from 2FA
        await tester.tap(find.byTooltip('Back to email & password'));
        await tester.pumpAndSettle();

        expect(
          container.read(authControllerProvider).status,
          AuthStatus.signedOut,
        );
        expect(spyAuthRepo.logoutCalled, isFalse);
      },
    );
  });

  group('Track 3 — AdminModels & Live HTTP Parity', () {
    test(
      'AdminVenueItem.fromJson parses url_variants, status, open/close, addons, and pending_draft_content',
      () {
        final venue = AdminVenueItem.fromJson(const <String, dynamic>{
          'id': 'ven-1',
          'slug': 'main-auditorium',
          'name': 'Published Auditorium',
          'category': 'auditorium',
          'capacity': 1000,
          'location_text': 'Block A',
          'description': 'Published desc',
          'rules_text': 'Published rules',
          'booking_mode': 'request',
          'status': 'active',
          'buffer_minutes': 30,
          'min_lead_hours': 24,
          'max_advance_days': 30,
          'max_duration_hours': 72,
          'cleaning_fee_paise': 200000,
          'published_version': 2,
          'has_pending_draft': true,
          'pending_draft_content': <String, dynamic>{
            'name': 'Draft Auditorium',
            'capacity': 1150,
            'seating_layouts': <String, dynamic>{'Theatre': 1150},
          },
          'hours': <String, dynamic>{
            'mon': <String, dynamic>{
              'closed': false,
              'ranges': [
                <String, dynamic>{'open': '07:30', 'close': '21:00'},
              ],
            },
            'sun': <String, dynamic>{'closed': true, 'ranges': <dynamic>[]},
          },
          'media': [
            <String, dynamic>{
              'id': 'med-1',
              'kind': 'photo',
              'status': 'ready',
              'is_cover': true,
              'sort_order': 1,
              'caption': 'Stage view',
              'alt_text': 'Auditorium stage',
              'url_variants': <String, dynamic>{
                'thumb': 'https://cdn.example.com/thumb.webp',
                'card': 'https://cdn.example.com/card.webp',
                'hero': 'https://cdn.example.com/hero.webp',
                'full': 'https://cdn.example.com/full.webp',
              },
            },
          ],
          'addons': [
            <String, dynamic>{
              'addon_id': 'add-1',
              'name': 'Wireless Mic',
              'unit': 'piece',
              'base_price_paise': 50000,
              'price_override_paise': 45000,
            },
          ],
        });

        expect(venue.name, 'Draft Auditorium');
        expect(venue.capacity, 1150);
        expect(venue.hasPendingDraft, isTrue);
        expect(venue.operatingDays.first.openTime, '07:30');
        expect(venue.operatingDays.first.closeTime, '21:00');
        expect(venue.operatingDays.last.isOpen, isFalse);
        expect(venue.media.single.cardUrl, 'https://cdn.example.com/card.webp');
        expect(venue.media.single.variantStatus, 'ready');
        expect(venue.addonOffers.single.addonId, 'add-1');
        expect(venue.addonOffers.single.overridePricePaise, 45000);
        expect(venue.seatingLayoutsMap, <String, int>{'Theatre': 1150});
      },
    );

    test(
      'AdminAddonItem & AdminFacilityItem parse icon and photo_url cleanly',
      () {
        final fac = AdminFacilityItem.fromJson(const <String, dynamic>{
          'id': 'fac-1',
          'name': 'AC',
          'icon': 'airConditioning',
          'description': 'Central AC',
          'sort_order': 1,
        });
        expect(fac.iconKey, 'airConditioning');

        final addon = AdminAddonItem.fromJson(const <String, dynamic>{
          'id': 'add-1',
          'name': 'Mic',
          'icon': 'microphone',
          'photo_url': 'https://cdn.example.com/mic.webp',
          'unit': 'piece',
          'price_paise': 50000,
          'min_qty': 1,
          'max_qty': 10,
          'stock': 8,
          'is_active': true,
        });
        expect(addon.iconKey, 'microphone');
        expect(addon.imageUrl, 'https://cdn.example.com/mic.webp');
      },
    );

    test(
      'AdminApiRepository surfaces 422 errors, syncs venues/facilities/addons/cms/branding/contact, and SuperAdmin resets template',
      () async {
        final adapter = _StubAdapter((options) {
          if (options.method == 'POST' &&
              options.path == '/admin/venues/ven-1/media') {
            final data = options.data as Map<String, dynamic>;
            if (data['external_url'] == 'https://bad.example.com') {
              return (
                status: 422,
                body: <String, dynamic>{
                  'code': 'VALIDATION_ERROR',
                  'message': 'Image too small (minimum 1200px long edge).',
                  'details': <String, dynamic>{},
                },
              );
            }
            return (
              status: 201,
              body: <String, dynamic>{
                'id': 'med-ext-1',
                'kind': 'video',
                'status': 'ready',
                'caption': 'Walkthrough',
                'alt_text': 'Tour',
                'sort_order': 2,
                'is_cover': false,
                'url_variants': <String, dynamic>{
                  'card': 'https://video.example.com/tour.mp4',
                },
              },
            );
          }
          if (options.method == 'PATCH' &&
              options.path == '/admin/venues/ven-1/media/med-ext-1') {
            return (
              status: 200,
              body: <String, dynamic>{
                'id': 'med-ext-1',
                'kind': 'tour_360',
                'status': 'ready',
                'caption': 'Updated caption',
                'alt_text': 'Updated alt',
                'sort_order': 2,
                'is_cover': false,
                'url_variants': <String, dynamic>{
                  'card': 'https://video.example.com/tour.mp4',
                },
              },
            );
          }
          if (options.method == 'PUT' &&
              options.path == '/admin/venues/ven-1/draft') {
            return (
              status: 200,
              body: <String, dynamic>{'has_pending_draft': true},
            );
          }
          if (options.method == 'PUT' &&
              (options.path == '/admin/venues/ven-1/facilities' ||
                  options.path == '/admin/venues/ven-1/addons')) {
            return (status: 200, body: <dynamic>[]);
          }
          if (options.method == 'POST' && options.path == '/admin/facilities') {
            return (
              status: 201,
              body: <String, dynamic>{
                'id': 'fac-new-1',
                'name': 'Stage Lift',
                'icon': 'stage',
                'description': 'Hydraulic stage',
                'sort_order': 1,
              },
            );
          }
          if (options.method == 'POST' &&
              options.path == '/admin/facilities/fac-new-1/assign') {
            return (status: 200, body: <String, dynamic>{'assigned_venue_count': 1});
          }
          if (options.method == 'POST' && options.path == '/admin/addons') {
            return (
              status: 201,
              body: <String, dynamic>{
                'id': 'add-new-1',
                'name': 'Podium',
                'icon': 'podium',
                'photo_url': 'https://cdn.example.com/podium.webp',
                'unit': 'event',
                'price_paise': 150000,
                'min_qty': 1,
                'max_qty': 5,
                'stock': 3,
                'is_active': true,
              },
            );
          }
          if (options.method == 'POST' &&
              options.path == '/admin/addons/add-new-1/assign') {
            return (status: 200, body: <String, dynamic>{'assigned_venue_count': 1});
          }
          if (options.method == 'GET' && options.path == '/admin/cms') {
            return (
              status: 200,
              body: [
                <String, dynamic>{
                  'key': 'faqs',
                  'published_version': 4,
                  'has_pending_draft': false,
                  'content': <String, dynamic>{},
                },
              ],
            );
          }
          if (options.method == 'GET' && options.path == '/admin/cms/faqs') {
            return (
              status: 200,
              body: <String, dynamic>{
                'key': 'faqs',
                'published_version': 4,
                'has_pending_draft': false,
                'confirmation_token': 'tok-1234567890abcdef',
                'preview': <String, dynamic>{
                  'key': 'faqs',
                  'content': <String, dynamic>{
                    'title': 'FAQs',
                    'body_html': 'Helpful answers',
                    'groups': [
                      <String, dynamic>{
                        'title': 'Bookings',
                        'items': [
                          <String, dynamic>{'q': 'Q1', 'a': 'A1'},
                        ],
                      },
                    ],
                  },
                },
              },
            );
          }
          if (options.method == 'PUT' && options.path == '/admin/cms/faqs/draft') {
            final sent =
                (options.data as Map<String, dynamic>)['content'] as Map<String, dynamic>;
            return (
              status: 200,
              body: <String, dynamic>{
                'key': 'faqs',
                'published_version': 4,
                'has_pending_draft': true,
                'preview': <String, dynamic>{'content': sent},
              },
            );
          }
          if (options.method == 'GET' &&
              options.path == '/admin/cms/faqs/preview') {
            return (
              status: 200,
              body: <String, dynamic>{
                'confirmation_token': 'tok-1234567890abcdef',
              },
            );
          }
          if (options.method == 'POST' &&
              options.path == '/admin/cms/faqs/publish') {
            return (status: 200, body: <String, dynamic>{'version': 5});
          }
          if (options.method == 'GET' && options.path == '/admin/branding') {
            return (
              status: 200,
              body: <String, dynamic>{
                'institution_name': 'SJBIT',
                'short_name': 'SJBIT',
                'address': 'Bengaluru',
                'gst_header': 'Header',
                'invoice_footer': 'Footer note',
                'accent_color': 'navy',
                'logo_url': 'https://cdn.example.com/logo.png',
              },
            );
          }
          if (options.method == 'PUT' && options.path == '/admin/branding') {
            return (status: 200, body: <String, dynamic>{});
          }
          if (options.method == 'GET' && options.path == '/admin/contact') {
            return (
              status: 200,
              body: <String, dynamic>{
                'phones': ['+918028612445'],
                'email': 'venues@sjbit.edu.in',
                'callback_hours': '9-5',
                'meeting_link_template': 'https://meet.sjbit.local/x',
                'auto_reply': 'Auto reply copy',
              },
            );
          }
          if (options.method == 'GET' &&
              options.path == '/admin/meeting-slots') {
            return (
              status: 200,
              body: [
                <String, dynamic>{
                  'id': 'slot-1',
                  'day_of_week': 2,
                  'start_time': '10:00',
                  'end_time': '12:00',
                  'slot_minutes': 30,
                  'is_active': true,
                },
              ],
            );
          }
          if (options.method == 'GET' &&
              options.path == '/admin/callback-requests') {
            return (
              status: 200,
              body: [
                <String, dynamic>{
                  'id': 'cb-1',
                  'name': 'Meera',
                  'phone': '+919845012345',
                  'preferred_slot': '11 AM',
                  'notes': 'Stage inquiry',
                  'status': 'pending',
                  'created_at': '2026-01-01T10:00:00Z',
                },
              ],
            );
          }
          if (options.method == 'PUT' && options.path == '/admin/contact') {
            return (status: 200, body: <String, dynamic>{});
          }
          if (options.method == 'PATCH' &&
              options.path == '/admin/callback-requests/cb-1') {
            return (
              status: 200,
              body: <String, dynamic>{
                'id': 'cb-1',
                'name': 'Meera',
                'phone': '+919845012345',
                'preferred_slot': '11 AM',
                'notes': 'Called back',
                'status': 'completed',
                'created_at': '2026-01-01T10:00:00Z',
              },
            );
          }
          if (options.method == 'POST' &&
              options.path == '/admin/invoice-templates') {
            return (
              status: 200,
              body: <String, dynamic>{
                'key': 'default',
                'version': 2,
                'status': 'draft',
                'definition': <String, dynamic>{
                  'paper_size': 'A4',
                  'orientation': 'portrait',
                  'sections': <dynamic>[],
                },
              },
            );
          }
          return (status: 404, body: <String, dynamic>{'error': 'unhandled'});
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
        final superRepo = container.read(superAdminRepositoryProvider);

        // 1. 422 Error surfacing
        final badMedia = await repo.addVenueExternalMedia(
          venueId: 'ven-1',
          externalUrl: 'https://bad.example.com',
          kind: MediaKind.video,
        );
        expect(
          badMedia.fold(ok: (_) => '', err: (f) => f.message),
          'Image too small (minimum 1200px long edge).',
        );

        // 2. External media & metadata update
        final extMedia = await repo.addVenueExternalMedia(
          venueId: 'ven-1',
          externalUrl: 'https://video.example.com/tour.mp4',
          kind: MediaKind.video,
        );
        expect(extMedia.isOk, isTrue);
        final metaUpdated = await repo.updateVenueMediaMeta(
          venueId: 'ven-1',
          mediaId: 'med-ext-1',
          caption: 'Updated caption',
          altText: 'Updated alt',
          kind: MediaKind.tour360,
        );
        expect(metaUpdated.getOrNull?.caption, 'Updated caption');

        // 3. Venue draft sends hours, seating_layouts, tags, facilities, addons
        const draftVenue = AdminVenueItem(
          id: 'ven-1',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'auditorium',
          capacity: 1000,
          locationText: 'Block A',
          description: 'Desc',
          rulesText: 'Rules',
          bookingMode: BookingMode.request,
          status: VenueStatus.active,
          bufferMinutes: 30,
          minLeadHours: 24,
          maxAdvanceDays: 30,
          maxDurationHours: 72,
          cleaningFeePaise: 200000,
          operatingDays: [
            VenueOperatingDayConfig(
              dayKey: 'mon',
              dayLabel: 'Monday',
              isOpen: true,
              openTime: '08:00',
              closeTime: '20:00',
            ),
          ],
          facilityIds: ['fac-1'],
          media: [],
          addonOffers: [
            VenueAddonOffer(
              addonId: 'add-1',
              name: 'Mic',
              unit: AddonUnit.piece,
              defaultPricePaise: 50000,
              enabled: true,
              overridePricePaise: 40000,
            ),
          ],
          seatingLayoutsSummary: 'Theatre: 1000 · VIP: 50',
          tags: ['acoustic'],
        );
        final savedVenue = await repo.updateVenueDraft(draftVenue);
        expect(savedVenue.isOk, isTrue);
        final draftReq = adapter.requests.firstWhere(
          (r) => r.method == 'PUT' && r.path == '/admin/venues/ven-1/draft',
        );
        final draftBody = draftReq.data as Map<String, dynamic>;
        expect(draftBody['seating_layouts'], <String, int>{'Theatre': 1000, 'VIP': 50});
        expect(draftBody['tags'], ['acoustic']);
        expect((draftBody['hours'] as Map).containsKey('mon'), isTrue);
        expect(
          adapter.requests.any(
            (r) =>
                r.method == 'PUT' && r.path == '/admin/venues/ven-1/facilities',
          ),
          isTrue,
        );
        expect(
          adapter.requests.any(
            (r) => r.method == 'PUT' && r.path == '/admin/venues/ven-1/addons',
          ),
          isTrue,
        );

        // 4. Facility & Addon save sends icon + assign
        final savedFac = await repo.saveFacility(
          const AdminFacilityItem(
            id: 'new-1',
            name: 'Stage Lift',
            iconKey: 'stage',
            description: 'Hydraulic stage',
            sortOrder: 1,
            assignedVenueIds: ['ven-1'],
          ),
        );
        expect(savedFac.isOk, isTrue);
        final facPost = adapter.requests.firstWhere(
          (r) => r.method == 'POST' && r.path == '/admin/facilities',
        );
        expect((facPost.data as Map)['icon'], 'stage');
        expect(
          adapter.requests.any(
            (r) => r.path == '/admin/facilities/fac-new-1/assign',
          ),
          isTrue,
        );

        final savedAddon = await repo.saveAddon(
          const AdminAddonItem(
            id: 'new-1',
            name: 'Podium',
            description: 'Wooden podium',
            unit: AddonUnit.event,
            unitPricePaise: 150000,
            minQuantity: 1,
            maxQuantity: 5,
            stock: 3,
            active: true,
            iconKey: 'podium',
            imageUrl: 'https://cdn.example.com/podium.webp',
            assignedVenueIds: ['ven-1'],
          ),
        );
        expect(savedAddon.isOk, isTrue);
        final addonPost = adapter.requests.firstWhere(
          (r) => r.method == 'POST' && r.path == '/admin/addons',
        );
        expect((addonPost.data as Map)['icon'], 'podium');
        expect(
          (addonPost.data as Map)['photo_url'],
          'https://cdn.example.com/podium.webp',
        );
        expect(
          adapter.requests.any(
            (r) => r.path == '/admin/addons/add-new-1/assign',
          ),
          isTrue,
        );

        // 5. CMS list hydration + structured save + auto-save publish
        final cmsList = await repo.listCmsBlocks();
        final faqBlock = cmsList.getOrNull!.single;
        expect(faqBlock.bodyHtml, 'Helpful answers');
        expect(faqBlock.faqs.single.question, 'Q1');

        final pubCms = await repo.publishCmsBlock(
          'faqs',
          draft: faqBlock.copyWith(
            faqs: [
              ...faqBlock.faqs,
              (group: 'Bookings', question: 'Q2', answer: 'A2'),
            ],
          ),
        );
        expect(pubCms.isOk, isTrue);
        expect(pubCms.getOrNull?.bodyHtml, 'Helpful answers');
        final cmsDraftPut = adapter.requests.firstWhere(
          (r) => r.method == 'PUT' && r.path == '/admin/cms/faqs/draft',
        );
        final cmsContent =
            (cmsDraftPut.data as Map)['content'] as Map<String, dynamic>;
        expect((cmsContent['groups'] as List).length, 1);

        // 6. Branding canonical keys
        final branding = await repo.getBranding();
        expect(branding.getOrNull?.gstFooter, 'Footer note');
        expect(branding.getOrNull?.accentPaletteKey, 'navy');
        await repo.saveBranding(branding.getOrNull!);
        final brandingPut = adapter.requests.firstWhere(
          (r) => r.method == 'PUT' && r.path == '/admin/branding',
        );
        final brandingVal =
            (brandingPut.data as Map)['value'] as Map<String, dynamic>;
        expect(brandingVal['accent_color'], 'navy');
        expect(brandingVal['invoice_footer'], 'Footer note');

        // 7. Contact canonical keys & int day_of_week
        final contact = await repo.getContactConfig();
        expect(contact.getOrNull?.autoReplyText, 'Auto reply copy');
        expect(contact.getOrNull?.slots.single.dayOfWeek, 'Wednesday');
        await repo.saveContactConfig(contact.getOrNull!);
        final contactPut = adapter.requests.firstWhere(
          (r) => r.method == 'PUT' && r.path == '/admin/contact',
        );
        expect(
          ((contactPut.data as Map)['value'] as Map)['auto_reply'],
          'Auto reply copy',
        );
        final cbRes = await repo.markCallbackCalled('cb-1', 'Called back');
        expect(cbRes.getOrNull?.status, 'completed');

        // 8. SuperAdmin resetInvoiceTemplateToDefault hits backend
        final resetRes = await superRepo.resetInvoiceTemplateToDefault();
        expect(resetRes.isOk, isTrue);
        expect(resetRes.getOrNull?.version, 2);
      },
    );
  });

  group('Track 3 — UI State & Editor Upgrades', () {
    testWidgets(
      'VenuesAdminScreen preserves active draft edits across autosave & provider invalidation',
      (tester) async {
        final container = await pumpStaffScreen(
          tester,
          authState: administrationAuthState(),
          child: const VenuesAdminScreen(),
        );

        await tester.tap(find.text('Basics'));
        await tester.pumpAndSettle();

        final nameField = find.widgetWithText(TextField, 'Main Auditorium');
        await tester.enterText(nameField, 'Main Auditorium Live Edit');
        await tester.pump(const Duration(milliseconds: 100));

        // Simulate external provider invalidation while user still has local edits
        container.invalidate(adminVenuesProvider);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.text('Main Auditorium Live Edit'), findsWidgets);

        // Switch to Facilities & layouts tab and verify stateful controller works
        await tester.tap(find.text('Facilities & layouts'));
        await tester.pumpAndSettle();
        final layoutsField = find.byType(TextField).last;
        await tester.enterText(layoutsField, 'Theatre: 900 · VIP: 80');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.text('Theatre: 900 · VIP: 80'), findsWidgets);
      },
    );

    testWidgets(
      'ContentAdminScreen supports Add/Delete FAQ, Add/Toggle Banner, and Publish without clearing body',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: administrationAuthState(),
          child: const ContentAdminScreen(),
        );

        // 1. Select FAQs
        await tester.tap(find.text('Frequently Asked Questions'));
        await tester.pumpAndSettle();

        expect(find.text('Questions & groups (2)'), findsOneWidget);
        await tester.tap(find.text('Add FAQ'));
        await tester.pumpAndSettle();

        final dialogFields = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(
          dialogFields.at(1),
          'Is visitor parking available?',
        );
        await tester.enterText(dialogFields.at(2), 'Yes, at Gate 2.');
        await tester.tap(find.widgetWithText(AppPrimaryButton, 'Add FAQ'));
        await tester.pumpAndSettle();

        expect(find.text('Questions & groups (3)'), findsOneWidget);
        expect(find.text('Is visitor parking available?'), findsOneWidget);

        // Delete the newly added FAQ
        await tester.drag(find.byType(ListView).last, const Offset(0, -350));
        await tester.pumpAndSettle();
        final deleteBtn = find.byTooltip('Delete FAQ').last;
        await tester.ensureVisible(deleteBtn);
        await tester.pumpAndSettle();
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();
        expect(find.text('Questions & groups (2)'), findsOneWidget);

        // 2. Select Banners, add banner, and publish
        await tester.tap(find.text('Explore Hero Banners'));
        await tester.pumpAndSettle();

        final addBannerBtn = find.text('Add banner');
        await tester.ensureVisible(addBannerBtn);
        await tester.pumpAndSettle();
        await tester.tap(addBannerBtn);
        await tester.pumpAndSettle();
        final bannerFields = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(
          bannerFields.at(0),
          'Summer Symposium Offer',
        );
        await tester.enterText(
          bannerFields.at(1),
          'Discounted seminar hall slots',
        );
        await tester.tap(find.widgetWithText(AppPrimaryButton, 'Add banner'));
        await tester.pumpAndSettle();

        expect(find.text('Summer Symposium Offer'), findsOneWidget);

        // Publish auto-saves draft and keeps body intact
        final publishBtn = find.widgetWithText(AppPrimaryButton, 'Publish');
        await tester.ensureVisible(publishBtn);
        await tester.pumpAndSettle();
        await tester.tap(publishBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Publish changes'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Seasonal campus venue highlights'),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'BrandingAdminScreen preserves earlier text edits when changing other fields and accent chip',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const BrandingAdminScreen(),
        );

        final instField = find.widgetWithText(
          TextField,
          'SJB Institute of Technology',
        );
        await tester.enterText(instField, 'SJBIT Bengaluru Campus');
        await tester.pump();

        final shortField = find.widgetWithText(TextField, 'SJBIT');
        await tester.enterText(shortField, 'SJBIT-BLR');
        await tester.pump();

        await tester.tap(find.text('Atrium Navy (#0F2238)'));
        await tester.pumpAndSettle();

        // Both edits and live preview must remain intact
        expect(find.text('SJBIT Bengaluru Campus'), findsWidgets);
        expect(find.text('SJBIT-BLR'), findsWidgets);
      },
    );

    testWidgets(
      'CatalogAdminScreen preserves edits across Facilities and Add-ons with stateful controllers',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: administrationAuthState(),
          child: const CatalogAdminScreen(),
        );

        // Edit facility name
        final facNameField = find.byType(TextField).first;
        await tester.enterText(facNameField, 'Central Air Conditioning');
        await tester.pump();
        expect(find.text('Central Air Conditioning'), findsWidgets);

        // Switch to Add-ons segment
        await tester.tap(find.text('Add-ons'));
        await tester.pumpAndSettle();

        final addonNameField = find.byType(TextField).first;
        await tester.enterText(addonNameField, 'Wireless Lapel Mic');
        await tester.pump();
        expect(find.text('Wireless Lapel Mic'), findsWidgets);
      },
    );
  });
}
