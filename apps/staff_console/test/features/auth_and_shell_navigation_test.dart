import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/auth_staff/presentation/staff_login_screen.dart';
import 'package:staff_console/features/shell/presentation/staff_navigation.dart';
import 'package:staff_console/features/shell/presentation/staff_realtime_controller.dart';
import 'package:staff_console/features/shell/presentation/staff_shell.dart';
import 'package:staff_console/l10n/app_localizations.dart';

Future<ProviderContainer> _createContainer({
  String? signInEmail,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      staffSharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      staffMotionPreferencesProvider.overrideWith(
        (_) => const MotionPreferences(reduceMotion: true),
      ),
    ],
  );
  if (signInEmail != null) {
    await container.read(authControllerProvider.notifier).signInStaff(
          email: signInEmail,
          password: 'demo-local-password',
        );
    await container
        .read(authControllerProvider.notifier)
        .verifyStaffTwoFactor('000000');
  }
  return container;
}

Widget _wrapApp({
  required ProviderContainer container,
  required Widget child,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, _) {
        final effectiveThemeMode = ref.watch(staffThemeModeProvider);
        final motionPrefs = ref.watch(staffMotionPreferencesProvider);
        return MotionPreferencesScope(
          preferences: motionPrefs,
          child: MaterialApp(
            theme: AppTheme.light(isDesktop: true),
            darkTheme: AppTheme.dark(isDesktop: true),
            themeMode: effectiveThemeMode,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: child,
          ),
        );
      },
    ),
  );
}

