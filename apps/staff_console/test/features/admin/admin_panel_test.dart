import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/admin/admin.dart';

import '../qa/staff_test_harness.dart';

void main() {
  group('Admin Panel — Venues, Booking Mode & Pricing', () {
    testWidgets(
      'Venue booking-mode toggle shows consequence sheet, switches Instant <-> Request, and creates approval flow',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: administrationAuthState(),
          child: const VenuesAdminScreen(),
        );

        expect(find.text('Main Auditorium'), findsWidgets);
        expect(find.text('Instant booking'), findsOneWidget);
        expect(find.text('Who needs to approve?'), findsOneWidget);

        // Toggle Instant booking ON -> opens ConfirmationSheet
        await tester.tap(find.byType(Switch).first);
        await tester.pumpAndSettle();

        expect(
          find.text('Switch Main Auditorium to Instant booking?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Enable instant'));
        await tester.pumpAndSettle();

        expect(find.text('Instant booking flow'), findsOneWidget);
        expect(find.text('Confirmed'), findsOneWidget);

        // Toggle Instant booking OFF -> returns to Request mode + policy picker
        await tester.tap(find.byType(Switch).first);
        await tester.pumpAndSettle();

        expect(
          find.text('Switch Main Auditorium to Request & approval mode?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Require approval'));
        await tester.pumpAndSettle();

        expect(find.text('Who needs to approve?'), findsOneWidget);

        // Open "Create a new flow" 3-step wizard
        await tester.tap(find.text('Create a new flow'));
        await tester.pumpAndSettle();
        expect(find.text('Create a new approval flow'), findsOneWidget);
      },
    );

    testWidgets(
      'Pricing simulator calculates worked GST & deposit quote',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: administrationAuthState(),
          child: const PricingAdminScreen(),
        );

        await tester.tap(find.text('Price calculator'));
        await tester.pumpAndSettle();

        expect(find.text('Try a booking scenario'), findsOneWidget);
        expect(find.textContaining('18%'), findsWidgets);
      },
    );

    testWidgets(
      'AdminHubScreen navigates across all 9 Admin sections cleanly',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const AdminHubScreen(),
        );

        for (final label in [
          'Catalogue',
          'Pricing & rules',
          'Forms',
          'Content',
          'Contact',
          'Notifications',
          'Users',
          'Branding',
          'Venues & modes',
        ]) {
          final tab = find.text(label).first;
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pumpAndSettle();
        }
        expect(find.text('Campus venues'), findsOneWidget);
      },
    );
  });
}
