import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
// ignore: depend_on_referenced_packages
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/app.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/booking_flow/booking_flow.dart';
import 'package:venue_booking_app/features/explore/explore.dart';
import 'package:venue_booking_app/features/intro/intro.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';
import 'package:venue_booking_app/features/profile/profile.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';
import 'package:venue_booking_app/features/venues/venues.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';
import 'package:venue_booking_app/router/app_router.dart';

import 'test_helpers.dart';

class _SpyProfileAndFormsApi extends FakeApi {
  final List<String> uploadPurposes = <String>[];
  String? lastUpdatedName;
  String? lastUpdatedOrg;
  String? lastUpdatedProfession;
  String? lastUpdatedPhotoUrl;
  String? lastUpdatedBannerUrl;
  String? lastUpdatedGstin;
  String? lastUpdatedBillingAddress;

  @override
  Future<Result<FormDefinitionDto, AppFailure>> getPublishedForm(
    FormKey key,
  ) async {
    if (key == FormKey.profile) {
      return const Result.ok(
        FormDefinitionDto(
          key: FormKey.profile,
          version: 2,
          title: 'Renter Profile',
          sections: [
            FormSectionDto(
              id: 'personal',
              title: 'Personal & Visual',
              fields: [
                FormFieldDto(
                  key: 'photo_url',
                  type: 'image_upload',
                  label: 'Profile photo',
                ),
                FormFieldDto(
                  key: 'banner_url',
                  type: 'image_upload',
                  label: 'Institution banner',
                ),
                FormFieldDto(
                  key: 'profession',
                  type: 'text',
                  label: 'Role / Profession',
                  required: true,
                ),
              ],
            ),
            FormSectionDto(
              id: 'organisation',
              title: 'Organisation & Billing',
              fields: [
                FormFieldDto(
                  key: 'organisation',
                  type: 'text',
                  label: 'Organisation / Institution name',
                ),
                FormFieldDto(
                  key: 'org_description',
                  type: 'long_text',
                  label: 'About your organisation',
                ),
                FormFieldDto(
                  key: 'gstin',
                  type: 'text',
                  label: 'GSTIN (optional)',
                ),
                FormFieldDto(
                  key: 'billing_address',
                  type: 'long_text',
                  label: 'Billing address',
                ),
              ],
            ),
          ],
        ),
      );
    }
    return super.getPublishedForm(key);
  }

  @override
  Future<Result<UploadedUserMediaDto, AppFailure>> uploadProfileMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'profile_photo',
    void Function(double progress)? onProgress,
  }) async {
    uploadPurposes.add(purpose);
    // Simulate async network roundtrip to catch bottom-sheet Completer races.
    await Future<void>.delayed(const Duration(milliseconds: 25));
    return Result.ok(
      UploadedUserMediaDto(
        storageKey: 'uploads/$purpose/$fileName',
        publicUrl: 'https://cdn.sjbit.edu.in/$purpose/$fileName',
        purpose: purpose,
        mime: contentType,
        byteSize: bytes.length,
      ),
    );
  }

  @override
  Future<Result<UserProfileDto, AppFailure>> updateProfile({
    String? name,
    String? email,
    String? phone,
    RenterType? renterType,
    String? organisationName,
    String? profession,
    String? organisationDescription,
    String? gstin,
    String? billingStateCode,
    String? billingStateName,
    String? billingAddress,
    String? photoUrl,
    String? bannerUrl,
    String? locale,
    Map<String, dynamic>? extra,
  }) async {
    lastUpdatedName = name;
    lastUpdatedOrg = organisationName;
    lastUpdatedProfession = profession;
    lastUpdatedPhotoUrl = photoUrl;
    lastUpdatedBannerUrl = bannerUrl;
    lastUpdatedGstin = gstin;
    lastUpdatedBillingAddress = billingAddress;
    return super.updateProfile(
      name: name,
      email: email,
      phone: phone,
      renterType: renterType,
      organisationName: organisationName,
      profession: profession,
      organisationDescription: organisationDescription,
      gstin: gstin,
      billingStateCode: billingStateCode,
      billingStateName: billingStateName,
      billingAddress: billingAddress,
      photoUrl: photoUrl,
      bannerUrl: bannerUrl,
      locale: locale,
      extra: extra,
    );
  }
}

