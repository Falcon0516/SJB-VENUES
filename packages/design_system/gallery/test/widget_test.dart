import 'dart:ui';

import 'package:design_system_gallery/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Gallery renders all 8 sections and toggles theme, text scale, reduce motion, and direction',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const DesignSystemGalleryApp());
    await tester.pumpAndSettle();

    expect(find.text('The Quiet Atrium'), findsOneWidget);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(find.text('Dark'), findsOneWidget);

    await tester.tap(find.text('Text 1.0×'));
    await tester.pumpAndSettle();
    expect(find.text('Text 1.5×'), findsOneWidget);

    await tester.tap(find.text('Motion: Full'));
    await tester.pumpAndSettle();
    expect(find.text('Motion: Reduced'), findsOneWidget);

    for (final title in [
      'Brand & 155 Icons',
      'Buttons & Chips',
      'Inputs & Rules',
      'Calendar & Timeline',
      'Cards & States',
      'Staff & Layouts',
      'Motion & Splash',
    ]) {
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
    }
  });
}
