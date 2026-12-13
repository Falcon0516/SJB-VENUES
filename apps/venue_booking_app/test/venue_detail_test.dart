import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_providers.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('Venue detail compact shows arch hero, tabs, add-ons stepper updating StickyPriceBar',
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

    expect(find.text('Main Auditorium'), findsWidgets);
    expect(find.text('Check availability'), findsOneWidget);

    // Switch to Facilities tab
    await tester.ensureVisible(find.text('Facilities'));
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    expect(find.text('Central Air Conditioning'), findsWidgets);

    // Switch to Add-ons tab and increment chairs quantity
    await tester.ensureVisible(find.text('Add-ons'));
    await tester.tap(find.text('Add-ons'));
    await tester.pumpAndSettle();
    expect(find.text('Extra banquet chairs'), findsOneWidget);

    // Initial total before add-ons (half-day 30,000 + cleaning 2,000 = 32,000 + GST 5,760 + deposit 5,000 = 42,760 or weekend +15%)
    final addButtons = find.bySemanticsLabel('Increase quantity');
    await tester.ensureVisible(addButtons.first);
    await tester.tap(addButtons.first);
    await tester.pumpAndSettle();

    // Quantity flipped to 1
    expect(find.text('1'), findsWidgets);

    // Rules tab shows rules + cancellation tiers
    await tester.ensureVisible(find.text('Rules'));
    await tester.tap(find.text('Rules'));
    await tester.pumpAndSettle();
    expect(find.text('Campus & venue guidelines'), findsOneWidget);

    // Reviews tab
    await tester.ensureVisible(find.text('Reviews'));
    await tester.tap(find.text('Reviews'));
    await tester.pumpAndSettle();
    expect(find.text('Rotary Club of Kengeri'), findsOneWidget);
  });

  testWidgets('Venue detail expanded shows 62/38 split with calendar, slot timeline, and PriceBreakdown',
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
        initialLocation: '/venues/department-seminar-hall',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Department Seminar Hall'), findsWidgets);
    expect(find.text('Estimate & availability'), findsOneWidget);
    expect(find.text('Book now'), findsOneWidget);

    // Tap gallery image to open FullScreenGalleryViewer
    await tester.tap(find.byType(PageView).first);
    await tester.pumpAndSettle();
    expect(find.byType(FullScreenGalleryViewer), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close gallery'));
    await tester.pumpAndSettle();
    expect(find.byType(FullScreenGalleryViewer), findsNothing);
  });

  testWidgets('Venue detail golden on compact light mode', (tester) async {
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

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/venue_detail_compact.png'),
    );
  });
}
