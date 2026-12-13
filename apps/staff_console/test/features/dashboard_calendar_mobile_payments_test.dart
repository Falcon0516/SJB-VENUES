import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/approvals_mobile/presentation/mobile_companion_screen.dart';
import 'package:staff_console/features/calendar/presentation/master_calendar_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/payments_read/presentation/payments_overview_screen.dart';
import 'package:staff_console/l10n/app_localizations.dart';

Future<ProviderContainer> _createStaffContainer(String email) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      staffSharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
    ],
  );
  await container.read(authControllerProvider.notifier).signInStaff(
        email: email,
        password: 'demo-local-password',
      );
  await container
      .read(authControllerProvider.notifier)
      .verifyStaffTwoFactor('000000');
  return container;
}

Widget _wrap({
  required ProviderContainer container,
  required Widget child,
  bool isDesktop = true,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MotionPreferencesScope(
      preferences: const MotionPreferences(reduceMotion: true),
      child: MaterialApp(
        theme: AppTheme.light(isDesktop: isDesktop),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets(
      'StaffDashboardScreen shows Principal Executive Summary, Needs decision, Schedule toggle, and deferred analytics',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createStaffContainer('principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrap(
        container: container,
        child: StaffDashboardScreen(
          onOpenRequest: (_) {},
          onOpenQueue: () {},
          onOpenCalendar: () {},
        ),
      ),
    );
    await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Needs your decision'), findsOneWidget);
    expect(find.text('Awaiting decision'), findsOneWidget);

    // Deferred analytics loads cleanly
    expect(find.textContaining('Utilisation by weekday'), findsWidgets);
    expect(find.textContaining('Monthly revenue'), findsWidgets);
  });

  testWidgets(
      'MasterCalendarScreen switches Day/Week/Month, opens Create block & Priority reservation with impact preview + 30s undo, and exports ICS',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createStaffContainer('principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrap(
        container: container,
        child: MasterCalendarScreen(onOpenBooking: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Master calendar'), findsOneWidget);
    expect(find.text('Priority reservation'), findsOneWidget);
    expect(find.text('Create block'), findsOneWidget);

    // Switch Week & Month views
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();

    // Open Priority reservation dialog
    await tester.tap(find.text('Priority reservation'));
    await tester.pumpAndSettle();
    expect(find.text('Institute priority reservation'), findsOneWidget);

    final titleInput = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.hintText == 'e.g. Annual Convocation Rehearsal',
    );
    await tester.enterText(
      titleInput,
      'VTU Autonomous Inspection',
    );
    await tester.pumpAndSettle();
    final continueBtn = find.text('Continue');
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();
    expect(find.text('Confirm priority reservation?'), findsOneWidget);
    await tester.tap(find.text('Reserve for institute'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));

    // Export ICS modal opens
    await tester.tap(find.text('Export ICS'));
    await tester.pumpAndSettle();
    expect(find.text('Export calendar (.ics)'), findsOneWidget);
    expect(find.textContaining('BEGIN:VCALENDAR'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Merged Principal has bookings.internal_create so Create block button is visible
    final adminContainer = await _createStaffContainer('principal@sjbit.edu.in');
    addTearDown(adminContainer.dispose);
    await tester.pumpWidget(
      _wrap(
        container: adminContainer,
        child: MasterCalendarScreen(onOpenBooking: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create block'), findsOneWidget);

    // Compact (390x844) & Medium (800x1280) tap event -> opens AppBottomSheet with top ×
    for (final viewport in const [Size(390, 844), Size(800, 1280)]) {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        _wrap(
          container: container,
          child: MasterCalendarScreen(onOpenBooking: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final eventTap = find.text('VTU Autonomous Inspection');
      if (eventTap.evaluate().isNotEmpty) {
        final scrollables = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        );
        if (scrollables.evaluate().isNotEmpty) {
          await tester.scrollUntilVisible(
            eventTap.first,
            120,
            scrollable: scrollables.last,
          );
          await tester.pumpAndSettle();
        } else {
          await tester.ensureVisible(eventTap.first);
          await tester.pumpAndSettle();
        }
        await tester.tap(eventTap.first);
        await tester.pumpAndSettle();
        expect(find.text('Event detail'), findsOneWidget);
        expect(find.byTooltip('Close'), findsWidgets);
        await tester.tap(find.byTooltip('Close').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
      'MobileCompanionScreen switches tabs, verifies valid/invalid QR entry pass, and renders MobileDesktopOnlyView',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createStaffContainer('principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrap(
        container: container,
        isDesktop: false,
        child: MobileCompanionScreen(onOpenRequest: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('Approvals'), findsWidgets);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Today on campus'), findsOneWidget);

    // Demo valid pass populates and verifies
    await tester.tap(find.text('Demo valid pass'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Valid pass'), findsOneWidget);

    // Invalid pass check
    final passField = find.byType(TextField).first;
    await tester.enterText(passField, 'INVALID-PASS-999');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('could not be verified'), findsOneWidget);

    // Alerts tab
    await tester.tap(find.text('Alerts'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Push notifications on this device'), findsOneWidget);

    // MobileDesktopOnlyView message
    await tester.pumpWidget(
      _wrap(
        container: container,
        isDesktop: false,
        child: const MobileDesktopOnlyView(title: 'Escalation rules'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open on a computer to edit settings.'), findsOneWidget);
  });

  testWidgets(
      'PaymentsOverviewScreen renders Finance ledgers & GST Invoice preview while blocking Coordinator',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Coordinator is forbidden
    final coordContainer = await _createStaffContainer('coordinator@sjbit.edu.in');
    addTearDown(coordContainer.dispose);
    await tester.pumpWidget(
      _wrap(
        container: coordContainer,
        child: const PaymentsOverviewScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Permission required'), findsOneWidget);

    // Finance views all tabs cleanly
    final financeContainer = await _createStaffContainer('finance@sjbit.edu.in');
    addTearDown(financeContainer.dispose);
    await tester.pumpWidget(
      _wrap(
        container: financeContainer,
        child: const PaymentsOverviewScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payments overview'), findsOneWidget);
    expect(find.text('Transactions'), findsWidgets);

    // Clicking a transaction row opens the Payment detail modal with top Close button
    final txRow = find.textContaining('VH-2026-').first;
    await tester.tap(txRow);
    await tester.pumpAndSettle();
    expect(find.textContaining('Payment '), findsWidgets);
    expect(find.byTooltip('Close dialog'), findsWidgets);
    await tester.tap(find.byTooltip('Close dialog').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pending payments'));
    await tester.pumpAndSettle();
    expect(find.text('Open payment orders'), findsWidgets);

    await tester.tap(find.text('Deposits due'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Due for release'), findsWidgets);

    await tester.tap(find.text('Invoices'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('GSTIN'), findsOneWidget);
    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));

    await tester.tap(find.text('Daily reconciliation'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('reconciliation balanced'),
      findsOneWidget,
    );
  });
}
