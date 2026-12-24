import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/app.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_login_screen.dart';
import 'package:staff_console/features/dashboard/presentation/staff_dashboard_screen.dart';
import 'package:staff_console/features/shell/presentation/staff_navigation.dart';
import 'package:staff_console/features/shell/presentation/staff_shell.dart';

void main() {
  testWidgets(
      'Staff Console launches to role-adaptive placeholder home wired to FakeApi',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        staffSharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signInStaff(
          email: 'principal@sjbit.edu.in',
          password: 'demo-local-password',
        );
    await container
        .read(authControllerProvider.notifier)
        .verifyStaffTwoFactor('000000');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const StaffConsoleApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Home dashboard must not duplicate the institutional Saffron top header.
    expect(find.byType(HeritageBannerArtwork), findsNothing);

    final dashboardScrollable = find
        .descendant(
          of: find.byType(StaffDashboardScreen),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ),
        )
        .first;

    expect(find.text('Home'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Awaiting decision'),
      150,
      scrollable: dashboardScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Awaiting decision'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Needs your decision'),
      200,
      scrollable: dashboardScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Needs your decision'), findsOneWidget);
    // Principal does not have venues.edit or config.escalation
    expect(find.text('Venues'), findsNothing);
    expect(find.text('Setup'), findsNothing);
  });

  testWidgets(
      'Staff Console header reuses Saffron heritage logos, live serif lockup, and interactive viewer on desktop & mobile',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        staffSharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signInStaff(
          email: 'principal@sjbit.edu.in',
          password: 'demo-local-password',
        );
    await container
        .read(authControllerProvider.notifier)
        .verifyStaffTwoFactor('000000');

    Widget buildShell(Size viewport, {required bool isDesktop}) {
      tester.view.physicalSize = viewport;
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: isDesktop),
          home: StaffConsoleShell(
            currentLocation: StaffConsoleRoutes.home,
            onNavigate: (_) {},
            child: ListView.builder(
              key: const ValueKey('staff-scroll-body'),
              itemCount: 40,
              itemBuilder: (_, index) => SizedBox(
                height: 72,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Row $index'),
                ),
              ),
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildShell(const Size(1280, 900), isDesktop: true));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SjbHeritageLogosRow), findsOneWidget);
    expect(find.byType(SjbHeritageTitleLockup), findsOneWidget);
    expect(find.text(SjbHeritageTitleLockup.line1Text), findsOneWidget);
    expect(find.text(SjbHeritageTitleLockup.line2Text), findsOneWidget);
    expect(find.text(SjbHeritageTitleLockup.line3Text), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SjbSaffronHeaderBand),
        matching: find.text('Principal'),
      ),
      findsOneWidget,
    );

    final band = tester.widget<SjbSaffronHeaderBand>(
      find.byType(SjbSaffronHeaderBand),
    );
    expect(band.showLeftSeamDivider, isTrue);

    // Click 2nd logo (Nirmalanandanatha Mahaswamiji) and verify interactive viewer + Esc close.
    final target = kSjbHeritageHeaderItems[1];
    await tester.tap(find.bySemanticsLabel(target.name));
    await tester.pumpAndSettle();
    expect(find.text(target.name), findsOneWidget);
    expect(find.text(target.designation), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text(target.designation), findsNothing);

    // Scrolling down interactively hides the Saffron header; scrolling up restores it.
    final desktopBodyFinder = find.byKey(const ValueKey('staff-scroll-body'));
    final desktopInitialTop = tester.getTopLeft(desktopBodyFinder).dy;
    expect(desktopInitialTop, greaterThanOrEqualTo(76));
    await tester.drag(desktopBodyFinder, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(desktopBodyFinder).dy, lessThanOrEqualTo(2));
    await tester.drag(desktopBodyFinder, const Offset(0, 240));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(desktopBodyFinder).dy, greaterThanOrEqualTo(76));

    // Verify tablet width (1024x900) without overflow.
    await tester.pumpWidget(buildShell(const Size(1024, 900), isDesktop: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SjbHeritageLogosRow), findsOneWidget);
    expect(find.byType(SjbHeritageTitleLockup), findsOneWidget);

    // Verify compact mobile Staff header shell without overflow & interactive viewer.
    await tester.pumpWidget(buildShell(const Size(390, 844), isDesktop: false));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SjbHeritageLogosRow), findsOneWidget);
    expect(find.byType(SjbHeritageTitleLockup), findsNothing);

    await tester.tap(find.bySemanticsLabel(target.name));
    await tester.pumpAndSettle();
    expect(find.text(target.designation), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // Compact mobile header also collapses on downward scroll and reveals on upward scroll.
    final mobileBodyFinder = find.byKey(const ValueKey('staff-scroll-body'));
    final mobileInitialTop = tester.getTopLeft(mobileBodyFinder).dy;
    expect(mobileInitialTop, greaterThanOrEqualTo(52));
    await tester.drag(mobileBodyFinder, const Offset(0, -280));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(mobileBodyFinder).dy, lessThanOrEqualTo(2));
    await tester.drag(mobileBodyFinder, const Offset(0, 280));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(mobileBodyFinder).dy, greaterThanOrEqualTo(52));
  });

  testWidgets(
      'StaffLoginScreen laptop header spans end-to-end and card centers in right pane',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        staffSharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(isDesktop: true),
          home: const StaffLoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final medallions = find.byType(HeritageMedallion);
    expect(medallions, findsNWidgets(5));
    final xs = [
      for (var i = 0; i < 5; i++) tester.getRect(medallions.at(i)),
    ];
    final minLeft = xs.map((r) => r.left).reduce((a, b) => a < b ? a : b);
    final maxRight = xs.map((r) => r.right).reduce((a, b) => a > b ? a : b);
    expect(minLeft, lessThan(48));
    expect(maxRight, greaterThan(1392));

    // Confirm Staff sign-in card is centered horizontally & vertically in right pane (flex 6 of 11).
    final cardTitleRect = tester.getRect(find.text('Staff sign in'));
    final cardRect = tester.getRect(
      find
          .ancestor(
            of: find.text('Staff sign in'),
            matching: find.byType(ConstrainedBox),
          )
          .first,
    );
    const rightPaneLeft = 1440.0 * (5 / 11);
    final leftGap = cardRect.left - rightPaneLeft;
    final rightGap = 1440.0 - cardRect.right;
    expect(leftGap, closeTo(rightGap, 2.0));
    expect(cardTitleRect.top, greaterThan(maxRight * 0 + 100));

    // Verify compact mobile renders cleanly with zero overflow.
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const StaffLoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
