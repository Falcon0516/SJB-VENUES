import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/features/venues/data/venue_detail_repository.dart';
import 'package:venue_booking_app/features/venues/domain/venue_detail_models.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_providers.dart';
import 'package:venue_booking_app/features/venues/presentation/widgets/venue_360_viewer.dart';

import 'test_helpers.dart';

void main() {
  test('resolveVenue360Spec maps all 5 campus 360 venues cleanly', () {
    final aud = resolveVenue360Spec(
      slug: 'main-auditorium',
      name: 'Main Auditorium',
    );
    expect(aud, isNotNull);
    expect(aud!.id, 'auditorium-360');
    expect(aud.framePathPrefix, 'assets/auditorium_360/frames/frame_');
    expect(aud.assetForFrame(1), 'assets/auditorium_360/frames/frame_001.webp');
    expect(aud.assetForFrame(181), 'assets/auditorium_360/frames/frame_001.webp');
    expect(aud.assetForFrame(0), 'assets/auditorium_360/frames/frame_180.webp');

    final gal = resolveVenue360Spec(
      slug: 'sjbit-gallery',
      name: 'SJBIT Gallery',
    );
    expect(gal, isNotNull);
    expect(gal!.id, 'sjb-gallery-360');
    expect(gal.framePathPrefix, 'assets/sjb_gallery_360/frames/frame_');
    expect(gal.frameExtension, '.webp');
    expect(gal.assetForFrame(1), 'assets/sjb_gallery_360/frames/frame_001.webp');
    expect(gal.assetForFrame(0), 'assets/sjb_gallery_360/frames/frame_180.webp');

    final sem = resolveVenue360Spec(
      slug: 'csc-seminar-hall',
      name: 'CSC Seminar Hall',
    );
    expect(sem?.id, 'csc-seminar-360');
    expect(
      sem?.framePathPrefix,
      'assets/csc_seminar_360/sjbit_seminar_hall_full360/frames/frame_',
    );

    final out = resolveVenue360Spec(
      slug: 'open-ground',
      name: 'Outdoor Ground',
      category: 'outdoor',
    );
    expect(out?.id, 'outdoor-360');
    expect(out?.framePathPrefix, 'assets/open_ground_360/frames/frame_');
    expect(out?.frameExtension, '.webp');
    expect(out?.assetForFrame(1), 'assets/open_ground_360/frames/frame_001.webp');
    expect(out?.assetForFrame(0), 'assets/open_ground_360/frames/frame_180.webp');

    final ind = resolveVenue360Spec(
      slug: 'indoor-stadium',
      name: 'Indoor Stadium',
      category: 'sports',
    );
    expect(ind?.id, 'indoor-stadium-360');
    expect(
      ind?.framePathPrefix,
      'assets/indoor_stadium_360/sjbit_indoor_badminton_complete_360_flutter/frames/frame_',
    );

    expect(
      resolveVenue360Spec(
        slug: 'board-room',
        name: 'Board Room',
      ),
      isNull,
    );
  });

  testWidgets(
      'Auditorium expanded showcase puts interactive 360 in 2nd slot, uses custom non-Material HUD icons, and wraps 360 on drag',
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

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/venues/main-auditorium',
        extraOverrides: [
          venueDetailClockProvider.overrideWithValue(
            FixedAppClock(DateTime.utc(2026, 12, 11, 7, 29)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HeroGallery), findsOneWidget);
    expect(find.text('360°'), findsOneWidget);
    await tester.tap(find.text('360°').first);
    await tester.pumpAndSettle();

    final canvas = find.byKey(const Key('venue-360-canvas-auditorium-360'));
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsOneWidget);

    await tester.drag(canvas, const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsNothing);
    expect(
      find.textContaining(RegExp(r'^360° · \d+°$')),
      findsOneWidget,
    );

    await tester.drag(canvas, const Offset(-520, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^360° · \d+°$')),
      findsOneWidget,
    );

    // Open fullscreen 360 viewer and verify every control renders without Material Icons font.
    await tester.tap(find.text('Drag for 360° · Expand'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    expect(find.bySemanticsLabel('Close 360° viewer'), findsOneWidget);
    expect(find.bySemanticsLabel('Zoom in'), findsOneWidget);
    expect(find.bySemanticsLabel('Zoom out'), findsOneWidget);
    expect(find.bySemanticsLabel('Reset 360° view'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Venue360Viewer),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );

    await tester.tap(find.bySemanticsLabel('Close 360° viewer'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets(
      'Open Ground showcase puts converted 360 WebP preview in 2nd slot and wraps smoothly on drag',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/venues/open-ground',
        extraOverrides: [
          venueDetailClockProvider.overrideWithValue(
            FixedAppClock(DateTime.utc(2026, 12, 11, 7, 29)),
          ),
          venueDetailProvider('open-ground').overrideWith((ref) async {
            final base = (await ref
                    .watch(venueDetailRepositoryProvider)
                    .fetchVenueDetail('indoor-stadium'))
                .getOrNull!;
            final s = base.detail.summary;
            final summary = VenueSummaryDto(
              id: 'ven-open-ground',
              slug: 'open-ground',
              name: 'Open Ground',
              category: 'outdoor',
              campusLocation: s.campusLocation,
              capacity: s.capacity,
              hourlyRatePaise: s.hourlyRatePaise,
              halfDayRatePaise: s.halfDayRatePaise,
              fullDayRatePaise: s.fullDayRatePaise,
              bookingMode: s.bookingMode,
              status: s.status,
              rating: s.rating,
              reviewCount: s.reviewCount,
              availableOnSelectedDate: s.availableOnSelectedDate,
              coverMedia: s.coverMedia,
              tags: s.tags,
            );
            return VenueDetailBundle(
              detail: VenueDetailDto(
                summary: summary,
                description: base.detail.description,
                rules: base.detail.rules,
                operatingHoursLabel: base.detail.operatingHoursLabel,
                cleaningFeePaise: base.detail.cleaningFeePaise,
                weekendSurchargePercent: base.detail.weekendSurchargePercent,
                media: base.detail.media,
                facilities: base.detail.facilities,
                addons: base.detail.addons,
                needsPrincipalAlways: base.detail.needsPrincipalAlways,
              ),
              extras: base.extras,
            );
          }),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('360°'), findsOneWidget);
    await tester.tap(find.text('360°').first);
    await tester.pumpAndSettle();

    final canvas = find.byKey(const Key('venue-360-canvas-outdoor-360'));
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsOneWidget);

    await tester.drag(canvas, const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsNothing);
    expect(find.textContaining(RegExp(r'^360° · \d+°$')), findsOneWidget);
  });

  testWidgets(
      'Auditorium compact showcase mounts 360 preview in 2nd slot and locks outer swipe',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/venues/main-auditorium',
        extraOverrides: [
          venueDetailClockProvider.overrideWithValue(
            FixedAppClock(DateTime.utc(2026, 12, 11, 7, 29)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('360°'), findsOneWidget);
    await tester.tap(find.text('360°').first);
    await tester.pumpAndSettle();

    final canvas = find.byKey(const Key('venue-360-canvas-auditorium-360'));
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsOneWidget);

    await tester.drag(canvas, const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Previous photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 / '), findsOneWidget);
  });

  testWidgets(
      'SJBIT Gallery showcase puts interactive 360 in 2nd slot with smooth full horizontal rotation',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/venues/sjbit-gallery',
        extraOverrides: [
          venueDetailClockProvider.overrideWithValue(
            FixedAppClock(DateTime.utc(2026, 12, 11, 7, 29)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('360°'), findsOneWidget);
    await tester.tap(find.text('360°').first);
    await tester.pumpAndSettle();

    final canvas = find.byKey(const Key('venue-360-canvas-sjb-gallery-360'));
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsOneWidget);

    await tester.drag(canvas, const Offset(-190, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsNothing);
    expect(find.textContaining(RegExp(r'^360° · \d+°$')), findsOneWidget);
  });

  test('VenueDetailRepository assigns distinct venue walkthrough videos', () {
    VenueSummaryDto makeSummary(String slug, String name, String category) {
      return VenueSummaryDto(
        id: slug,
        slug: slug,
        name: name,
        category: category,
        campusLocation: 'SJBIT Campus',
        capacity: 100,
        hourlyRatePaise: 100000,
        halfDayRatePaise: 300000,
        fullDayRatePaise: 500000,
        bookingMode: BookingMode.request,
        status: VenueStatus.active,
        rating: 4.8,
        reviewCount: 10,
        availableOnSelectedDate: true,
        coverMedia: VenueMediaDto(
          id: 'cover-$slug',
          kind: MediaKind.photo,
          thumbUrl: '',
          cardUrl: '',
          heroUrl: '',
          fullUrl: '',
          blurhash: r'L57$o^~q00IU-;x[?bs:00?bM{of',
          isCover: true,
        ),
      );
    }

    expect(
      VenueDetailRepository.resolveDefaultWalkthroughVideo(
        makeSummary('main-auditorium', 'Main Auditorium', 'auditorium'),
      ),
      'asset://assets/videos/SJBAuditorium02_background.mp4',
    );
    expect(
      VenueDetailRepository.resolveDefaultWalkthroughVideo(
        makeSummary('open-ground', 'Open Ground', 'outdoor'),
      ),
      'asset://assets/videos/SJBIT_OpenGround02_360_bg.mp4',
    );
    expect(
      VenueDetailRepository.resolveDefaultWalkthroughVideo(
        makeSummary('sjbit-gallery', 'SJBIT Gallery', 'gallery'),
      ),
      'asset://assets/videos/SJBIT_Gallery_Full360_42s_1080p.mp4',
    );
    expect(
      VenueDetailRepository.resolveDefaultWalkthroughVideo(
        makeSummary('csc-seminar-hall', 'CSC Seminar Hall', 'seminar_hall'),
      ),
      'asset://assets/videos/sjbit_seminar_hall_360.mp4',
    );
    expect(
      VenueDetailRepository.resolveDefaultWalkthroughVideo(
        makeSummary('indoor-stadium', 'Indoor Stadium', 'sports'),
      ),
      'asset://assets/videos/sjbit_indoor_badminton_full360.mp4',
    );
    expect(
      VenueDetailRepository.resolveDefaultWalkthroughVideo(
        makeSummary('board-room', 'Board Room', 'conference'),
      ),
      'asset://assets/videos/SJBIT_Trust_Office_Lobby_360_Tour_10s_1080p.mp4',
    );
  });

  testWidgets(
      'Overview opens venue walkthrough video and embedded campus 360 aerial video for every venue',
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

    Future<void> verifyVenueVideos(
      String route,
      String expectedWalkthroughAsset,
    ) async {
      await tester.pumpWidget(
        buildTestRouterApp(
          prefs: prefs,
          initialLocation: route,
          extraOverrides: [
            venueDetailClockProvider.overrideWithValue(
              FixedAppClock(DateTime.utc(2026, 12, 11, 7, 29)),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final walkthroughBtn = find.text('Venue walk-through');
      await tester.ensureVisible(walkthroughBtn);
      await tester.tap(walkthroughBtn);
      await tester.pumpAndSettle();

      final walkthroughFinder =
          find.byKey(const Key('venue-walkthrough-video-player'));
      final walkthroughPlayer = tester.widget<AtriumAssetVideoPlayer>(
        walkthroughFinder,
      );
      expect(walkthroughPlayer.assetPath, expectedWalkthroughAsset);

      Navigator.of(tester.element(walkthroughFinder)).pop();
      await tester.pumpAndSettle();

      final campusBtn = find.text('360° campus view');
      await tester.ensureVisible(campusBtn);
      await tester.tap(campusBtn);
      await tester.pumpAndSettle();

      final campusFinder =
          find.byKey(const Key('campus-360-aerial-video-player'));
      final campusPlayer = tester.widget<AtriumAssetVideoPlayer>(
        campusFinder,
      );
      expect(
        campusPlayer.assetPath,
        VenueDetailRepository.campusAerial360VideoAssetPath,
      );

      Navigator.of(tester.element(campusFinder)).pop();
      await tester.pumpAndSettle();
    }

    await verifyVenueVideos(
      '/venues/main-auditorium',
      'assets/videos/SJBAuditorium02_background.mp4',
    );
    await verifyVenueVideos(
      '/venues/board-room',
      'assets/videos/SJBIT_Trust_Office_Lobby_360_Tour_10s_1080p.mp4',
    );
  });
}
