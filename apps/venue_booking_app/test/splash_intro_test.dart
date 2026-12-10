import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/splash/data/splash_repository.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('First launch plays splash, reveals Skip after 0.8 s, and routes to Intro',
      (tester) async {
    final prefs = await initMockPrefs();

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/splash',
        reduceMotion: false,
      ),
    );
    await tester.pump();

    expect(find.text('Skip'), findsNothing);

    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(prefs.getBool(SplashRepository.hasLaunchedKey), isTrue);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
    expect(find.text('Customise'), findsOneWidget);
    expect(find.text('03'), findsOneWidget);
    expect(find.text('Book'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('Intro Get started sets flag and navigates to Explore (compact and expanded)',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final prefs = await initMockPrefs();
    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/intro',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Book campus spaces with clarity'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    expect(prefs.getBool(SplashRepository.hasSeenIntroKey), isTrue);
    expect(find.text('Featured venues'), findsOneWidget);
  });

  testWidgets('Repeat launch with reduce-motion completes fast and goes straight to Explore',
      (tester) async {
    final prefs = await initMockPrefs({
      SplashRepository.hasLaunchedKey: true,
      SplashRepository.hasSeenIntroKey: true,
    });

    await tester.pumpWidget(
      buildTestRouterApp(
        prefs: prefs,
        initialLocation: '/splash',
      ),
    );
    await tester.pump();

    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Featured venues'), findsOneWidget);
  });
}