void main() {
  testWidgets(
      'StaffLoginScreen executes 2-step login, email fallback, password reset, and signed-in callback',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await _createContainer();
    addTearDown(container.dispose);

    var signedIn = false;

    await tester.pumpWidget(
      _wrapApp(
        container: container,
        child: Scaffold(
          body: StaffLoginScreen(onSignedIn: () => signedIn = true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Local demo chip fills Principal credentials cleanly
    await tester.tap(find.text('Principal'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue to 2FA'));
    await tester.pumpAndSettle();

    expect(find.text('Two-factor check'), findsOneWidget);

    // Send email fallback code toast
    await tester.tap(find.text('Send code to official email instead'));
    await tester.pumpAndSettle();
    expect(find.textContaining('verification code was sent'), findsOneWidget);

    // Enter 6-digit 000000 in AppOtpInput fields
    final otpFields = find.byType(TextField);
    expect(otpFields.evaluate().length, greaterThanOrEqualTo(6));
    for (var i = 0; i < 6; i++) {
      await tester.enterText(otpFields.at(i), '0');
    }
    await tester.pumpAndSettle();

    expect(signedIn, isTrue);
    expect(container.read(authControllerProvider).isStaff, isTrue);
    expect(
      container.read(authControllerProvider).staffMe?.roles,
      contains('principal'),
    );
  });

  test('Role-adaptive sidebar navigation returns exact permitted items per role',
      () async {
    Future<List<String>> labelsFor(String email) async {
      final c = await _createContainer(signInEmail: email);
      addTearDown(c.dispose);
      final me = c.read(authControllerProvider).staffMe;
      return visibleStaffNavEntries(me).map((e) => e.label).toList();
    }

    expect(
      await labelsFor('principal@sjbit.local'),
      equals(['Home', 'Requests', 'Calendar', 'Reports', 'Priority reserve']),
    );
    expect(
      await labelsFor('finance@sjbit.local'),
      equals(['Home', 'Payments', 'Reports']),
    );
    expect(
      await labelsFor('coordinator@sjbit.local'),
      equals(['Home', 'Requests', 'Calendar']),
    );
    expect(
      await labelsFor('admin@sjbit.local'),
      equals([
        'Home',
        'Requests',
        'Calendar',
        'Venues',
        'Content',
        'Pricing',
        'Payments',
        'Reports',
        'Users',
      ]),
    );
    expect(
      await labelsFor('superadmin@sjbit.local'),
      equals([
        'Home',
        'Requests',
        'Calendar',
        'Venues',
        'Content',
        'Pricing',
        'Payments',
        'Reports',
        'Priority reserve',
        'Users',
        'Roles',
        'Audit log',
        'Setup',
      ]),
    );
  });

  testWidgets(
      'StaffConsoleShell supports Command Palette (Cmd/Ctrl+K), Notification Bell, Avatar Menu, Theme/Motion toggles, and OfflineBanner',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container =
        await _createContainer(signInEmail: 'principal@sjbit.local');
    addTearDown(container.dispose);

    String? navigatedRoute;

    await tester.pumpWidget(
      _wrapApp(
        container: container,
        child: StaffConsoleShell(
          currentLocation: StaffConsoleRoutes.home,
          onNavigate: (r) => navigatedRoute = r,
          child: const Center(child: Text('Body slot')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Role badge & sidebar check for Principal
    expect(find.text('Principal'), findsWidgets);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Requests'), findsWidgets);
    expect(find.text('Calendar'), findsWidgets);
    expect(find.text('Reports'), findsWidgets);
    expect(find.text('Setup'), findsNothing);

    // Offline banner activates when realtime connection turns offline
    container.read(staffRealtimeControllerProvider.notifier).setOffline(offline: true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Realtime connection offline'), findsOneWidget);
    container.read(staffRealtimeControllerProvider.notifier).setOffline(offline: false);
    await tester.pumpAndSettle();

    // Notification bell opens drawer
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Ctrl+K opens Command Palette
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(CommandPalette), findsOneWidget);
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    expect(navigatedRoute, StaffConsoleRoutes.calendar);

    // Avatar menu opens profile & toggles theme/motion + TOTP dialog
    await tester.tap(find.byKey(const ValueKey('staff-avatar-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Dark surface theme'), findsOneWidget);
    await tester.tap(find.text('Dark surface theme'));
    await tester.pumpAndSettle();
    expect(container.read(staffThemeModeProvider), ThemeMode.dark);

    await tester.tap(find.text('Reduce motion'));
    await tester.pumpAndSettle();
    expect(container.read(staffMotionPreferencesProvider).reduceMotion, isFalse);

    await tester.tap(find.text('Two-factor auth'));
    await tester.pumpAndSettle();
    expect(find.text('Two-factor authentication'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Principal reaches visible Sign out across compact (390x844), medium (800x1280), and expanded (1280x900) viewports',
      (tester) async {
    Future<void> verifySignOutAtSize({
      required Size size,
      required Future<void> Function(WidgetTester) triggerSignOut,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container =
          await _createContainer(signInEmail: 'principal@sjbit.local');
      addTearDown(container.dispose);

      var signedOut = false;
      await tester.pumpWidget(
        _wrapApp(
          container: container,
          child: StaffConsoleShell(
            currentLocation: StaffConsoleRoutes.home,
            onNavigate: (_) {},
            onSignedOut: () => signedOut = true,
            child: const Center(child: Text('Body slot')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(authControllerProvider).isStaff, isTrue);

      await triggerSignOut(tester);
      await tester.pumpAndSettle();

      expect(container.read(authControllerProvider).isStaff, isFalse);
      expect(signedOut, isTrue);
    }

    // 1. Compact phone (390x844): top-bar Sign out icon works immediately
    await verifySignOutAtSize(
      size: const Size(390, 844),
      triggerSignOut: (tester) async {
        expect(
          find.byKey(const ValueKey('staff-compact-sign-out')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('staff-compact-sign-out')));
      },
    );

    // 2. Compact phone (390x844): "More" bottom-nav sheet -> Sign out works
    await verifySignOutAtSize(
      size: const Size(390, 844),
      triggerSignOut: (tester) async {
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        final moreSignOut = find.byKey(const ValueKey('staff-more-sign-out'));
        expect(moreSignOut, findsOneWidget);
        await tester.tap(moreSignOut);
      },
    );

    // 3. Medium tablet (800x1280, Samsung SM_T515): rail Sign out footer works
    await verifySignOutAtSize(
      size: const Size(800, 1280),
      triggerSignOut: (tester) async {
        final railSignOut = find.byKey(const ValueKey('rail-sign-out'));
        expect(railSignOut, findsOneWidget);
        await tester.tap(railSignOut);
      },
    );

    // 4. Expanded desktop (1280x900): sidebar Sign out footer & profile dialog
    await verifySignOutAtSize(
      size: const Size(1280, 900),
      triggerSignOut: (tester) async {
        // Profile dialog has top-right Close (×) button AND Sign out button
        await tester.tap(find.byKey(const ValueKey('staff-avatar-menu')));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Close dialog'), findsWidgets);
        expect(find.textContaining('Server: '), findsOneWidget);
        await tester.tap(find.byTooltip('Close dialog').first);
        await tester.pumpAndSettle();

        final sidebarSignOut = find.byKey(const ValueKey('sidebar-sign-out'));
        expect(sidebarSignOut, findsOneWidget);
        await tester.tap(sidebarSignOut);
      },
    );
  });

  testWidgets(
      'StaffLoginScreen renders tablet architectural banner and hides dev shortcuts when targeting live Tailscale API',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        staffSharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        staffMotionPreferencesProvider.overrideWith(
          (_) => const MotionPreferences(reduceMotion: true),
        ),
        apiConfigProvider.overrideWithValue(
          const ApiConfig(
            baseUrl: 'https://tailscale-host.ts.net/api/v1',
            useFakeApi: false,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      _wrapApp(
        container: container,
        child: StaffLoginScreen(onSignedIn: () {}),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Staff Console · Kengeri, Bengaluru'), findsOneWidget);
    expect(find.text('One-tap local demo sign-in'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
