import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_page.dart';

import 'test_helpers.dart';

void main() {
  testWidgets(
      'End-to-end flow: launch splash -> skip -> intro -> browse explore -> open venue -> change add-on quantity -> live total updates',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await initMockPrefs();

    // 1. Launch app at /splash
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/splash',
        reduceMotion: false,
      ),
    );
    await tester.pump();

    // 2. Skip splash after 0.8 s
    await tester.pump(const Duration(milliseconds: 900));
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 3. Advance past Intro
    expect(find.text('Get started'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    // 4. Browse Explore and open Main Auditorium
    expect(find.text('Featured venues'), findsOneWidget);
    await tester.ensureVisible(find.text('Main Auditorium').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Auditorium').first);
    await tester.pumpAndSettle();

    expect(find.text('Check availability'), findsOneWidget);

    // Record VenueStickyPriceBar total before changing add-ons
    final stickyBarBefore =
        tester.widget<VenueStickyPriceBar>(find.byType(VenueStickyPriceBar));
    final initialTotalPaise = stickyBarBefore.totalPaise;

    // 5. Switch to Add-ons tab and increase quantity of chairs (₹25)
    await tester.ensureVisible(find.text('Add-ons'));
    await tester.tap(find.text('Add-ons'));
    await tester.pumpAndSettle();
    final plusFinder = find.bySemanticsLabel('Increase quantity').first;
    await tester.ensureVisible(plusFinder);
    await tester.pumpAndSettle();
    await tester.tap(plusFinder);
    await tester.pumpAndSettle();

    // 6. Verify live VenueStickyPriceBar total increased
    final stickyBarAfter =
        tester.widget<VenueStickyPriceBar>(find.byType(VenueStickyPriceBar));
    expect(stickyBarAfter.totalPaise, greaterThan(initialTotalPaise));

    // 7. Tap Check availability to hand off to live BookingFlowPage with prefilled params
    await tester.tap(find.text('Check availability'));
    await tester.pumpAndSettle();
    expect(find.text('Book Main Auditorium'), findsOneWidget);
    expect(find.text('Step 1 of 4'), findsOneWidget);

    // Advance to Step 2 (Add-ons) and verify prefilled add-on quantity persisted
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('Extra banquet chairs'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });
}
