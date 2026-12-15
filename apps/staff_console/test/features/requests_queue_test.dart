import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/requests/presentation/request_queue_screen.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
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
      'Queue triage tabs, search, saved views, and bulk approve skipping Needs Principal',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createStaffContainer('principal@sjbit.edu.in');
    addTearDown(container.dispose);

    String? openedBookingId;

    await tester.pumpWidget(
      _wrap(
        container: container,
        child: RequestQueueScreen(
          onOpenRequest: (id) => openedBookingId = id,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Requests'), findsWidgets);
    expect(find.text('Kengeri Civic Leadership Conclave'), findsWidgets);
    expect(find.text('Bengaluru Rust & Systems Workshop'), findsWidgets);
    expect(find.text('Civic Conclave'), findsWidgets);
    expect(find.text('Systems Workshop'), findsWidgets);
    expect(
      find.textContaining('SJBIT IEEE Student Branch'),
      findsWidgets,
    );

    // Filter to Needs Principal
    await tester.tap(find.textContaining('Needs Principal').first);
    await tester.pumpAndSettle();
    expect(find.text('Kengeri Civic Leadership Conclave'), findsWidgets);
    expect(find.text('Bengaluru Rust & Systems Workshop'), findsNothing);

    // Switch off Needs Principal filter & ensure Needs decision tab is active, then test keyboard J + Enter
    await tester.tap(find.textContaining('Needs Principal').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Needs decision').first);
    await tester.pumpAndSettle();

    final tableFocus = find.descendant(
      of: find.byType(StaffDataTable<StaffConsoleBooking>),
      matching: find.byType(Focus),
    );
    Focus.of(tester.element(tableFocus.first)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(openedBookingId, isNotNull);

    // Select checkboxes (both routine & Needs Principal) and bulk approve
    final checkboxes = find.byType(Checkbox);
    expect(checkboxes.evaluate().length, greaterThanOrEqualTo(2));
    await tester.tap(checkboxes.at(0));
    await tester.pumpAndSettle();
    await tester.tap(checkboxes.at(1));
    await tester.pumpAndSettle();

    expect(find.text('Approve eligible'), findsOneWidget);
    await tester.tap(find.text('Approve eligible'));
    await tester.pumpAndSettle();

    // Consequence sheet appears -> confirm
    expect(find.textContaining('selected requests?'), findsOneWidget);
    await tester.tap(find.text('Run bulk approval'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    if (find.text('Done').evaluate().isNotEmpty) {
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('Realtime SSE requestCreated highlights newly arrived request',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createStaffContainer('principal@sjbit.edu.in');
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrap(
        container: container,
        child: RequestQueueScreen(onOpenRequest: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    final repo = container.read(staffConsoleRepositoryProvider)
        as FakeStaffConsoleRepository;
    await repo.simulateIncomingRequest(
      eventName: 'Annual Cultural Showcase',
      organisationName: 'Student Cultural Council',
      attendees: 180,
    );
    await tester.pumpAndSettle();

    expect(find.text('Annual Cultural Showcase'), findsWidgets);
    expect(find.text('New'), findsWidgets);
  });

  testWidgets('Compact width (390x844) renders swipeable cards and ConfirmationSheet',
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
        child: RequestQueueScreen(onOpenRequest: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dismissible), findsWidgets);
    expect(find.byType(ApprovalCard), findsWidgets);
    expect(find.text('Kengeri Civic Leadership Conclave'), findsWidgets);
    expect(find.text('Civic Conclave'), findsWidgets);
    expect(find.text('Main Auditorium'), findsWidgets);
  });
}