class _StaffSessionFakeApi extends FakeApi {
  @override
  Future<Result<TokenSessionDto, AppFailure>> refreshSession(
    String refreshToken, {
    String? appScope,
  }) async {
    return Result.ok(
      TokenSessionDto(
        accessToken: 'staff-access',
        refreshToken: 'staff-refresh',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        user: const AuthUserDto(
          id: 'staff-1',
          name: 'Admin Staff',
          email: 'staff@sjbit.edu.in',
          roleType: UserRoleType.staff,
          isVerified: true,
          locale: 'en',
        ),
      ),
    );
  }
}

class _LiveCmsHttpAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    Map<String, dynamic> body;
    if (path.endsWith('/content/banners')) {
      body = {
        'key': 'banners',
        'content': {
          'items': [
            {
              'id': 'b-inactive',
              'title': 'Hidden Inactive Banner',
              'subtitle': 'Should not display',
              'order': 0,
              'active': false,
            },
            {
              'id': 'b-2',
              'title': 'Second Active Banner',
              'subtitle': 'Live subtitle two',
              'link_slug': 'sjbit-gallery',
              'order': 2,
              'active': true,
            },
            {
              'id': 'b-1',
              'title': 'First Live Announcement',
              'subtitle': 'Edited via Super Admin CMS',
              'link_slug': 'main-auditorium',
              'order': 1,
              'active': true,
            },
          ],
        },
      };
    } else if (path.endsWith('/content/faqs')) {
      body = {
        'key': 'faqs',
        'content': {
          'title': 'Live FAQs',
          'groups': [
            {
              'title': 'Approvals',
              'items': [
                {'q': 'How fast is review?', 'a': '<p>Within 24 hours.</p>'},
              ],
            },
          ],
        },
      };
    } else if (path.endsWith('/content/terms')) {
      body = {
        'key': 'terms',
        'content': {
          'title': 'Updated Terms',
          'body_html': '<p>Respect quiet hours.</p><ul><li>No open flames.</li></ul>',
        },
      };
    } else if (path.endsWith('/content/privacy')) {
      body = {
        'key': 'privacy',
        'content': {
          'title': 'Updated Privacy',
          'body_html': '<p>Encrypted &amp; secure storage.</p>',
        },
      };
    } else if (path.endsWith('/content/cancellation_policy')) {
      body = {
        'key': 'cancellation_policy',
        'content': {
          'title': 'Updated Cancellation',
          'body_html': '<p>Tiers apply to rental charges.</p>',
        },
        'live_cancellation_policy': {
          'tiers': [
            {'min_hours_before': 168, 'refund_percent': 100},
            {'min_hours_before': 48, 'refund_percent': 50},
            {'min_hours_before': 0, 'refund_percent': 0},
          ],
        },
      };
    } else if (path.endsWith('/content/onboarding')) {
      body = {
        'key': 'onboarding',
        'content': {
          'steps': [
            {
              'numeral': '01',
              'title': 'Discover Live Halls',
              'line': 'Browse campus spaces updated in real time.',
            },
            {
              'numeral': '02',
              'title': 'Tailor Setup',
              'line': 'Pick audio, seating, and add-ons.',
            },
            {
              'numeral': '03',
              'title': 'Confirm Online',
              'line': 'Receive your verified QR pass.',
            },
          ],
        },
      };
    } else if (path.endsWith('/contact')) {
      body = {
        'phones': ['+91 80 9999 0000'],
        'email': 'desk@sjbit.edu.in',
        'callback_hours': 'Mon–Fri · 10:00 am to 4:00 pm IST',
        'meeting_slots_labels': ['10:00 AM'],
        'meeting_link_template': 'https://meet.sjbit.edu.in/desk/{slot_id}',
        'auto_reply': 'We reply promptly.',
        'recurring_meeting_slots': [
          {
            'id': 'slot-wed-1',
            'day_of_week': 2,
            'start_time': '14:30',
            'end_time': '15:00',
            'slot_minutes': 30,
            'is_active': true,
          },
          {
            'id': 'slot-inactive',
            'day_of_week': 4,
            'start_time': '11:00',
            'end_time': '11:30',
            'slot_minutes': 30,
            'is_active': false,
          },
        ],
      };
    } else {
      body = {};
    }

    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  group('Track 4: Renter Session Isolation & Caches', () {
    test('SecureTokenStorage namespaces renter separately from staff', () {
      final renter = SecureTokenStorage(namespace: 'renter', isWebOverride: true);
      final staff = SecureTokenStorage(namespace: 'staff', isWebOverride: true);
      expect(renter.refreshStorageKey, 'sjb_renter_refresh_token');
      expect(staff.refreshStorageKey, 'sjb_staff_refresh_token');
      expect(renter.refreshStorageKey, isNot(staff.refreshStorageKey));
    });

    test('AuthController with expectedRoleType=renter rejects staff session on restore and clears effectiveRenterUserProvider',
        () async {
      final storage = MemoryTokenStorage(
        initial: const StoredTokens(
          accessToken: 'staff-a',
          refreshToken: 'staff-r',
        ),
      );
      final prefs = await initMockPrefs();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(storage),
          expectedRoleTypeProvider.overrideWithValue(UserRoleType.renter),
          authAppScopeProvider.overrideWithValue('renter'),
          authRepositoryProvider.overrideWithValue(_StaffSessionFakeApi()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).restoreSession();
      expect(container.read(authControllerProvider).isSignedIn, isFalse);
      expect(await storage.readRefreshToken(), isNull);
      expect(container.read(effectiveRenterUserProvider), isNull);
    });

    testWidgets('renterRouterProvider redirects signed-in staff user out of renter routes',
        (tester) async {
      final prefs = await initMockPrefs({
        'sjb_splash_has_launched': true,
        'sjb_intro_seen': true,
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      // Force a staff user into AuthController state without role guard override
      // to verify router-level AuthRouteGuards.requiresRenter rejects staff.
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'staff-2',
          name: 'Staff Operator',
          roleType: UserRoleType.staff,
          isVerified: true,
          locale: 'en',
        ),
      );
      expect(container.read(effectiveRenterUserProvider), isNull);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const VenueBookingApp(),
        ),
      );
      container.read(renterRouterProvider).go('/explore');
      await tester.pumpAndSettle();

      // Staff user is forced onto /login and never renders ExplorePage.
      expect(find.byType(ExplorePage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
    });

    test('ProfileService, BookingDraftController, and NotificationsService isolate caches by renter_<userId> and clear on sign-out',
        () async {
      final prefs = await initMockPrefs();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      // Simulate user A signed in
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'user-a',
          name: 'Alice Renter',
          email: 'alice@example.org',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );

      final profileSvc = container.read(profileServiceProvider);
      await profileSvc.saveLocalProfile(
        const RenterProfileData(
          name: 'Alice Renter',
          email: 'alice@example.org',
          phone: '+919999999999',
          renterType: RenterType.externalOrganisation,
          organisationName: 'Alice Org',
        ),
      );
      expect(
        prefs.getString('${kRenterProfileStorageKey}_renter_user-a'),
        contains('Alice Org'),
      );

      await container
          .read(bookingDraftControllerProvider.notifier)
          .initializeForSlug('main-auditorium');
      expect(
        prefs.getString(bookingDraftStorageKeyForUser('user-a')),
        contains('main-auditorium'),
      );

      await container.read(notificationsServiceProvider).listNotifications();
      expect(
        prefs.getString('${kNotificationsCacheKey}_renter_user-a'),
        isNotNull,
      );

      // Switch to user B -> must not leak user A's cached profile or draft
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'user-b',
          name: 'Bob Renter',
          email: 'bob@example.org',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );
      expect(profileSvc.loadLocalProfile().name, 'Bob Renter');
      expect(profileSvc.loadLocalProfile().organisationName, isEmpty);
      expect(container.read(bookingDraftControllerProvider).draft, isNull);

      // Switch back to user A and sign out -> user A caches cleared
      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'user-a',
          name: 'Alice Renter',
          email: 'alice@example.org',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );
      await container.read(profileControllerProvider.notifier).signOut();
      expect(
        prefs.getString('${kRenterProfileStorageKey}_renter_user-a'),
        isNull,
      );
      expect(prefs.getString(bookingDraftStorageKeyForUser('user-a')), isNull);
      expect(
        prefs.getString('${kNotificationsCacheKey}_renter_user-a'),
        isNull,
      );
    });
  });

  group('Track 4: Onboarding Photo Upload & Org Persistence', () {
    testWidgets(
        'ProfileOnboardingPage deduplicates schema fields, completes photo/banner uploads with valid purposes without early null, and persists to ProfileController',
        (tester) async {
      final prefs = await initMockPrefs();
      final spyApi = _SpyProfileAndFormsApi();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          profileRepositoryProvider.overrideWithValue(spyApi),
          formsRepositoryProvider.overrideWithValue(spyApi),
        ],
      );
      addTearDown(container.dispose);

      container.read(authControllerProvider.notifier).state = const AuthState(
        status: AuthStatus.authenticated,
        user: AuthUserDto(
          id: 'u-onboard',
          name: '',
          email: 'nina@civic.org',
          roleType: UserRoleType.renter,
          isVerified: true,
          locale: 'en',
        ),
      );

      final router = GoRouter(
        initialLocation: '/onboarding/profile',
        routes: [
          GoRoute(
            path: '/onboarding/profile',
            builder: (_, __) => const ProfileOnboardingPage(),
          ),
          GoRoute(
            path: '/explore',
            builder: (_, __) => const Scaffold(body: Text('Explore stub')),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MotionPreferencesScope(
            preferences: const MotionPreferences(reduceMotion: true),
            child: MaterialApp.router(
              theme: AppTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify backend 'organisation' & 'profession' are NOT duplicated alongside hardcoded fields.
      expect(find.text('Organisation / Institution name'), findsNothing);
      expect(find.text('Role / Profession'), findsNothing);
      expect(find.text('Profile photo'), findsOneWidget);
      expect(find.text('Institution banner'), findsOneWidget);

      // Fill hardcoded name, org, profession
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Full name'),
          matching: find.byType(TextField),
        ),
        'Nina Deshmukh',
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Organisation or institution name'),
          matching: find.byType(TextField),
        ),
        'Civic Forum Bengaluru',
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Role or profession'),
          matching: find.byType(TextField),
        ),
        'Program Director',
      );

      // Trigger photo_url upload sheet and pick file (pump without settle while background spinner is active)
      final uploadButtons = find.text('Upload image');
      expect(uploadButtons, findsNWidgets(2));
      await tester.ensureVisible(uploadButtons.first);
      await tester.tap(uploadButtons.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final picker1 = tester.widget<MediaUploadPicker>(
        find.byType(MediaUploadPicker),
      );
      picker1.onFilesPicked([
        (
          name: 'nina_avatar.jpg',
          mime: 'image/jpeg',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        ),
      ]);
      await tester.pumpAndSettle();

      expect(spyApi.uploadPurposes, ['profile_photo']);
      expect(
        container.read(profileControllerProvider).avatarPreviewBytes,
        isNotNull,
      );

      // Trigger banner_url upload sheet and pick file
      await tester.ensureVisible(uploadButtons.last);
      await tester.tap(uploadButtons.last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final picker2 = tester.widget<MediaUploadPicker>(
        find.byType(MediaUploadPicker),
      );
      picker2.onFilesPicked([
        (
          name: 'civic_banner.webp',
          mime: 'image/webp',
          bytes: Uint8List.fromList([5, 6, 7, 8]),
        ),
      ]);
      await tester.pumpAndSettle();

      expect(spyApi.uploadPurposes, ['profile_photo', 'institution_banner']);
      expect(
        container.read(profileControllerProvider).bannerPreviewBytes,
        isNotNull,
      );

      // Accept terms and submit
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Continue to venues'));
      await tester.tap(find.text('Continue to venues'));
      // Will attempt context.go('/explore') cleanly after completing; ignore GoRouter missing error if any,
      // wait — instead let's verify repository + ProfileController state!
      await tester.pumpAndSettle();

      expect(spyApi.lastUpdatedName, 'Nina Deshmukh');
      expect(spyApi.lastUpdatedOrg, 'Civic Forum Bengaluru');
      expect(spyApi.lastUpdatedProfession, 'Program Director');
      expect(
        spyApi.lastUpdatedPhotoUrl,
        'https://cdn.sjbit.edu.in/profile_photo/nina_avatar.jpg',
      );
      expect(
        spyApi.lastUpdatedBannerUrl,
        'https://cdn.sjbit.edu.in/institution_banner/civic_banner.webp',
      );

      final profileState = container.read(profileControllerProvider);
      expect(profileState.profile.name, 'Nina Deshmukh');
      expect(profileState.profile.organisationName, 'Civic Forum Bengaluru');
      expect(profileState.profile.profession, 'Program Director');
      expect(profileState.avatarPreviewBytes, isNotNull);
      expect(profileState.bannerPreviewBytes, isNotNull);
    });
  });

  group('Track 4: Live CMS, Branding, Contact & Venue Detail Sync', () {
    test('CMS banners, faqs, terms, privacy, cancellation_policy, onboarding, and contact slots parse live backend schemas cleanly',
        () async {
      final prefs = await initMockPrefs();
      final dio = Dio(BaseOptions(baseUrl: 'https://venues.sjbit.edu.in/api/v1'))
        ..httpClientAdapter = _LiveCmsHttpAdapter();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
              environment: AppEnvMode.production,
              authMode: AuthMode.firebase,
              useFakeApi: false,
            ),
          ),
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'https://venues.sjbit.edu.in/api/v1',
              useFakeApi: false,
            ),
          ),
          dioProvider.overrideWithValue(dio),
        ],
      );
      addTearDown(container.dispose);

      // 1. /content/banners
      final banners = await container.read(exploreRepositoryProvider).fetchBanners();
      expect(banners.length, 2);
      expect(banners.first.id, 'b-1');
      expect(banners.first.title, 'First Live Announcement');
      expect(banners.first.body, 'Edited via Super Admin CMS');
      expect(banners.first.actionRoute, '/venues/main-auditorium');

      // 2. /content/{faqs, terms, privacy, cancellation_policy}
      final policies = await container.read(profileServiceProvider).getCmsDocuments();
      expect(policies.map((p) => p.key), ['faqs', 'cancellation_policy', 'terms', 'privacy']);
      expect(policies[0].body, contains('How fast is review?'));
      expect(policies[0].body, contains('Within 24 hours.'));
      expect(policies[1].body, contains('Tiers apply to rental charges.'));
      expect(policies[1].body, contains('7 days or more before start: 100% rental refund.'));
      expect(policies[2].title, 'Updated Terms');
      expect(policies[2].body, contains('Respect quiet hours.'));
      expect(policies[2].body, contains('• No open flames.'));
      expect(policies[2].body, isNot(contains('<p>')));
      expect(policies[3].body, 'Encrypted & secure storage.');

      final termsBody = await container
          .read(renterAuthControllerProvider.notifier)
          .fetchPolicyBody('terms');
      expect(termsBody, contains('Respect quiet hours.'));
      expect(termsBody, isNot(contains('<ul>')));

      // 3. /content/onboarding
      final introSteps = await container.read(introRepositoryProvider).fetchLiveSteps();
      expect(introSteps[0].title, 'Discover Live Halls');
      expect(introSteps[0].description, 'Browse campus spaces updated in real time.');
      expect(introSteps[0].assetPath, contains('step_explore'));

      // 4. /contact recurring_meeting_slots
      final contactRes =
          await container.read(bookingFlowServiceProvider).fetchContactInfo();
      final contact = contactRes.getOrNull!;
      expect(contact.email, 'desk@sjbit.edu.in');
      expect(contact.meetingSlots.length, 1);
      expect(contact.meetingSlots.single.label, 'Wed · 2:30 pm IST');
      expect(contact.meetingSlots.single.windowLabel, '2:30 pm – 3:00 pm IST');
    });

    testWidgets('ExplorePage renders live BrandingPublicDto and active dismissible CMS banner',
        (tester) async {
      final prefs = await initMockPrefs({
        'sjb_splash_has_launched': true,
        'sjb_intro_seen': true,
      });

      await tester.pumpWidget(
        buildTestRouterApp(
          prefs: prefs,
          extraOverrides: [
            publicSettingsProvider.overrideWith(
              (ref) async => const PublicSettingsDto(
                institutionName: 'SJBIT Live Campus',
                advanceWindowDays: 30,
                minLeadHours: 24,
                maxDurationHours: 72,
                holdMinutes: 15,
                paymentDeadlineHours: 24,
                contactPhone: '+91 80 1111 2222',
                contactEmail: 'live@sjbit.edu.in',
                aiCustomiserEnabled: true,
                instantBookingEnabled: true,
                maintenanceMode: false,
                branding: BrandingPublicDto(
                  shortName: 'SJBIT Live Hub',
                  institutionName: 'SJBIT Engineering College',
                  address: 'Kengeri Satellite Campus',
                  accentColor: '#C49A45',
                ),
              ),
            ),
            exploreBannersProvider.overrideWith(
              (ref) async => const [
                ExploreCmsBanner(
                  id: 'cms-banner-1',
                  title: 'Convocation Hall Bookings Open',
                  body: 'Reserve early for December events.',
                  actionLabel: 'View venue',
                  actionRoute: '/venues/main-auditorium',
                ),
              ],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SJBIT Live Hub'), findsOneWidget);
      expect(find.text('Kengeri Satellite Campus'), findsOneWidget);
      expect(find.text('Convocation Hall Bookings Open'), findsOneWidget);
      expect(find.text('Reserve early for December events.'), findsOneWidget);

      await tester.tap(find.byTooltip('Dismiss announcement'));
      await tester.pumpAndSettle();

      expect(find.text('Convocation Hall Bookings Open'), findsNothing);
    });

    test('VenueMediaResolver avoids stock padding on live backend galleries and resolves local/remote avatars',
        () {
      final gallery = VenueMediaResolver.buildVenueGallery(
        slug: 'main-auditorium',
        name: 'Main Auditorium',
        useFakeApi: false,
        coverMedia: const VenueMediaDto(
          id: 'm1',
          kind: MediaKind.photo,
          thumbUrl: 'https://cdn.sjbit.edu.in/venues/aud_thumb.webp',
          cardUrl: 'https://cdn.sjbit.edu.in/venues/aud_card.webp',
          heroUrl: 'https://cdn.sjbit.edu.in/venues/aud_hero.webp',
          fullUrl: 'https://cdn.sjbit.edu.in/venues/aud_full.webp',
          blurhash: '',
          isCover: true,
        ),
      );
      expect(gallery.length, 1);
      expect(gallery.single.cardUrl, 'https://cdn.sjbit.edu.in/venues/aud_card.webp');

      final localAvatar = VenueMediaResolver.resolveAvatarProvider(
        useFakeApi: false,
        photoUrl: 'http://localhost:8000/public-media/avatar.jpg',
      );
      expect(localAvatar, isA<NetworkImage>());

      final relativeAvatar = VenueMediaResolver.resolveAvatarProvider(
        useFakeApi: false,
        photoUrl: '/public-media/avatar.jpg',
        originBaseUrl: 'https://venues.sjbit.edu.in',
      );
      expect(
        (relativeAvatar! as NetworkImage).url,
        'https://venues.sjbit.edu.in/public-media/avatar.jpg',
      );
    });

    testWidgets('VenueDetailPage displays FacilityDto.description and live cancellation tiers',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final prefs = await initMockPrefs();
      final customApi = FakeApi();

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          extraOverrides: [
            publicSettingsProvider.overrideWith(
              (ref) async => const PublicSettingsDto(
                institutionName: 'SJB Institute of Technology',
                advanceWindowDays: 30,
                minLeadHours: 24,
                maxDurationHours: 72,
                holdMinutes: 15,
                paymentDeadlineHours: 24,
                contactPhone: '+91 80 2861 2445',
                contactEmail: 'venues@sjbit.edu.in',
                aiCustomiserEnabled: true,
                instantBookingEnabled: true,
                maintenanceMode: false,
                cancellationTiers: [
                  {'min_hours_before': 240, 'refund_percent': 90},
                  {'min_hours_before': 72, 'refund_percent': 40},
                  {'min_hours_before': 0, 'refund_percent': 0},
                ],
              ),
            ),
            venueDetailProvider('main-auditorium').overrideWith(
              (ref) async {
                final base =
                    (await customApi.getVenueBySlug('main-auditorium')).getOrNull!;
                return VenueDetailBundle(
                  detail: VenueDetailDto(
                    summary: base.summary,
                    description: base.description,
                    rules: base.rules,
                    operatingHoursLabel: base.operatingHoursLabel,
                    cleaningFeePaise: base.cleaningFeePaise,
                    weekendSurchargePercent: base.weekendSurchargePercent,
                    media: base.media,
                    facilities: const [
                      FacilityDto(
                        id: 'fac-1',
                        name: '120-Ton Chiller AC',
                        iconKey: 'air_conditioning',
                        description: 'Dual redundant HVAC with digital zone control.',
                      ),
                    ],
                    addons: base.addons,
                  ),
                  extras: const VenueDetailExtras(),
                );
              },
            ),
          ],
          child: const VenueDetailPage(slug: 'main-auditorium'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Facilities'));
      await tester.tap(find.text('Facilities'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('120-Ton Chiller AC').last);
      await tester.tap(find.text('120-Ton Chiller AC').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Dual redundant HVAC with digital zone control.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Rules'));
      await tester.tap(find.text('Rules'));
      await tester.pumpAndSettle();
      expect(
        find.text('10 days or more before start: 90% rental refund'),
        findsOneWidget,
      );
      expect(
        find.text('3 days to 10 days before start: 40% rental refund'),
        findsOneWidget,
      );
    });

    test(
      'VenueMediaResolver ignores .local placeholders and puts isCover photo first',
      () {
        final gallery = VenueMediaResolver.buildVenueGallery(
          slug: 'csc-seminar-hall',
          name: 'CSC Seminar Hall',
          useFakeApi: false,
          coverMedia: const VenueMediaDto(
            id: 'fallback-csc',
            kind: MediaKind.photo,
            thumbUrl: 'https://assets.local/venues/csc_seminar_01@card.webp',
            cardUrl: 'https://assets.local/venues/csc_seminar_01@card.webp',
            heroUrl: 'https://assets.local/venues/csc_seminar_01.webp',
            fullUrl: 'https://assets.local/venues/csc_seminar_01.webp',
            blurhash: '',
            isCover: true,
          ),
          media: const [
            VenueMediaDto(
              id: 'm1',
              kind: MediaKind.photo,
              thumbUrl: 'https://sjb.example.com/public-media/workshop.webp',
              cardUrl: 'https://sjb.example.com/public-media/workshop.webp',
              heroUrl: 'https://sjb.example.com/public-media/workshop.webp',
              fullUrl: 'https://sjb.example.com/public-media/workshop.webp',
              blurhash: '',
            ),
            VenueMediaDto(
              id: 'm2',
              kind: MediaKind.photo,
              thumbUrl: 'https://sjb.example.com/public-media/ohr.webp',
              cardUrl: 'https://sjb.example.com/public-media/ohr.webp',
              heroUrl: 'https://sjb.example.com/public-media/ohr.webp',
              fullUrl: 'https://sjb.example.com/public-media/ohr.webp',
              blurhash: '',
              sortOrder: 1,
              isCover: true,
            ),
          ],
        );
        expect(gallery.map((g) => g.id).toList(), ['m2', 'm1']);
      },
    );
  });
}
