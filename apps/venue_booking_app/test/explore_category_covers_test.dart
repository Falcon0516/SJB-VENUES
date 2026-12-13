import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/explore/explore.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/app_bundled_image.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

import 'test_helpers.dart';

VenueSummaryDto _makeVenue({
  required String id,
  required String slug,
  required String name,
  required String category,
  VenueStatus status = VenueStatus.active,
  String thumbUrl = '',
  String cardUrl = '',
  String heroUrl = '',
  String fullUrl = '',
  MediaKind mediaKind = MediaKind.photo,
}) {
  return VenueSummaryDto(
    id: id,
    slug: slug,
    name: name,
    category: category,
    campusLocation: 'Campus Block · Level 1',
    capacity: 200,
    hourlyRatePaise: 200000,
    halfDayRatePaise: 800000,
    fullDayRatePaise: 1500000,
    bookingMode: BookingMode.request,
    status: status,
    rating: 4.8,
    reviewCount: 12,
    availableOnSelectedDate: true,
    coverMedia: VenueMediaDto(
      id: 'cover-$id',
      kind: mediaKind,
      thumbUrl: thumbUrl,
      cardUrl: cardUrl,
      heroUrl: heroUrl,
      fullUrl: fullUrl,
      blurhash: '',
      isCover: true,
    ),
  );
}

class _MutableFakeVenuesRepository implements VenuesRepository {
  _MutableFakeVenuesRepository(this.venues);

  List<VenueSummaryDto> venues;
  AppFailure? nextFailure;
  int listCallCount = 0;

  @override
  Future<Result<CursorPage<VenueSummaryDto>, AppFailure>> listVenues({
    String? query,
    String? category,
    int? minCapacity,
    DateTime? date,
    bool instantOnly = false,
  }) async {
    listCallCount++;
    if (nextFailure != null) {
      return Result.err(nextFailure!);
    }
    final q = query?.trim().toLowerCase() ?? '';
    final targetCat = category == null || category.trim().isEmpty
        ? null
        : normalizeExploreCategoryKey(category);

    final filtered = venues.where((v) {
      if (v.status != VenueStatus.active) return false;
      if (q.isNotEmpty &&
          !v.name.toLowerCase().contains(q) &&
          !v.category.toLowerCase().contains(q)) {
        return false;
      }
      if (targetCat != null &&
          targetCat != 'all' &&
          normalizeExploreCategoryKey(v.category) != targetCat) {
        return false;
      }
      if (instantOnly && v.bookingMode != BookingMode.instant) {
        return false;
      }
      return true;
    }).toList(growable: false);

    return Result.ok(
      CursorPage(items: filtered, totalCount: filtered.length),
    );
  }

  @override
  Future<Result<VenueDetailDto, AppFailure>> getVenueBySlug(String slug) async {
    return const Result.err(NotFoundFailure(message: 'Not needed in test'));
  }
}

Finder _horizontalCategoryPillFinder(String label) {
  final strip = find.byWidgetPredicate(
    (w) => w is ListView && w.scrollDirection == Axis.horizontal,
  );
  return find.ancestor(
    of: find.descendant(of: strip, matching: find.text(label)),
    matching: find.byType(InkWell),
  );
}

