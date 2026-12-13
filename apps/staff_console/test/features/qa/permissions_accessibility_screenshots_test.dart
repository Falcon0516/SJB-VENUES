import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/admin/admin.dart';
import 'package:staff_console/features/reports_executive/reports_executive.dart';
import 'package:staff_console/features/super_admin/super_admin.dart';

import 'staff_test_harness.dart';

void main() {
  setUpAll(() async {
    await ensureDesignSystemTestFontsLoaded();
  });

  group('QA — Permission Matrix UI Enforcement', () {
    testWidgets(
      'Administration sees Venues editor, Principal sees Executive/Priority, non-authorized roles see ForbiddenStateView',
      (tester) async {
        // 1. Principal (merged Admin + Principal): allowed VenuesAdminScreen & PriorityReservationScreen, forbidden TaxInvoiceScreen
        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const VenuesAdminScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsNothing);
        expect(find.text('Main Auditorium'), findsWidgets);

        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const TaxInvoiceScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsOneWidget);

        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const PriorityReservationScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsNothing);

        // 2. Principal: allowed ReportsExecutiveScreen & PriorityReservationScreen, forbidden RolesPermissionsScreen
        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const ReportsExecutiveScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsNothing);
        expect(find.text('Executive overview'), findsOneWidget);

        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const RolesPermissionsScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsOneWidget);

        // 3. Venue Coordinator: forbidden EscalationRulesScreen
        await pumpStaffScreen(
          tester,
          authState: coordinatorAuthState(),
          child: const EscalationRulesScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsOneWidget);

        // 4. Finance: sees Operational reports only (Executive overview tab hidden)
        await pumpStaffScreen(
          tester,
          authState: financeAuthState(),
          child: const ReportsExecutiveScreen(),
        );
        expect(find.byType(ForbiddenStateView), findsNothing);
        expect(find.text('Executive overview'), findsNothing);
      },
    );
  });

  group('QA — 200% Text Scaling Accessibility', () {
    testWidgets(
      'Key Admin, Super Admin & Executive screens render at 2.0x text scale on Compact and Expanded without overflow exceptions',
      (tester) async {
        final screens = [
          ('VenuesAdmin', const VenuesAdminScreen(), administrationAuthState()),
          ('PricingAdmin', const PricingAdminScreen(), administrationAuthState()),
          ('TaxInvoice', const TaxInvoiceScreen(), superAdminAuthState()),
          (
            'EscalationRules',
            const EscalationRulesScreen(),
            superAdminAuthState(),
          ),
          (
            'ReportsExecutive',
            const ReportsExecutiveScreen(),
            principalAuthState(),
          ),
          (
            'PriorityReservation',
            const PriorityReservationScreen(),
            principalAuthState(),
          ),
        ];

        for (final entry in screens) {
          for (final viewport in [
            const Size(390, 844),
            const Size(1280, 960),
          ]) {
            await pumpStaffScreen(
              tester,
              authState: entry.$3,
              viewport: viewport,
              textScale: 2,
              child: entry.$2,
            );
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.$1} failed at $viewport with 200% text scale',
            );
          }
        }
      },
    );
  });

  group('QA — Light/Dark Compact/Expanded Screenshot Captures', () {
    testWidgets(
      'Captures PNG screenshots of Admin, Super Admin, Executive, and Forbidden views',
      (tester) async {
        final specs = [
          (
            'admin_venues_booking_mode_expanded_light.png',
            const VenuesAdminScreen(),
            administrationAuthState(),
            const Size(1280, 960),
            ThemeMode.light,
          ),
          (
            'admin_venues_booking_mode_compact_dark.png',
            const VenuesAdminScreen(),
            administrationAuthState(),
            const Size(390, 844),
            ThemeMode.dark,
          ),
          (
            'superadmin_invoice_designer_expanded_light.png',
            const TaxInvoiceScreen(),
            superAdminAuthState(),
            const Size(1280, 960),
            ThemeMode.light,
          ),
          (
            'superadmin_invoice_designer_compact_light.png',
            const TaxInvoiceScreen(),
            superAdminAuthState(),
            const Size(390, 844),
            ThemeMode.light,
          ),
          (
            'superadmin_escalation_expanded_dark.png',
            const EscalationRulesScreen(),
            superAdminAuthState(),
            const Size(1280, 960),
            ThemeMode.dark,
          ),
          (
            'reports_executive_expanded_light.png',
            const ReportsExecutiveScreen(),
            principalAuthState(),
            const Size(1280, 960),
            ThemeMode.light,
          ),
          (
            'reports_priority_reservation_expanded_light.png',
            const PriorityReservationScreen(),
            principalAuthState(),
            const Size(1280, 960),
            ThemeMode.light,
          ),
          (
            'rbac_forbidden_principal_setup_compact_light.png',
            const RolesPermissionsScreen(),
            principalAuthState(),
            const Size(390, 844),
            ThemeMode.light,
          ),
        ];

        for (final spec in specs) {
          final key = GlobalKey();
          await pumpStaffScreen(
            tester,
            authState: spec.$3,
            viewport: spec.$4,
            themeMode: spec.$5,
            boundaryKey: key,
            child: spec.$2,
          );
          final file = await captureBoundaryPng(
            tester,
            boundaryKey: key,
            filename: spec.$1,
          );
          expect(file.existsSync(), isTrue);
          expect(file.lengthSync(), greaterThan(1000));
        }
      },
    );
  });
}
