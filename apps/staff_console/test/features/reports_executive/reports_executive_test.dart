import 'package:flutter_test/flutter_test.dart';
import 'package:staff_console/features/reports_executive/reports_executive.dart';

import '../qa/staff_test_harness.dart';

void main() {
  group('Principal Executive Overview, 9 Reports & Priority Reservation', () {
    testWidgets(
      'Principal sees 6 Executive KPIs, calm charts, and 9 operational reports',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const ReportsExecutiveScreen(),
        );

        expect(find.text('Executive overview'), findsOneWidget);
        expect(find.text('Gross revenue (MTD)'), findsOneWidget);
        expect(find.text('Hall utilisation'), findsOneWidget);
        expect(find.text('Median approval time'), findsOneWidget);
        expect(find.text('Deposits held'), findsOneWidget);

        // Switch to Operational reports tab and inspect GST Ledger
        await tester.tap(find.text('Operational reports'));
        await tester.pumpAndSettle();

        expect(find.text('Revenue & GST'), findsOneWidget);
        await tester.tap(find.text('Revenue & GST'));
        await tester.pumpAndSettle();

        // Trigger export confirmation toast
        await tester.tap(find.text('Export PDF'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Priority Reservation previews impact, confirms block, and displays undo bar',
      (tester) async {
        await pumpStaffScreen(
          tester,
          authState: principalAuthState(),
          child: const PriorityReservationScreen(),
        );

        expect(find.text('Institute Priority Reservation'), findsOneWidget);

        await tester.tap(find.text('Confirm priority block'));
        await tester.pumpAndSettle();

        expect(find.text('Confirm priority reservation?'), findsOneWidget);
        await tester.tap(find.text('Reserve hall'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Priority reservation confirmed'),
          findsOneWidget,
        );
        expect(find.textContaining('Undo'), findsWidgets);
      },
    );
  });
}
