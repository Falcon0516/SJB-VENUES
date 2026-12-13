import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_providers.dart';
import 'package:venue_booking_app/features/venues/presentation/widgets/venue_360_viewer.dart';

import 'test_helpers.dart';

void main() {
  test('resolveVenue360Spec maps auditorium and gallery slugs cleanly', () {
    final aud = resolveVenue360Spec(
      slug: 'main-auditorium',
      name: 'Main Auditorium',
    );
    expect(aud, isNotNull);
    expect(aud!.id, 'auditorium-360');
    expect(aud.framePathPrefix, 'assets/auditorium_360/frames/frame_');
    expect(aud.assetForFrame(1), 'assets/auditorium_360/frames/frame_001.webp');
    expect(aud.assetForFrame(361), 'assets/auditorium_360/frames/frame_001.webp');
    expect(aud.assetForFrame(0), 'assets/auditorium_360/frames/frame_360.webp');

    final gal = resolveVenue360Spec(
      slug: 'sjbit-gallery',
      name: 'SJBIT Gallery',
    );
    expect(gal, isNotNull);
    expect(gal!.id, 'sjb-gallery-360');
    expect(gal.framePathPrefix, 'assets/sjb_gallery_360/frames/frame_');
    expect(gal.frameExtension, '.jpg');
    expect(gal.assetForFrame(1), 'assets/sjb_gallery_360/frames/frame_001.jpg');
    expect(gal.assetForFrame(0), 'assets/sjb_gallery_360/frames/frame_360.jpg');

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
    expect(
      out?.framePathPrefix,
      'assets/open_ground_360/SJBIT_OpenGround02_full360/frames/frame_',
    );

    final ind = resolveVenue360Spec(
      slug: 'indoor-stadium',
      name: 'Indoor Stadium',
      category: 'sports',
    );
    expect(ind?.id, 'indoor-stadium-360');
    expect(
      ind?.framePathPrefix,
      'assets/indoor_stadium_360/sjbit_indoor_badminton_full360_flutter/frames/frame_',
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
      'Auditorium expanded showcase puts interactive 360 in 2nd slot and wraps full 360 on horizontal drag',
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

    // 2nd thumbnail pill is the 360° view; tapping it activates 2nd showcase slide.
    expect(find.byType(HeroGallery), findsOneWidget);
    expect(find.text('360°'), findsOneWidget);
    await tester.tap(find.text('360°').first);
    await tester.pumpAndSettle();

    final canvas = find.byKey(const Key('venue-360-canvas-auditorium-360'));
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsOneWidget);

    // Drag left across ~half of the viewport to advance smoothly without PageView leaving slot 2.
    await tester.drag(canvas, const Offset(-260, 0));
    await tester.pumpAndSettle();

    // Still on 2nd slot (canvas still visible) and angle moved smoothly past 0°.
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsNothing);
    expect(
      find.textContaining(RegExp(r'^360° · \d+°$')),
      findsOneWidget,
    );

    // Drag further across full width to verify seamless wrap-around past 360°.
    await tester.drag(canvas, const Offset(-520, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^360° · \d+°$')),
      findsOneWidget,
    );

    // Open fullscreen 360 viewer and close it cleanly.
    await tester.tap(find.text('Drag for 360° · Expand'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsOneWidget);
    expect(find.bySemanticsLabel('Close 360° viewer'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close 360° viewer'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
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

    // Compact hero renders the 360° thumbnail pill in slot #2.
    expect(find.text('360°'), findsOneWidget);
    await tester.tap(find.text('360°').first);
    await tester.pumpAndSettle();

    final canvas = find.byKey(const Key('venue-360-canvas-auditorium-360'));
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsOneWidget);

    // Drag horizontally on mobile: spins the auditorium cleanly while remaining on slot #2.
    await tester.drag(canvas, const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(canvas, findsOneWidget);
    expect(find.text('360° · 0°'), findsNothing);

    // Previous photo button returns cleanly to slide #1.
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
}
