import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/admin/presentation/screens/venues_admin_screen.dart';

import '../qa/staff_test_harness.dart';

void main() {
  testWidgets(
    'VenuesAdminScreen shows Delete option for every venue and deletes after confirmation',
    (tester) async {
      await pumpStaffScreen(
        tester,
        authState: superAdminAuthState(),
        viewport: const Size(1440, 900),
        child: const VenuesAdminScreen(),
      );

      // Every venue card row has a delete icon button, and detail header has Delete venue.
      expect(
        find.byKey(const ValueKey('delete-venue-row-ven-main-auditorium')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('delete-venue-row-ven-sjbit-gallery')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('delete-venue-btn-ven-main-auditorium')),
        findsOneWidget,
      );

      // Open confirmation sheet and cancel -> venue remains.
      await tester.tap(
        find.byKey(const ValueKey('delete-venue-row-ven-main-auditorium')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete Main Auditorium?'), findsOneWidget);
      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('delete-venue-row-ven-main-auditorium')),
        findsOneWidget,
      );

      // Confirm delete -> venue is removed and success toast appears.
      await tester.tap(
        find.byKey(const ValueKey('delete-venue-row-ven-main-auditorium')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete venue').last);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('delete-venue-row-ven-main-auditorium')),
        findsNothing,
      );
      expect(find.text('Main Auditorium deleted.'), findsOneWidget);
    },
  );
}
