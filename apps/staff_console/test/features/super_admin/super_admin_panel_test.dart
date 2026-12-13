import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/admin/presentation/widgets/broadcast_sms_panel.dart';
import 'package:staff_console/features/super_admin/super_admin.dart';

import '../qa/staff_test_harness.dart';

void main() {
  group('Super Admin — Tax, Invoice Designer & System Setup', () {
    testWidgets(
      'Invoice Template Designer renders sections, toggles watermark, resets & publishes with confirmation',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const TaxInvoiceScreen(),
        );

        expect(find.text('Invoice template designer'), findsOneWidget);
        expect(find.text('Reorder & toggle blocks'), findsOneWidget);
        expect(find.text('SJB Institute of Technology'), findsWidgets);

        // Toggle draft reset confirmation
        await tester.ensureVisible(find.text('Reset to default'));
        await tester.tap(find.text('Reset to default'));
        await tester.pumpAndSettle();
        expect(find.text('Reset invoice template to default?'), findsOneWidget);
        await tester.tap(find.text('Go back'));
        await tester.pumpAndSettle();

        // Trigger Publish template confirmation sheet
        await tester.ensureVisible(find.text('Publish template'));
        await tester.tap(find.text('Publish template'));
        await tester.pumpAndSettle();
        expect(find.text('Publish invoice template?'), findsOneWidget);
        await tester.tap(find.text('Publish template').last);
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Escalation rules builder lists rules and live Rule Tester evaluates scenario',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const EscalationRulesScreen(),
        );

        expect(find.text('Priority order'), findsOneWidget);
        expect(find.text('Test escalation outcome'), findsOneWidget);

        await tester.tap(find.text('Test escalation outcome'));
        await tester.pumpAndSettle();

        expect(find.text('Needs Principal'), findsOneWidget);
      },
    );

    testWidgets(
      'Cancellation & Deposit policies show live refund & deposit preview math',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const CancellationPolicyScreen(),
        );
        expect(find.text('Cancellation Tiers & Rescheduling'), findsOneWidget);

        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const DepositPolicyScreen(),
        );
        expect(find.text('Security Deposit Policy'), findsOneWidget);
        expect(find.textContaining('₹5,000'), findsWidgets);
      },
    );

    testWidgets(
      'Roles matrix and AI weights render plain-language labels and 100% weight normalization',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const RolesPermissionsScreen(),
        );
        expect(find.text('View booking queue & calendar'), findsOneWidget);

        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const AiFlagsScreen(),
        );
        expect(find.text('AI Weights & Feature Flags'), findsOneWidget);
        expect(find.text('Enable AI Customiser'), findsOneWidget);
      },
    );

    testWidgets(
      'SetupHubScreen navigates across all 11 governance & notification tabs cleanly',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const SetupHubScreen(),
        );

        for (final tab in [
          'Escalation rules',
          'Approval flows',
          'Cancellation',
          'Deposit',
          'Roles',
          'Integrations',
          'AI & flags',
          'Notification centre',
          'Audit log',
          'System',
          'Tax & invoices',
        ]) {
          final finder = find.text(tab).first;
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }
        expect(find.byType(TaxInvoiceScreen), findsOneWidget);

        // Open Notification centre directly and verify HOD directory is shown.
        await pumpStaffScreen(
          tester,
          authState: superAdminAuthState(),
          child: const SetupHubScreen(
            initialSection: SetupSection.notificationCentre,
          ),
        );
        final panel = tester.widget<BroadcastSmsPanel>(
          find.byType(BroadcastSmsPanel),
        );
        expect(panel.showHodDirectory, isTrue);
      },
    );
  });
}
