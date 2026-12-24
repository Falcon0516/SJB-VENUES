import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/admin/presentation/screens/pricing_admin_screen.dart';
import 'package:staff_console/features/shell/presentation/staff_realtime_controller.dart';

import '../qa/staff_test_harness.dart';

void main() {
  testWidgets(
    'Pricing rate cards show only Half-day & Full-day with + GST and sync Organisations <-> Individuals',
    (tester) async {
      final container = await pumpStaffScreen(
        tester,
        authState: superAdminAuthState(),
        child: const PricingAdminScreen(),
      );

      // Hourly and cleaning fee fields must be removed.
      expect(find.text('Hourly'), findsNothing);
      expect(find.text('Cleaning charge'), findsNothing);

      // Only Half-day & Full-day with + GST badges are shown.
      expect(find.text('Half-day (up to 6h)'), findsWidgets);
      expect(find.text('Full-day'), findsWidgets);
      expect(find.text('+ GST'), findsWidgets);

      // Auto-refresh interval must be <= 3 seconds for live updates.
      expect(
        container.read(staffAutoRefreshIntervalProvider),
        lessThanOrEqualTo(const Duration(seconds: 3)),
      );

      // Edit Main Auditorium Half-day rate under Organisations.
      final orgHalfField = find.byKey(const ValueKey('rc-ven-main-auditorium-org-half'));
      expect(orgHalfField, findsOneWidget);
      final input = find.descendant(
        of: orgHalfField,
        matching: find.byType(TextField),
      );
      await tester.enterText(input, '42000');
      await tester.pumpAndSettle();

      // Switch to Individuals and verify the rate mirrored immediately.
      await tester.tap(find.text('Individuals'));
      await tester.pumpAndSettle();
      final indHalfField = find.byKey(const ValueKey('rc-ven-main-auditorium-ind-half'));
      expect(indHalfField, findsOneWidget);
      final indText = tester.widget<TextField>(
        find.descendant(
          of: indHalfField,
          matching: find.byType(TextField),
        ),
      );
      expect(indText.controller?.text, '42000');

      // Edit Full-day under Individuals and verify it mirrors back to Organisations.
      final indFullField = find.byKey(const ValueKey('rc-ven-main-auditorium-ind-full'));
      await tester.enterText(
        find.descendant(
          of: indFullField,
          matching: find.byType(TextField),
        ),
        '68000',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Organisations'));
      await tester.pumpAndSettle();
      final orgFullField = find.byKey(const ValueKey('rc-ven-main-auditorium-org-full'));
      final orgFullText = tester.widget<TextField>(
        find.descendant(
          of: orgFullField,
          matching: find.byType(TextField),
        ),
      );
      expect(orgFullText.controller?.text, '68000');

      // Save rate cards and verify success toast.
      await tester.tap(find.text('Save rate cards'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Rate cards saved for both Organisations & Individuals'),
        findsOneWidget,
      );
    },
  );
}
