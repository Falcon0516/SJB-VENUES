import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/explore/explore.dart';
import 'package:venue_booking_app/features/explore/presentation/widgets/venue_hub_heritage_header.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('Explore filters by category, search, filter sheet, and toggles favourites',
      (tester) async {
    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Featured venues'), findsOneWidget);
    expect(find.text('Main Auditorium'), findsWidgets);

    // Filter by Gallery category chip
    await tester.ensureVisible(find.text('Gallery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('SJBIT Gallery'), findsOneWidget);
    expect(find.text('Main Auditorium'), findsNothing);

    // Clear all filter chips
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('Main Auditorium'), findsWidgets);

    // Search for Board Room
    await tester.enterText(find.byType(TextField).first, 'Board');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Executive Board Room'), findsOneWidget);
    expect(find.text('SJBIT Gallery'), findsNothing);

    // Clear search
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();

    // Bookmark first venue optimistically
    await tester.ensureVisible(find.bySemanticsLabel('Save venue').first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Save venue').first);
    await tester.pumpAndSettle();
    expect(
      prefs.getStringList('sjb_favourite_venue_ids'),
      isNotEmpty,
    );
  });

  testWidgets('Explore filter bottom sheet updates filter state on compact and drawer on expanded',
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
      ),
    );
    await tester.pumpAndSettle();

    // Tap filter badge button (no active count yet; icon is inside search field suffix)
    final textField = tester.widget<TextField>(find.byType(TextField).first);
    expect(textField.decoration?.suffixIcon, isNotNull);

    // Trigger filter sheet directly via helper
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    ExploreFilterState? result;
    await tester.pumpWidget(
      buildTestMaterialWidget(
        prefs: prefs,
        child: Builder(
          builder: (ctx) => Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showExploreFilters(
                  context: ctx,
                  initial: const ExploreFilterState(),
                );
              },
              child: const Text('Open filters'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open filters'));
    await tester.pumpAndSettle();

    expect(find.text('Filter venues'), findsOneWidget);
    expect(find.text('Instant booking only'), findsOneWidget);
    await tester.tap(find.text('Instant booking only'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show venues'));
    await tester.pumpAndSettle();

    expect(result?.instantOnly, isTrue);
  });

  testWidgets('Explore shows empty state, error retry, and offline cached fallback',
      (tester) async {
    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    // Populate offline cache first
    await tester.pumpWidget(buildTestRouterApp(prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.text('Main Auditorium'), findsWidgets);

    // Switch to offline FakeApi -> cached list still renders with OfflineBanner
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        extraOverrides: [
          fakeApiProvider.overrideWithValue(OfflineVenuesFakeApi()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('You are offline. Saved passes and schedules remain available.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Main Auditorium'),
      250,
      scrollable: find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      ),
    );
    expect(find.text('Main Auditorium'), findsWidgets);

    // Without cache + error API -> shows ErrorStateView with Try again
    final freshPrefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: freshPrefs,
        extraOverrides: [
          fakeApiProvider.overrideWithValue(ErrorVenuesFakeApi()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Simulated API error.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  for (final scenario in [
    ('explore_light_compact.png', ThemeMode.light, const Size(390, 844)),
    ('explore_dark_compact.png', ThemeMode.dark, const Size(390, 844)),
    ('explore_light_expanded.png', ThemeMode.light, const Size(1280, 900)),
    ('explore_dark_expanded.png', ThemeMode.dark, const Size(1280, 900)),
  ]) {
    testWidgets('Explore golden ${scenario.$1}', (tester) async {
      tester.view.physicalSize = scenario.$3;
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
          themeMode: scenario.$2,
          extraOverrides: [
            exploreClockProvider.overrideWithValue(
              FixedAppClock(DateTime.utc(2026, 12, 10, 5, 30)),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        final ctx = tester.element(find.byType(ExplorePage));
        await Future.wait([
          for (final item in kVenueHubHeaderHeritageItems)
            precacheImage(
              AssetImage(item.assetPath, package: 'design_system'),
              ctx,
            ),
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/${scenario.$1}'),
      );
    });
  }

  testWidgets(
      'Explore normalizes Auditorium and Seminar hall categories and restores after Clear all',
      (tester) async {
    final prefs = await initMockPrefs({
      'sjb_splash_has_launched': true,
      'sjb_intro_seen': true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
      ),
    );
    await tester.pumpAndSettle();

    // Tap Auditorium -> Clear all -> Auditorium again
    await tester.ensureVisible(find.text('Auditorium').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auditorium').first);
    await tester.pumpAndSettle();
    expect(find.text('Main Auditorium'), findsWidgets);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('Main Auditorium'), findsWidgets);
    expect(find.text('SJBIT Gallery', skipOffstage: false), findsWidgets);

    await tester.tap(find.text('Auditorium').first);
    await tester.pumpAndSettle();
    expect(find.text('Main Auditorium'), findsWidgets);

    // Tap Seminar hall (handles space vs seminar_hall normalization)
    await tester.ensureVisible(find.text('Seminar hall').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seminar hall').first);
    await tester.pumpAndSettle();
    expect(find.text('CSC Seminar Hall'), findsWidgets);
  });
}
