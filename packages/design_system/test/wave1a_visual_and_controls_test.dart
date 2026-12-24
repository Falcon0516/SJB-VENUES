import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _wrap(
  Widget child, {
  ThemeMode mode = ThemeMode.light,
  bool isDesktop = false,
  bool reduceMotion = false,
}) {
  return MotionPreferencesScope(
    preferences: MotionPreferences(reduceMotion: reduceMotion),
    child: MaterialApp(
      theme: AppTheme.light(isDesktop: isDesktop),
      darkTheme: AppTheme.dark(isDesktop: isDesktop),
      themeMode: mode,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  test('Light and dark contrast ratios, disabled opacity, and asset catalog meet targets', () {
    const light = AppColors.light;
    const dark = AppColors.dark;

    expect(_contrastRatio(light.ink, light.ivory50), greaterThanOrEqualTo(12.0));
    expect(
      _contrastRatio(light.inkMuted, light.ivory50),
      greaterThanOrEqualTo(7.2),
    );
    expect(
      _contrastRatio(light.inkMuted, light.surface),
      greaterThanOrEqualTo(7.2),
    );
    expect(
      _contrastRatio(light.brassInk, light.ivory50),
      greaterThanOrEqualTo(5.3),
    );
    expect(
      _contrastRatio(light.brassInk, light.surface),
      greaterThanOrEqualTo(5.3),
    );
    expect(
      _contrastRatio(light.warningInk, light.warningSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(light.successInk, light.successSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(_contrastRatio(dark.ink, dark.surface), greaterThanOrEqualTo(10.0));
    expect(
      _contrastRatio(dark.brassInk, dark.surface),
      greaterThanOrEqualTo(7.0),
    );
    expect(AppColors.disabledOpacity, greaterThanOrEqualTo(0.50));

    final lightTheme = AppTheme.light();
    expect(lightTheme.textTheme.bodyMedium?.fontFamily, 'packages/design_system/Inter');
    expect(
      lightTheme.textTheme.displayLarge?.fontVariations,
      containsAll(const [
        FontVariation('SOFT', 45),
        FontVariation('WONK', 0),
      ]),
    );

    final portraitFrames = AppDecorAssets.splashFramePaths(isLandscape: false);
    expect(portraitFrames.length, 120);
    expect(
      portraitFrames.first,
      'packages/design_system/assets/splash/frames_portrait/frame_001.webp',
    );
    expect(
      portraitFrames.last,
      'packages/design_system/assets/splash/frames_portrait/frame_120.webp',
    );
    expect(
      AppDecorAssets.warmLimestoneMatte.fullPath,
      'assets/decor/surfaces/warm_limestone_matte.webp',
    );
    expect(
      AppDecorAssets.navyAnodisedMatte.fullPath,
      'assets/decor/surfaces/navy_anodised_matte.webp',
    );
    expect(
      AppDecorAssets.champagneBrassSatin.fullPath,
      'assets/decor/surfaces/champagne_brass_satin.webp',
    );
    expect(
      AppDecorAssets.customiserBlueprintThumb.fullPath,
      'assets/brand/customiser_blueprint_thumb.webp',
    );
  });

  testWidgets('PlasterCard propagates dark surface context so MatchGauge uses onNavy text',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PlasterCard(
          showWindowLight: true,
          child: MatchGauge(percentage: 92),
        ),
        reduceMotion: true,
      ),
    );
    await tester.pumpAndSettle();

    final textWidget = tester.widget<Text>(find.text('92%'));
    expect(textWidget.style?.color, AppColors.light.onNavy);
  });

  testWidgets('AddonRow supports tap callback, stock/included pills, and minQuantity stepping',
      (tester) async {
    var tapped = 0;
    var qty = 0;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => Padding(
            padding: const EdgeInsets.all(16),
            child: AddonRow(
              title: 'Banquet chairs',
              description: 'Cushioned stacking chairs',
              unitPricePaise: 2500,
              unitLabel: 'chair',
              stockBadge: '120 left',
              isIncluded: true,
              minQuantity: 10,
              maxQuantity: 200,
              quantity: qty,
              onTap: () => tapped++,
              onQuantityChanged: (next) => setState(() => qty = next),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Included'), findsOneWidget);
    expect(find.text('120 left'), findsOneWidget);

    await tester.tap(find.text('Banquet chairs'));
    await tester.pump();
    expect(tapped, 1);

    await tester.tap(find.bySemanticsLabel('Increase quantity'));
    await tester.pumpAndSettle();
    expect(qty, 10);

    await tester.tap(find.bySemanticsLabel('Decrease quantity'));
    await tester.pumpAndSettle();
    expect(qty, 0);
  });

  testWidgets('QuantityFlipStepper supports quick presets and direct numeric input popover',
      (tester) async {
    var qty = 0;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => Center(
            child: QuantityFlipStepper(
              value: qty,
              max: 300,
              unitPricePaise: 2500,
              onChanged: (next) => setState(() => qty = next),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('+100'));
    await tester.pumpAndSettle();
    expect(qty, 100);

    await tester.tap(find.bySemanticsLabel('Quantity 100. Tap to enter exact number'));
    await tester.pumpAndSettle();
    expect(find.text('Set quantity'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '250');
    await tester.pump();
    expect(find.text('₹6,250'), findsOneWidget);

    await tester.tap(find.text('Apply quantity'));
    await tester.pumpAndSettle();
    expect(qty, 250);

    // Tap-outside commits clamped value
    await tester.tap(find.bySemanticsLabel('Quantity 250. Tap to enter exact number'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '999');
    await tester.pump();
    // Clamped to max 300 automatically
    expect(find.text('300'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(qty, 300);

    // Hold-to-repeat on minus decrements multiple steps cleanly
    final minusFinder = find.bySemanticsLabel('Decrease quantity');
    final gesture = await tester.startGesture(tester.getCenter(minusFinder));
    await tester.pump(const Duration(milliseconds: 650));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(qty, lessThan(299));
  });

  testWidgets('AppDialog renders mandatory top-right close button that dismisses',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => AppPrimaryButton(
            label: 'Open dialog',
            onPressed: () => AppDialog.show<void>(
              context,
              title: 'Event details',
              body: const Text('Review details below.'),
              actions: const [],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Event details'), findsOneWidget);
    expect(find.byTooltip('Close dialog'), findsOneWidget);

    await tester.tap(find.byTooltip('Close dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Event details'), findsNothing);
  });

  testWidgets(
      'AdaptiveScaffold staff mode exposes Sign out across compact, medium tablet, and expanded desktop',
      (tester) async {
    var signOuts = 0;
    var selected = 0;
    const destinations = [
      AdaptiveNavDestination(icon: AppIcons.dashboard, label: 'Overview'),
      AdaptiveNavDestination(icon: AppIcons.inbox, label: 'Requests', badgeCount: 3),
      AdaptiveNavDestination(icon: AppIcons.calendar, label: 'Calendar'),
      AdaptiveNavDestination(icon: AppIcons.venueAdmin, label: 'Venues'),
      AdaptiveNavDestination(icon: AppIcons.reports, label: 'Reports'),
      AdaptiveNavDestination(icon: AppIcons.usersAdmin, label: 'Users'),
    ];

    // 1. Compact phone (390x844): top compact bar + More sheet with all destinations & Sign out
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      _wrap(
        AdaptiveScaffold(
          mode: AdaptiveNavigationMode.staff,
          destinations: destinations,
          selectedIndex: selected,
          staffRoleBadge: 'Principal',
          userDisplayName: 'Dr. Mahendra Prashanth',
          onSignOut: () => signOuts++,
          onDestinationSelected: (i) => selected = i,
          body: const Center(child: Text('Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Principal'), findsOneWidget);
    expect(find.byKey(const ValueKey('staff-compact-more')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('staff-compact-more')));
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Users'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('staff-more-sign-out')));
    await tester.pumpAndSettle();
    expect(signOuts, 1);

    // 2. Medium tablet (800x1024): top bar + RailNav bottom Sign out button
    tester.view.physicalSize = const Size(800, 1024);
    await tester.pumpWidget(
      _wrap(
        AdaptiveScaffold(
          mode: AdaptiveNavigationMode.staff,
          destinations: destinations,
          selectedIndex: selected,
          staffRoleBadge: 'Principal',
          userDisplayName: 'Dr. Mahendra Prashanth',
          onSignOut: () => signOuts++,
          onDestinationSelected: (i) => selected = i,
          body: const Center(child: Text('Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Principal'), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-sign-out')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rail-sign-out')));
    await tester.pump();
    expect(signOuts, 2);

    // 3. Expanded desktop (1280x800): StaffSidebar bottom user card + Sign out
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      _wrap(
        AdaptiveScaffold(
          mode: AdaptiveNavigationMode.staff,
          destinations: destinations,
          selectedIndex: selected,
          staffRoleBadge: 'Principal',
          userDisplayName: 'Dr. Mahendra Prashanth',
          userRoleLabel: 'Principal Approver',
          onSignOut: () => signOuts++,
          onDestinationSelected: (i) => selected = i,
          body: const Center(child: Text('Body')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dr. Mahendra Prashanth'), findsOneWidget);
    expect(find.byKey(const ValueKey('sidebar-sign-out')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sidebar-sign-out')));
    await tester.pump();
    expect(signOuts, 3);
  });

  testWidgets('SplashSequence uses 2800ms/900ms timings and supports backdropMotionBuilder',
      (tester) async {
    expect(
      SplashController().totalDuration,
      const Duration(milliseconds: 2800),
    );
    expect(
      SplashController(isRepeatLaunch: true).totalDuration,
      const Duration(milliseconds: 900),
    );

    var completed = false;
    await tester.pumpWidget(
      _wrap(
        SplashSequence(
          backdropMotionBuilder: (_, progress) => SizedBox(
            key: const ValueKey('custom-splash-backdrop'),
            width: 100 + progress * 10,
          ),
          onComplete: () => completed = true,
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('custom-splash-backdrop')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2800));
    expect(completed, isTrue);
  });
}
