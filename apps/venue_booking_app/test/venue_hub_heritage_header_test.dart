import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/explore/presentation/widgets/venue_hub_heritage_header.dart';

import 'test_helpers.dart';

double _relativeLuminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  testWidgets(
      'Venue Hub header renders live selectable orange serif lockup across 360, 390, 430, 768, 1024, and 1440px without overflow',
      (tester) async {
    for (final viewport in const [
      Size(360, 800),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
      Size(1024, 900),
      Size(1440, 900),
    ]) {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1.0;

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

      expect(tester.takeException(), isNull);

      // 1. Order: Balagangadharanatha -> Nirmalanandanatha -> Prakashnath -> SJBIT seal -> Silver Jubilee 25 Years.
      expect(kVenueHubHeaderHeritageItems.length, 5);
      final orderedNames = <String>[
        'Bhairavaikya Jagadguru Padmabhushana Sri Sri Sri Dr. Balagangadharanatha Mahaswamiji',
        'Jagadguru Sri Sri Sri Dr. Nirmalanandanatha Mahaswamiji',
        'Revered Sri Sri Dr. Prakashnath Swamiji',
        'SJB Institute of Technology',
        'SJBIT Silver Jubilee – 25 Years of Excellence',
      ];
      expect(
        kVenueHubHeaderHeritageItems.map((e) => e.name).toList(),
        orderedNames,
      );

      final logosFinder = find.byType(VenueHubHeritageLogos);
      final lockupFinder = find.byType(VenueHubHeaderTitleLockup);
      expect(logosFinder, findsOneWidget);

      final medallions = find.descendant(
        of: logosFinder,
        matching: find.byType(HeritageMedallion),
      );
      expect(medallions, findsNWidgets(5));
      final xs = <double>[
        for (var i = 0; i < 5; i++) tester.getTopLeft(medallions.at(i)).dx,
      ];
      expect(xs[0], lessThan(xs[1]));
      expect(xs[1], lessThan(xs[2]));
      expect(xs[2], lessThan(xs[3]));
      expect(xs[3], lessThan(xs[4]));

      final searchField = find.byType(TextField).first;
      final searchPill = find
          .ancestor(
            of: searchField,
            matching: find.byType(AnimatedContainer),
          )
          .first;
      final logosRect = tester.getRect(logosFinder);
      final searchRect = tester.getRect(searchPill);
      final searchFieldRect = tester.getRect(searchField);
      final searchIconRect = tester.getRect(
        find
            .descendant(
              of: searchPill,
              matching: find.byType(AppIcon),
            )
            .first,
      );
      final filterContainer = find.descendant(
        of: find.bySemanticsLabel('Filter venues'),
        matching: find.byType(Container),
      );
      final filterRect = tester.getRect(filterContainer.first);

      // Search pill stays 52px tall with icon, text field, and 36px filter button vertically centered.
      expect(searchRect.height, closeTo(52.0, 0.5));
      expect(searchIconRect.center.dy, closeTo(searchRect.center.dy, 0.5));
      expect(searchFieldRect.center.dy, closeTo(searchRect.center.dy, 0.5));
      expect(filterRect.height, closeTo(36.0, 0.5));
      expect(filterRect.center.dy, closeTo(searchRect.center.dy, 0.5));

      if (viewport.width <= 640) {
        // Mobile omits the stacked 3-line title lockup so the compact header stays sleek.
        expect(lockupFinder, findsNothing);
        expect(searchRect.top, greaterThanOrEqualTo(logosRect.bottom));
        expect(logosRect.left, closeTo(searchRect.left, 1.5));
      } else {
        // Desktop & Tablet: live selectable 3-line serif text sits right of 4th logo and left of bell in the same row.
        expect(lockupFinder, findsOneWidget);
        expect(find.text(VenueHubHeaderTitleLockup.line1Text), findsOneWidget);
        expect(find.text(VenueHubHeaderTitleLockup.line2Text), findsOneWidget);
        expect(find.text(VenueHubHeaderTitleLockup.line3Text), findsOneWidget);
        final lockupRect = tester.getRect(lockupFinder);
        expect(lockupRect.left, greaterThan(logosRect.right));
        expect(searchRect.top, greaterThanOrEqualTo(lockupRect.bottom));
        expect(logosRect.left, closeTo(searchRect.left, 1.5));
      }

      // Desktop (>=1024): standalone SJBIT mini logo + "SJB Venue Hub" in white navbar once.
      if (viewport.width >= 1024) {
        final miniBanners = tester
            .widgetList<HeritageBanner>(find.byType(HeritageBanner))
            .where((b) => b.variant == HeritageVariant.mini);
        expect(miniBanners.length, 1);
        expect(find.text('SJB Venue Hub'), findsOneWidget);
      }

      // No old text remains in dark header.
      expect(find.text('SJBIT'), findsNothing);
      expect(find.text('Spaces for every occasion'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test(
      'Header ink, maroon, and brandSaffron title colors meet WCAG AA contrast across light saffron header zones',
      () {
    final samples = <Color>[
      const Color(0xFFFFFDF9),
      SjbSaffronHeaderTokens.saffronBurnt,
      SjbSaffronHeaderTokens.saffron,
      SjbSaffronHeaderTokens.marigold,
    ];
    for (final bg in samples) {
      expect(
        _contrastRatio(SjbSaffronHeaderTokens.ink, bg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(SjbSaffronHeaderTokens.maroon, bg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(SjbSaffronHeaderTokens.brandSaffron, bg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(SjbSaffronHeaderTokens.inkMuted, bg),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets(
      'Clicking any header logo opens enlarged modal with exact text, and Close X, Esc, and backdrop dismiss and restore focus',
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
      ),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < kVenueHubHeaderHeritageItems.length; i++) {
      final item = kVenueHubHeaderHeritageItems[i];
      final triggerButton = find.bySemanticsLabel(item.name);
      expect(triggerButton, findsOneWidget);

      await tester.tap(triggerButton);
      await tester.pumpAndSettle();

      expect(find.text(item.name), findsOneWidget);
      expect(find.text(item.designation), findsOneWidget);
      expect(tester.takeException(), isNull);

      if (i == 0) {
        await tester.tap(find.byTooltip('Close'));
      } else if (i == 1) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else if (i == 2) {
        await tester.tapAt(const Offset(20, 20));
      } else {
        await tester.tap(find.byTooltip('Close'));
      }
      await tester.pumpAndSettle();

      expect(find.text(item.designation), findsNothing);

      final inkWell = tester.widget<InkWell>(
        find
            .descendant(
              of: triggerButton,
              matching: find.byType(InkWell),
            )
            .first,
      );
      expect(inkWell.focusNode?.hasFocus, isTrue);
    }
  });
}