void main() {
  group('VenueMediaResolver & category cover resolution unit tests', () {
    test('isRealUploadedUrl rejects empty, asset://, assets/, and assets.local placeholders', () {
      expect(VenueMediaResolver.isRealUploadedUrl(''), isFalse);
      expect(VenueMediaResolver.isRealUploadedUrl('   '), isFalse);
      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'asset://assets/venues/main_auditorium_01@card.webp',
        ),
        isFalse,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'assets/categories/auditorium@card.webp',
        ),
        isFalse,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'https://assets.local/venues/csc_seminar_01@card.webp',
        ),
        isFalse,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'http://assets.local/venues/boardroom_01@card.webp',
        ),
        isFalse,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'assets.local/venues/gallery_01@card.webp',
        ),
        isFalse,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl('data:image/png;base64,AAAA'),
        isFalse,
      );

      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'https://cdn.sjbit.edu.in/venues/aud_thumb.webp',
        ),
        isTrue,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl(
          'http://localhost:8000/public-media/aud.webp',
        ),
        isTrue,
      );
      expect(
        VenueMediaResolver.isRealUploadedUrl('/public-media/aud.webp'),
        isTrue,
      );
    });

    test('resolveUploadedCoverUrl normalizes against originBaseUrl and respects useFakeApi', () {
      const relativeMedia = VenueMediaDto(
        id: 'm1',
        kind: MediaKind.photo,
        thumbUrl: 'https://assets.local/venues/placeholder_thumb.webp',
        cardUrl: '/public-media/aud_card.webp',
        heroUrl: 'http://localhost:8000/public-media/aud_hero.webp',
        fullUrl: '',
        blurhash: '',
      );

      expect(
        VenueMediaResolver.resolveUploadedCoverUrl(
          relativeMedia,
          useFakeApi: true,
          originBaseUrl: 'https://venues.sjbit.edu.in',
        ),
        isNull,
      );

      expect(
        VenueMediaResolver.resolveUploadedCoverUrl(
          relativeMedia,
          useFakeApi: false,
          originBaseUrl: 'https://venues.sjbit.edu.in',
        ),
        'https://venues.sjbit.edu.in/public-media/aud_card.webp',
      );

      const loopbackMedia = VenueMediaDto(
        id: 'm2',
        kind: MediaKind.photo,
        thumbUrl: 'http://localhost:8000/public-media/seminar_thumb.webp',
        cardUrl: '',
        heroUrl: '',
        fullUrl: '',
        blurhash: '',
      );
      expect(
        VenueMediaResolver.resolveUploadedCoverUrl(
          loopbackMedia,
          useFakeApi: false,
          originBaseUrl: 'https://venues.sjbit.edu.in',
        ),
        'https://venues.sjbit.edu.in/public-media/seminar_thumb.webp',
      );
    });

    test('resolveCategoryCoverUrls normalizes keys, skips inactive/placeholder venues, and selects "all" top active live venue', () {
      final venues = <VenueSummaryDto>[
        // Hidden venue must be ignored even though it appears first.
        _makeVenue(
          id: 'v-hidden',
          slug: 'hidden-aud',
          name: 'Hidden Hall',
          category: 'Auditorium',
          status: VenueStatus.hidden,
          thumbUrl: 'https://cdn.sjbit.edu.in/hidden.webp',
        ),
        // Maintenance venue must be ignored.
        _makeVenue(
          id: 'v-maint',
          slug: 'maint-gallery',
          name: 'Closed Gallery',
          category: 'Gallery',
          status: VenueStatus.maintenance,
          thumbUrl: 'https://cdn.sjbit.edu.in/maint.webp',
        ),
        // Top active venue has only placeholder cover -> skipped for "all" and "Gallery".
        _makeVenue(
          id: 'v-gallery-placeholder',
          slug: 'sjbit-gallery',
          name: 'SJBIT Gallery',
          category: 'Gallery',
          thumbUrl: 'asset://assets/venues/gallery_01@card.webp',
          cardUrl: 'https://assets.local/venues/gallery_01@card.webp',
        ),
        // First active venue WITH a live uploaded cover -> becomes "all" AND "Seminar hall" cover!
        _makeVenue(
          id: 'v-sem-1',
          slug: 'csc-seminar-hall',
          name: 'CSC Seminar Hall',
          category: 'seminar_hall',
          thumbUrl: '/public-media/csc_thumb.webp',
        ),
        // Second active venue in same category should not override first live cover.
        _makeVenue(
          id: 'v-sem-2',
          slug: 'dept-seminar-hall',
          name: 'Department Seminar Hall',
          category: 'Seminar Hall',
          thumbUrl: 'https://cdn.sjbit.edu.in/dept_sem_thumb.webp',
        ),
        // Boardroom synonym normalizes to Conference.
        _makeVenue(
          id: 'v-boardroom',
          slug: 'board-room',
          name: 'Executive Board Room',
          category: 'boardroom',
          cardUrl: 'https://cdn.sjbit.edu.in/boardroom_card.webp',
        ),
      ];

      final covers = resolveCategoryCoverUrls(
        venues: venues,
        originBaseUrl: 'https://venues.sjbit.edu.in',
      );

      expect(
        covers['all'],
        'https://venues.sjbit.edu.in/public-media/csc_thumb.webp',
      );
      expect(
        covers['Seminar hall'],
        'https://venues.sjbit.edu.in/public-media/csc_thumb.webp',
      );
      expect(
        covers['Conference'],
        'https://cdn.sjbit.edu.in/boardroom_card.webp',
      );
      // Categories with only placeholder or no active venues omit live URL -> bundled fallback.
      expect(covers.containsKey('Auditorium'), isFalse);
      expect(covers.containsKey('Gallery'), isFalse);
      expect(covers.containsKey('Sports'), isFalse);
      expect(covers.containsKey('Outdoor'), isFalse);

      // Direct lookup works with either UI or normalized key.
      expect(
        resolveCategoryCoverUrl(
          categoryKey: 'seminar_hall',
          venues: venues,
          originBaseUrl: 'https://venues.sjbit.edu.in',
        ),
        'https://venues.sjbit.edu.in/public-media/csc_thumb.webp',
      );
    });

    test('resolveCategoryCoverUrls returns empty map when useFakeApi is true', () {
      final venues = <VenueSummaryDto>[
        _makeVenue(
          id: 'v1',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'Auditorium',
          thumbUrl: 'https://cdn.sjbit.edu.in/main_thumb.webp',
        ),
      ];

      expect(
        resolveCategoryCoverUrls(venues: venues, useFakeApi: true),
        isEmpty,
      );
      expect(
        resolveCategoryCoverUrl(
          categoryKey: 'all',
          venues: venues,
          useFakeApi: true,
        ),
        isNull,
      );
    });
  });

  group('Explore category cover providers & offline cache', () {
    test('exploreCategoryCoverUrlsProvider persists under active filter/search, syncs appEnvProvider, and falls back offline', () async {
      final prefs = await initMockPrefs();
      final repo = _MutableFakeVenuesRepository([
        _makeVenue(
          id: 'v-aud',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'Auditorium',
          thumbUrl: '/public-media/aud_live.webp',
        ),
        _makeVenue(
          id: 'v-sem',
          slug: 'csc-seminar-hall',
          name: 'CSC Seminar Hall',
          category: 'seminar_hall',
          thumbUrl: 'https://cdn.sjbit.edu.in/seminar_live.webp',
        ),
        _makeVenue(
          id: 'v-gal',
          slug: 'sjbit-gallery',
          name: 'SJBIT Gallery',
          category: 'Gallery',
          thumbUrl: 'https://assets.local/venues/gallery_01@card.webp',
        ),
      ]);

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          venuesRepositoryProvider.overrideWithValue(repo),
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
              environment: AppEnvMode.production,
              authMode: AuthMode.firebase,
              useFakeApi: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(exploreAllActiveVenuesProvider.future);
      final initialCovers = container.read(exploreCategoryCoverUrlsProvider);
      expect(
        initialCovers['all'],
        'https://venues.sjbit.edu.in/public-media/aud_live.webp',
      );
      expect(
        initialCovers['Auditorium'],
        'https://venues.sjbit.edu.in/public-media/aud_live.webp',
      );
      expect(
        initialCovers['Seminar hall'],
        'https://cdn.sjbit.edu.in/seminar_live.webp',
      );
      expect(initialCovers.containsKey('Gallery'), isFalse);

      // Apply category filter and search query -> feed narrows, category covers remain intact.
      container.read(exploreFilterProvider.notifier).state =
          const ExploreFilterState(category: 'Gallery', query: 'SJBIT');
      final feed = await container.read(exploreFeedProvider.future);
      expect(feed.venues.map((v) => v.id), ['v-gal']);

      final coversUnderFilter = container.read(exploreCategoryCoverUrlsProvider);
      expect(coversUnderFilter, equals(initialCovers));

      // Simulate offline outage and invalidate -> restores from cached active venues.
      repo.nextFailure = const OfflineFailure();
      container.invalidate(exploreAllActiveVenuesProvider);
      final offlineVenues = await container.read(exploreAllActiveVenuesProvider.future);
      expect(offlineVenues.length, 3);
      expect(container.read(exploreCategoryCoverUrlsProvider), equals(initialCovers));

      // Restore online with updated cover and refresh.
      repo
        ..nextFailure = null
        ..venues = [
          _makeVenue(
            id: 'v-gal-new',
            slug: 'sjbit-gallery',
            name: 'SJBIT Gallery',
            category: 'Gallery',
            thumbUrl: 'https://cdn.sjbit.edu.in/gallery_new.webp',
          ),
        ];
      container.invalidate(exploreAllActiveVenuesProvider);
      await container.read(exploreAllActiveVenuesProvider.future);
      final refreshedCovers = container.read(exploreCategoryCoverUrlsProvider);
      expect(refreshedCovers['all'], 'https://cdn.sjbit.edu.in/gallery_new.webp');
      expect(
        refreshedCovers['Gallery'],
        'https://cdn.sjbit.edu.in/gallery_new.webp',
      );
    });
  });

  group('ExplorePage live category cover thumbnail widget tests', () {
    testWidgets(
        'renders live SjbNetworkImage covers, bundled fallbacks, and preserves covers while filtering and searching',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final prefs = await initMockPrefs({
        'sjb_splash_has_launched': true,
        'sjb_intro_seen': true,
      });

      final repo = _MutableFakeVenuesRepository([
        _makeVenue(
          id: 'v-aud',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'Auditorium',
          thumbUrl: '/public-media/aud_cover.webp',
        ),
        _makeVenue(
          id: 'v-sem',
          slug: 'csc-seminar-hall',
          name: 'CSC Seminar Hall',
          category: 'seminar_hall',
          thumbUrl: 'https://cdn.sjbit.edu.in/seminar_cover.webp',
        ),
        _makeVenue(
          id: 'v-gal',
          slug: 'sjbit-gallery',
          name: 'SJBIT Gallery',
          category: 'Gallery',
          thumbUrl: 'https://assets.local/venues/gallery_01@card.webp',
        ),
      ]);

      await tester.pumpWidget(
        buildTestRouterApp(
          prefs: prefs,
          env: const AppEnv(
            apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
            environment: AppEnvMode.production,
            authMode: AuthMode.firebase,
            useFakeApi: false,
          ),
          extraOverrides: [
            venuesRepositoryProvider.overrideWithValue(repo),
            exploreBannersProvider.overrideWith((ref) async => const []),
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
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      void assertCategoryCoversPresent() {
        // "All venues" uses top active venue's live uploaded cover.
        expect(
          find.descendant(
            of: _horizontalCategoryPillFinder('All venues'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is SjbNetworkImage &&
                  w.url == 'https://venues.sjbit.edu.in/public-media/aud_cover.webp',
            ),
          ),
          findsOneWidget,
        );
        // "Auditorium" uses its live uploaded cover.
        expect(
          find.descendant(
            of: _horizontalCategoryPillFinder('Auditorium'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is SjbNetworkImage &&
                  w.url == 'https://venues.sjbit.edu.in/public-media/aud_cover.webp',
            ),
          ),
          findsOneWidget,
        );
        // "Seminar hall" normalizes against 'seminar_hall' and uses its live cover.
        expect(
          find.descendant(
            of: _horizontalCategoryPillFinder('Seminar hall'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is SjbNetworkImage &&
                  w.url == 'https://cdn.sjbit.edu.in/seminar_cover.webp',
            ),
          ),
          findsOneWidget,
        );
        // "Gallery" rejects assets.local placeholder and falls back to bundled asset.
        expect(
          find.descendant(
            of: _horizontalCategoryPillFinder('Gallery'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is AppBundledImage &&
                  w.assetPath == 'assets/categories/gallery@card.webp',
            ),
          ),
          findsOneWidget,
        );
        // "Outdoor" has no venue and falls back to bundled asset.
        expect(
          find.descendant(
            of: _horizontalCategoryPillFinder('Outdoor'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is AppBundledImage &&
                  w.assetPath == 'assets/categories/outdoor@card.webp',
            ),
          ),
          findsOneWidget,
        );
      }

      assertCategoryCoversPresent();

      // Filter by Gallery -> Main Auditorium disappears from feed, yet all live
      // category thumbnails in the pill strip remain intact!
      await tester.tap(_horizontalCategoryPillFinder('Gallery'));
      await tester.pumpAndSettle();
      expect(find.text('SJBIT Gallery'), findsOneWidget);
      expect(find.text('Main Auditorium'), findsNothing);
      assertCategoryCoversPresent();

      // Search for a non-matching term -> empty state shows, yet all live
      // category thumbnails in the pill strip still remain intact!
      await tester.enterText(find.byType(TextField).first, 'Nonexistent');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('SJBIT Gallery'), findsNothing);
      assertCategoryCoversPresent();

      // Clear filters and verify pull-to-refresh reloads category thumbnails too.
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      repo.venues = [
        _makeVenue(
          id: 'v-aud',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'Auditorium',
          thumbUrl: 'https://cdn.sjbit.edu.in/aud_refreshed.webp',
        ),
        _makeVenue(
          id: 'v-gal',
          slug: 'sjbit-gallery',
          name: 'SJBIT Gallery',
          category: 'Gallery',
          thumbUrl: 'https://cdn.sjbit.edu.in/gallery_refreshed.webp',
        ),
      ];
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: _horizontalCategoryPillFinder('All venues'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is SjbNetworkImage &&
                w.url == 'https://cdn.sjbit.edu.in/aud_refreshed.webp',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _horizontalCategoryPillFinder('Gallery'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is SjbNetworkImage &&
                w.url == 'https://cdn.sjbit.edu.in/gallery_refreshed.webp',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        '"All venues" and category pills fall back to AppBundledImage when no venue has a live cover',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final prefs = await initMockPrefs({
        'sjb_splash_has_launched': true,
        'sjb_intro_seen': true,
      });

      final repo = _MutableFakeVenuesRepository([
        _makeVenue(
          id: 'v-aud',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'Auditorium',
          thumbUrl: 'asset://assets/venues/main_auditorium_01@card.webp',
        ),
        _makeVenue(
          id: 'v-sem',
          slug: 'csc-seminar-hall',
          name: 'CSC Seminar Hall',
          category: 'seminar_hall',
          thumbUrl: 'https://assets.local/venues/csc_seminar_01@card.webp',
        ),
      ]);

      await tester.pumpWidget(
        buildTestRouterApp(
          prefs: prefs,
          env: const AppEnv(
            apiBaseUrl: 'https://venues.sjbit.edu.in/api/v1',
            environment: AppEnvMode.production,
            authMode: AuthMode.firebase,
            useFakeApi: false,
          ),
          extraOverrides: [
            venuesRepositoryProvider.overrideWithValue(repo),
            exploreBannersProvider.overrideWith((ref) async => const []),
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
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: _horizontalCategoryPillFinder('All venues'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is AppBundledImage &&
                w.assetPath == 'assets/hero/intro_hero@card.webp',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _horizontalCategoryPillFinder('Auditorium'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is AppBundledImage &&
                w.assetPath == 'assets/categories/auditorium@card.webp',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _horizontalCategoryPillFinder('Seminar hall'),
          matching: find.byWidgetPredicate(
            (w) =>
                w is AppBundledImage &&
                w.assetPath == 'assets/categories/seminar_hall@card.webp',
          ),
        ),
        findsOneWidget,
      );
    });
  });
}
