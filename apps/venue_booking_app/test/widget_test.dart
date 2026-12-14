import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venue_booking_app/features/explore/explore.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('Renter app launches to Explore cleanly and renders FakeApi venues',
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

    expect(find.text('SJB INSTITUTE OF TECHNOLOGY'), findsOneWidget);
    expect(find.text('Main Auditorium'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('SJBIT Gallery'),
      300,
      scrollable: find.descendant(
        of: find.byType(ExplorePage),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      ),
    );
    expect(find.text('SJBIT Gallery'), findsOneWidget);
  });

  testWidgets('App supports dark theme and 200% text scaling on compact viewport',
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
        themeMode: ThemeMode.dark,
        textScale: 2,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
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
    expect(tester.takeException(), isNull);
  });
}
